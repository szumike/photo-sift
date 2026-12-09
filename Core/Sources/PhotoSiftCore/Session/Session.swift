import CoreGraphics
import Foundation
import ImageIO
import Observation

/// State and actions of one opened session folder (see `docs/workflow.md`).
@MainActor @Observable
public final class Session {
    public static var lockedEditText: String { tr("You can’t edit this photo in Photo Sift", "Tego zdjęcia nie edytujesz w Photo Sift") }

    public let folder: URL
    /// The Darkroom and Album subfolder names this session uses.
    public let folderNames: FolderNames

    // MARK: State

    /// Every photo of the folder, in display order (deleted photos are removed).
    public private(set) var photos: [PhotoItem]
    public private(set) var states: [PhotoItem.ID: SidecarState] = [:]
    public private(set) var currentID: String?
    /// Multiple ids only in the grid; in the single view it is always the current photo.
    public private(set) var selection: Set<String> = []
    public private(set) var viewMode: ViewMode = .single
    public private(set) var mode: InteractionMode = .browse
    public private(set) var tool: EditTool = .color
    public private(set) var filter: PhotoFilter = .all
    public private(set) var editClipboard: EditClipboard?
    public private(set) var deletedCount = 0
    /// Number of photos to export; refreshed after every action that can change it.
    public private(set) var exportCount = 0
    /// Export status of every photo, refreshed together with `exportCount`.
    public private(set) var exportStatuses: [PhotoItem.ID: ExportStatus] = [:]
    public private(set) var toast: Toast?
    public private(set) var isExporting = false
    public private(set) var exportProgress: ExportProgress?
    /// True while RAWs are being sent to Darkroom (importing into Photos can take a few seconds).
    public private(set) var isSendingToDarkroom = false

    @ObservationIgnored private let store = SidecarStore()
    @ObservationIgnored private let saveDelay: Duration
    /// Per-photo undo/redo history; observed so `canUndo` and `canRedo` update views.
    private var histories: [PhotoItem.ID: EditHistory] = [:]
    /// Ignored so slider ticks do not invalidate views; `isSaved` publishes only the empty/non-empty transitions.
    @ObservationIgnored private var dirty: Set<String> = [] {
        didSet { if (dirty.isEmpty) != isSaved { isSaved = dirty.isEmpty } }
    }
    @ObservationIgnored private var saveTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var sizeCache: [String: CGSize] = [:]
    @ObservationIgnored private var anchorID: String?
    /// The open edit gesture (a slider or crop drag): its photo and the edit before its first change.
    @ObservationIgnored private var gesture: EditGesture?
    /// One exporter for the session's lifetime: its ownership cache keeps re-planning cheap.
    @ObservationIgnored private let exporter: AlbumExporter
    @ObservationIgnored private var exportTask: Task<ExportSummary, Never>?
    @ObservationIgnored private let photosImporter: any PhotosImporting

    // MARK: Init

    /// - Parameters:
    ///   - resumeID: photo to start on (resume); ignored when it is not in the folder.
    ///   - saveDelay: pause after the last edit before it is written to XMP.
    ///   - photosImporter: imports RAWs into Apple Photos for the `.photos` Darkroom target.
    ///   - folderNames: the Darkroom and Album subfolders (Settings).
    public init(
        folder: URL,
        resumeID: String? = nil,
        folderNames: FolderNames = .standard,
        saveDelay: Duration = .milliseconds(300),
        photosImporter: any PhotosImporting = PhotoKitImporter()
    ) throws {
        self.folder = folder
        self.folderNames = folderNames
        self.saveDelay = saveDelay
        self.photosImporter = photosImporter
        exporter = AlbumExporter(sessionFolder: folder, albumFolderName: folderNames.album)
        let scanned = try FolderScanner.scan(folder: folder, darkroomFolderName: folderNames.darkroom)
        photos = scanned
        for item in scanned {
            states[item.id] = (try? store.read(at: item.sidecarURL)) ?? SidecarState()
        }
        if let resumeID, let index = scanned.firstIndex(where: { $0.id == resumeID }) {
            currentID = resumeID
            toast = Toast(tr("Resumed at photo \(index + 1) of \(scanned.count)", "Wznowiono od zdjęcia \(index + 1) z \(scanned.count)"))
        } else {
            currentID = scanned.first?.id
        }
        selection = currentID.map { [$0] } ?? []
        anchorID = currentID
        refreshExportCount()
    }

    // MARK: Derived state

    public var visiblePhotos: [PhotoItem] {
        switch filter {
        case .all: photos
        case .darkroom: photos.filter(showsDarkroom)
        case .edited: photos.filter { states[$0.id]?.edit != nil }
        case .deletion: photos.filter(isMarkedForDeletion)
        }
    }

    public var currentPhoto: PhotoItem? { currentID.flatMap(photo(id:)) }

    /// The visible photo right after the current one: the right side of the comparison (P).
    public var nextPhoto: PhotoItem? {
        let visible = visiblePhotos
        guard let id = currentID, let index = visible.firstIndex(where: { $0.id == id }), index + 1 < visible.count else { return nil }
        return visible[index + 1]
    }

    /// 1-based position of the current photo among the visible ones.
    public var currentPosition: Int? {
        currentID.flatMap { id in visiblePhotos.firstIndex { $0.id == id } }.map { $0 + 1 }
    }

    /// Marked for Darkroom, not sent yet, with a RAW still in the session folder: what the toolbar counts,
    /// the sheet lists and "Do Ciemni" sends, for either target.
    public var darkroomPending: [PhotoItem] {
        photos.filter { isMarked($0) && !isSent($0) && $0.rawURL != nil }
    }

    public var darkroomCount: Int { darkroomPending.count }

    public func photo(id: String) -> PhotoItem? { photos.first { $0.id == id } }
    public func state(of id: String) -> SidecarState { states[id] ?? SidecarState() }
    public func isMarked(_ item: PhotoItem) -> Bool { states[item.id]?.markedForDarkroom ?? false }
    public func isEdited(_ item: PhotoItem) -> Bool { states[item.id]?.edit != nil }
    /// Marked with X: moved to the Trash at the start of the next export.
    public func isMarkedForDeletion(_ item: PhotoItem) -> Bool { states[item.id]?.markedForDeletion ?? false }
    /// Darkroom as the photo's decision: marked or sent, and not taken over by "do usunięcia".
    public func showsDarkroom(_ item: PhotoItem) -> Bool {
        (isMarked(item) || isSent(item)) && !isMarkedForDeletion(item)
    }
    /// Photos the next export moves to the Trash.
    public var deletionCount: Int { photos.filter(isMarkedForDeletion).count }
    /// The export has something to do: files to write or photos to trash.
    public var canExport: Bool { exportCount > 0 || deletionCount > 0 }

    /// The RAW was imported into Apple Photos (recorded in the XMP).
    public func isInPhotos(_ item: PhotoItem) -> Bool { states[item.id]?.photosAssetID != nil }

    /// The RAW already left for Darkroom: moved to `Ciemnia/` or imported into Photos.
    public func isSent(_ item: PhotoItem) -> Bool { item.isSentToDarkroom || isInPhotos(item) }

    /// Only RAW-only photos cannot be edited; Darkroom does not lock the JPEG.
    public func isEditLocked(_ item: PhotoItem) -> Bool { item.isRawOnly }

    /// Edit of the current photo, or the identity edit when it has none.
    public var currentEditParams: EditParams? {
        currentPhoto.map(editParams(for:))
    }

    /// Photos an action applies to: the grid selection, otherwise the current photo.
    public var targetIDs: [String] {
        if viewMode == .grid, !selection.isEmpty {
            return visiblePhotos.map(\.id).filter(selection.contains)
        }
        return currentID.map { [$0] } ?? []
    }

    /// False while an edit waits for its delayed XMP write.
    public private(set) var isSaved = true

    public func dismissToast() { toast = nil }

    // MARK: Navigation

    public func next() {
        let visible = visiblePhotos
        guard !visible.isEmpty else { return }
        let index = currentID.flatMap { id in visible.firstIndex { $0.id == id } } ?? -1
        if index + 1 < visible.count {
            setCurrent(visible[index + 1].id)
        }
    }

    /// → in the comparison: the pair (current, next) moves by one, but only while the right side has a photo after it.
    public func nextPair() {
        let visible = visiblePhotos
        guard let id = currentID, let index = visible.firstIndex(where: { $0.id == id }), index + 2 < visible.count else { return }
        setCurrent(visible[index + 1].id)
    }

    public func previous() {
        let visible = visiblePhotos
        guard !visible.isEmpty else { return }
        let index = currentID.flatMap { id in visible.firstIndex { $0.id == id } } ?? 1
        if index > 0 { setCurrent(visible[index - 1].id) }
    }

    /// Moves the current photo by `offset` positions, clamped (grid arrows: ±1 and ±columns).
    public func moveCurrent(by offset: Int) {
        let visible = visiblePhotos
        guard !visible.isEmpty else { return }
        let index = currentID.flatMap { id in visible.firstIndex { $0.id == id } } ?? 0
        setCurrent(visible[min(max(index + offset, 0), visible.count - 1)].id)
    }

    public func setFilter(_ newFilter: PhotoFilter) {
        let previousIndex = currentID.flatMap { id in photos.firstIndex { $0.id == id } } ?? 0
        filter = newFilter
        let visible = visiblePhotos
        if let currentID, visible.contains(where: { $0.id == currentID }) {
            selection.formIntersection(visible.map(\.id))
            return
        }
        let order = Dictionary(uniqueKeysWithValues: photos.enumerated().map { ($1.id, $0) })
        let replacement = visible.first { order[$0.id, default: 0] >= previousIndex } ?? visible.last
        setCurrent(replacement?.id)
    }

    public func toggleView() {
        switch viewMode {
        case .single:
            viewMode = .grid
            mode = .browse
        case .grid:
            viewMode = .single
        }
        selection = currentID.map { [$0] } ?? []
        anchorID = currentID
    }

    public func openInSingle(_ id: String) {
        guard photo(id: id) != nil else { return }
        viewMode = .single
        setCurrent(id)
    }

    /// Plain click selects one; ⌘ toggles and ⇧ extends a range, both only in the grid.
    public func select(_ id: String, modifiers: SelectionModifiers = []) {
        guard photo(id: id) != nil else { return }
        guard viewMode == .grid else {
            setCurrent(id)
            return
        }
        if modifiers.contains(.shift) {
            let visible = visiblePhotos.map(\.id)
            if let anchor = anchorID.flatMap(visible.firstIndex(of:)), let target = visible.firstIndex(of: id) {
                selection = Set(visible[min(anchor, target)...max(anchor, target)])
                currentID = id
                return
            }
        }
        if modifiers.contains(.command) {
            if selection.contains(id) {
                selection.remove(id)
            } else {
                selection.insert(id)
                currentID = id
            }
            anchorID = id
            return
        }
        setCurrent(id)
    }

    public func selectAll() {
        guard viewMode == .grid else { return }
        selection = Set(visiblePhotos.map(\.id))
    }

    public func clearSelection() {
        guard viewMode == .grid else { return }
        selection = []
    }

    // MARK: Edit mode

    public func enterEdit(tool newTool: EditTool) {
        viewMode = .single
        mode = .edit
        tool = newTool
        selection = currentID.map { [$0] } ?? []
    }

    public func exitEdit() { mode = .browse }

    // MARK: Decisions

    public func delete() {
        endEditGesture()
        let ids = targetIDs
        guard !ids.isEmpty else { return }
        flushPendingSaves()
        let (deleted, trashedTypes, failed) = trash(ids)
        refreshExportCount()

        if failed > 0 {
            toast = Toast(
                tr("Not moved to the Trash: \(L10n.photos(failed))", "Nie przeniesiono do Kosza: \(L10n.photos(failed))"),
                subtext: tr("Check file permissions.", "Sprawdź uprawnienia do plików.")
            )
        } else if deleted.count == 1, let id = deleted.first {
            toast = Toast(tr("\(id) moved to the Trash", "\(id) w Koszu"), subtext: trashSubtext(trashedTypes))
        } else if !deleted.isEmpty {
            let label = L10n.photos(deleted.count)
            toast = Toast(tr("\(label) moved to the Trash", "\(label) w Koszu"), subtext: trashSubtext(trashedTypes))
        }
    }

    /// Toggles "do usunięcia" (X) on the current photo or the grid selection. Never moves to another photo.
    /// Marking clears a not yet sent Darkroom mark, so a photo has one decision at a time.
    public func toggleDeletion() {
        let items = targetIDs.compactMap(photo(id:))
        guard !items.isEmpty else { return }
        let marking = items.contains { !isMarkedForDeletion($0) }
        var changed: [PhotoItem] = []
        for item in items where isMarkedForDeletion(item) != marking {
            var state = self.state(of: item.id)
            state.markedForDeletion = marking
            if marking && !isSent(item) { state.markedForDarkroom = false }
            guard persistNow(state, for: item) else {
                toast = Toast(tr("Couldn’t save the XMP file", "Nie udało się zapisać pliku XMP"), subtext: item.sidecarURL.lastPathComponent)
                continue
            }
            states[item.id] = state
            changed.append(item)
        }
        refreshExportCount()

        guard !changed.isEmpty else { return }
        let label = items.count == 1 ? changed[0].id : L10n.photos(changed.count)
        toast = marking
            ? Toast(
                tr("\(label) → marked for deletion", "\(label) → do usunięcia"),
                subtext: tr("Moves to the Trash on export", "Trafi do Kosza przy eksporcie")
            )
            : Toast(tr("\(label): not for deletion", "\(label): bez usuwania"))
    }

    /// Toggles Darkroom on the current photo or the grid selection.
    /// Never moves to another photo.
    public func toggleDarkroom() {
        let items = targetIDs.compactMap(photo(id:))
        guard !items.isEmpty else { return }
        if releaseVanishedPhotosAssets(of: items) > 0 { return }
        let eligible = items.filter { $0.rawURL != nil && !isSent($0) }
        let skipped = items.count - eligible.count

        guard !eligible.isEmpty else {
            // C still takes back "do usunięcia" on photos that cannot be marked for Darkroom.
            let unmarked = clearDeletionMarks(of: items)
            if let blocked = items.first {
                let reason = isSent(blocked) ? alreadySentToast(blocked) : Toast(Self.noRawText)
                toast = unmarked > 0 ? Toast(reason.text, subtext: tr("Deletion mark removed.", "Zdjęte oznaczenie do usunięcia.")) : reason
            }
            return
        }
        if eligible.contains(where: { !isMarked($0) }) {
            _ = clearDeletionMarks(of: items.filter { !eligible.contains($0) })
        }

        let marking = eligible.contains { !isMarked($0) }
        var changed: [PhotoItem] = []
        for item in eligible where isMarked(item) != marking {
            var state = self.state(of: item.id)
            state.markedForDarkroom = marking
            if marking { state.markedForDeletion = false }
            guard persistNow(state, for: item) else {
                toast = Toast(tr("Couldn’t save the XMP file", "Nie udało się zapisać pliku XMP"), subtext: item.sidecarURL.lastPathComponent)
                continue
            }
            states[item.id] = state
            changed.append(item)
        }
        refreshExportCount()

        let count = changed.count
        guard count > 0 else { return }
        var message: Toast
        if items.count == 1, let item = changed.first {
            message = Toast(Self.darkroomToggleText(item.id, marking: marking))
        } else {
            message = Toast(Self.darkroomToggleText(L10n.photos(count), marking: marking))
        }
        if skipped > 0 {
            let darkroom = folderNames.darkroom
            message = Toast(
                message.text,
                subtext: tr(
                    "Skipped \(skipped) (no RAW or already in \(darkroom)/)",
                    "Pominięto \(skipped) (brak RAW lub już w \(darkroom)/)"
                )
            )
        }
        toast = message
    }

    // MARK: Edits

    /// Applies `change` to the edit of the current photo; saved to XMP after `saveDelay`.
    /// Returns false (with a toast) when the photo is locked.
    @discardableResult
    public func updateEdit(_ change: (inout EditParams) -> Void) -> Bool {
        guard let item = currentPhoto else { return false }
        guard !isEditLocked(item) else {
            toast = Toast(Self.lockedEditText)
            return false
        }
        let before = states[item.id]?.edit
        var params = editParams(for: item)
        change(&params)
        apply(params, to: item)
        if gesture?.id == item.id {
            if gesture?.hasChanged == false {
                gesture?.before = before
                gesture?.hasChanged = true
            }
        } else {
            recordStep(before: before, for: item.id)
        }
        scheduleSave(item.id)
        return true
    }

    /// Starts an edit gesture on the current photo: until `endEditGesture()` every `updateEdit` forms one undo step.
    public func beginEditGesture() {
        guard gesture == nil, let id = currentID else { return }
        gesture = EditGesture(id: id)
    }

    /// Commits the open gesture as one undo step (a no-op when nothing changed). Safe to call when none is open.
    public func endEditGesture() {
        guard let finished = gesture else { return }
        gesture = nil
        if finished.hasChanged { recordStep(before: finished.before, for: finished.id) }
    }

    /// Whether the current photo has an edit step to undo (false when it is locked).
    public var canUndo: Bool { canStep(\.undo) }
    public var canRedo: Bool { canStep(\.redo) }

    /// Reverts the last edit step of the current photo; a locked photo is left untouched.
    public func undoEdit() {
        endEditGesture()
        step(from: \.undo, to: \.redo)
    }

    public func redoEdit() {
        endEditGesture()
        step(from: \.redo, to: \.undo)
    }

    public func resetEdit() {
        endEditGesture()
        guard let item = currentPhoto else { return }
        guard !isEditLocked(item) else {
            toast = Toast(Self.lockedEditText)
            return
        }
        recordStep(before: states[item.id]?.edit, after: nil, for: item.id)
        states[item.id]?.edit = nil
        saveNow(item.id)
        toast = Toast(tr("Edit reset", "Edycja zresetowana"))
    }

    /// Copies the light and colour settings of the current photo (not crop, straightening or orientation).
    public func copyEdit() {
        guard let item = currentPhoto else { return }
        let params = editParams(for: item)
        editClipboard = EditClipboard(params)
        toast = Toast(tr("Settings copied", "Skopiowano ustawienia"), subtext: Self.clipboardSummary(params))
    }

    /// "Exposure +0.5 EV · Temp. 25 · Tint -10" (Polish: "Ekspozycja +0,5 EV"); only the settings that are not zero.
    private static func clipboardSummary(_ params: EditParams) -> String {
        var parts: [String] = []
        if params.exposure != 0 {
            let value = String(format: "%+.1f EV", params.exposure)
            parts.append(tr("Exposure \(value)", "Ekspozycja " + value.replacingOccurrences(of: ".", with: ",")))
        }
        if params.contrast != 0 { parts.append(tr("Contrast", "Kontrast") + " \(slider(params.contrast))") }
        if params.highlights != 0 { parts.append(tr("Highlights", "Światła") + " \(slider(params.highlights))") }
        if params.shadows != 0 { parts.append(tr("Shadows", "Cienie") + " \(slider(params.shadows))") }
        if params.temperature != 0 { parts.append("Temp. \(slider(params.temperature))") }
        if params.tint != 0 { parts.append("Tint \(slider(params.tint))") }
        if params.vibrance != 0 { parts.append("Vibrance \(slider(params.vibrance))") }
        if params.saturation != 0 { parts.append(tr("Saturation", "Nasycenie") + " \(slider(params.saturation))") }
        if params.clarity != 0 { parts.append("Clarity \(slider(params.clarity))") }
        if !params.curves.isIdentity { parts.append(tr("Curve", "Krzywa")) }
        if !params.hsl.isIdentity { parts.append("HSL") }
        if params.vignette.amount != 0 { parts.append(tr("Vignette", "Winieta") + " \(slider(params.vignette.amount))") }
        return parts.isEmpty ? tr("No light or color changes", "Bez zmian światła i koloru") : parts.joined(separator: " · ")
    }

    /// Pastes the copied light and colour settings onto the target photos, keeping each one's crop.
    public func pasteEdit() {
        endEditGesture()
        guard let clipboard = editClipboard else {
            toast = Toast(tr("Copy settings first", "Najpierw skopiuj ustawienia"))
            return
        }
        var applied = 0
        var skipped = 0
        for item in targetIDs.compactMap(photo(id:)) {
            guard !isEditLocked(item) else {
                skipped += 1
                continue
            }
            var params = editParams(for: item)
            clipboard.apply(to: &params)
            let before = states[item.id]?.edit
            apply(params, to: item)
            recordStep(before: before, for: item.id)
            saveNow(item.id, refreshing: false)
            applied += 1
        }
        if applied > 0 { refreshExportCount() }
        toast = Toast(
            tr("Settings pasted: \(L10n.photos(applied))", "Wklejono ustawienia: \(L10n.photos(applied))"),
            subtext: skipped > 0
                ? tr("Skipped \(skipped) (RAW only)", "Pominięto \(skipped) (tylko RAW)")
                : nil
        )
    }

    /// Writes every edit still waiting for its delayed save. Synchronous and idempotent: call it on the
    /// main actor before quitting (e.g. from the app-termination handler) or before moving files.
    public func flushPendingSaves() {
        guard !dirty.isEmpty else { return }
        for id in dirty { saveNow(id, refreshing: false) }
        refreshExportCount()
    }

    // MARK: Darkroom and export

    /// Sends the marked RAWs to `target`: moved to `Ciemnia/`, or imported into Apple Photos.
    public func sendToDarkroom(target: DarkroomTarget = .folder) async {
        guard !isSendingToDarkroom else { return }
        isSendingToDarkroom = true
        defer { isSendingToDarkroom = false }
        flushPendingSaves()
        switch target {
        case .folder: await moveToDarkroomFolder()
        case .photos: await importIntoPhotos()
        }
    }

    private func moveToDarkroomFolder() async {
        let items = darkroomPending
        guard !items.isEmpty else { return }
        let folder = folder
        let darkroomFolder = folderNames.darkroom
        let report = await Task.detached { DarkroomMover(sessionFolder: folder, folderName: darkroomFolder).send(items) }.value

        for id in report.moved {
            guard let index = photos.firstIndex(where: { $0.id == id }) else { continue }
            photos[index].isSentToDarkroom = true
        }
        refreshExportCount()

        var details = [tr("Files in the folder stay in place.", "Pliki w folderze zostały na miejscu.")]
        if !report.conflicts.isEmpty {
            let conflicts = report.conflicts.joined(separator: ", ")
            details.append(tr(
                "Conflicts (file already in \(darkroomFolder)/): \(conflicts).",
                "Konflikty (plik już jest w \(darkroomFolder)/): \(conflicts)."
            ))
        }
        if !report.failures.isEmpty {
            let failures = report.failures.map(\.id).joined(separator: ", ")
            details.append(tr("Errors: \(failures).", "Błędy: \(failures)."))
        }
        let moved = L10n.rawFiles(report.moved.count)
        toast = Toast(
            tr("Copied \(moved) to \(darkroomFolder)/", "Skopiowano \(moved) do \(darkroomFolder)/"),
            subtext: details.joined(separator: " ")
        )
    }

    private func importIntoPhotos() async {
        // Exactly what the toolbar and the sheet show. A photo whose asset vanished from Photos goes back
        // only after C releases it (`releaseVanishedPhotosAssets`), so the sheet never under-reports.
        let items: [(id: String, rawURL: URL)] = darkroomPending.compactMap { item in
            item.rawURL.map { (item.id, $0) }
        }
        guard !items.isEmpty else { return }
        let albumTitle = folder.lastPathComponent

        let report: PhotosImportReport
        do {
            report = try await photosImporter.importRaws(items, albumTitle: albumTitle)
        } catch PhotosImportError.accessDenied {
            toast = Toast(
                tr("No access to Photos", "Brak dostępu do Zdjęć"),
                subtext: tr(
                    "Allow it in System Settings → Privacy & Security → Photos.",
                    "Zezwól w Ustawieniach systemowych → Prywatność → Zdjęcia."
                )
            )
            return
        } catch {
            let reason = (error as? PhotosImportError).flatMap { error -> String? in
                if case .failed(let message) = error { return message }
                return nil
            } ?? error.localizedDescription
            toast = Toast(tr("Couldn’t add to Photos", "Nie udało się dodać do Zdjęć"), subtext: reason)
            return
        }

        let failedIDs = report.failures.keys.sorted()
        var unsavedIDs: [String] = []
        var added = 0
        for item in items {
            guard let assetID = report.assetIDs[item.id], let current = photo(id: item.id) else { continue }
            var state = self.state(of: item.id)
            state.photosAssetID = assetID
            // The asset exists even if the XMP write fails: keep it in memory so this session never imports it again.
            if !persistNow(state, for: current) { unsavedIDs.append(item.id) }
            states[item.id] = state
            added += 1
        }
        refreshExportCount()

        var details = [tr(
            "Album “\(albumTitle)”. Files in the folder unchanged.",
            "Album „\(albumTitle)”. Pliki w folderze bez zmian."
        )]
        if !failedIDs.isEmpty {
            let failed = failedIDs.map { "\($0) (\(report.failures[$0] ?? ""))" }.joined(separator: ", ")
            details.append(tr("Not added: \(failed).", "Nie dodano: \(failed)."))
        }
        if !unsavedIDs.isEmpty {
            let unsaved = unsavedIDs.joined(separator: ", ")
            details.append(tr(
                "Couldn’t save XMP: \(unsaved). They are already in Photos — don’t send them again after reopening the folder.",
                "Nie udało się zapisać XMP: \(unsaved). Są już w Zdjęciach — po ponownym otwarciu folderu nie wysyłaj ich drugi raz."
            ))
        }
        let addedFiles = L10n.rawFiles(added)
        let title = added == 0
            ? tr("Couldn’t add to Photos", "Nie udało się dodać do Zdjęć")
            : tr("Added \(addedFiles) to Photos", "Dodano \(addedFiles) do Zdjęć")
        toast = Toast(title, subtext: details.joined(separator: " "))
    }

    /// Clears the stored Photos asset of every photo whose asset the user deleted from the library, so it can be
    /// sent again. Returns how many were cleared (with a toast).
    private func releaseVanishedPhotosAssets(of items: [PhotoItem]) -> Int {
        var released: [String] = []
        for item in items {
            guard let assetID = states[item.id]?.photosAssetID, !photosImporter.assetExists(assetID) else { continue }
            var state = self.state(of: item.id)
            state.photosAssetID = nil
            guard persistNow(state, for: item) else { continue }
            states[item.id] = state
            released.append(item.id)
        }
        guard !released.isEmpty else { return 0 }
        refreshExportCount()
        toast = Toast(
            tr("\(L10n.photos(released.count)) removed from Photos", "\(L10n.photos(released.count)) usunięte ze Zdjęć"),
            subtext: tr(
                "The photo is marked again — you can send it once more.",
                "Zdjęcie jest znów oznaczone — możesz wysłać je ponownie."
            )
        )
        return released.count
    }

    public func exportPlan() -> ExportPlan {
        exporter.plan(items: photos, states: states)
    }

    /// Runs the export off the main actor; `cancelExport()` stops it between files.
    @discardableResult
    public func runExport(plan: ExportPlan) async -> ExportSummary {
        guard !isExporting else { return ExportSummary() }
        flushPendingSaves()
        isExporting = true
        // Photos marked for deletion go to the Trash first; they are never part of the files to write.
        let marked = plan.deletionItems.map(\.id).filter { id in photo(id: id).map(isMarkedForDeletion) ?? false }
        let (trashedIDs, _, _) = trash(marked, keepingCurrent: true)
        let trashFailed = marked.filter { !trashedIDs.contains($0) }
        let exporter = exporter
        let task = Task.detached { [weak self] in
            await exporter.run(plan: plan) { progress in
                Task { @MainActor in
                    if self?.isExporting == true { self?.exportProgress = progress }
                }
            }
        }
        exportTask = task
        var summary = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        summary.trashed = trashedIDs.count
        summary.trashFailed = trashFailed
        exportTask = nil
        isExporting = false
        exportProgress = nil
        refreshExportCount()

        let written = summary.copied + summary.rendered
        let album = folderNames.album
        let trashedPhotos = L10n.photos(summary.trashed)
        let trashNote = summary.trashed > 0 ? tr(" To the Trash: \(trashedPhotos).", " Do Kosza: \(trashedPhotos).") : ""
        let exported = tr(
            "Exported \(L10n.photos(written)) to \(album)/",
            "Wyeksportowano \(L10n.photos(written)) do \(album)/"
        )
        if !summary.trashFailed.isEmpty {
            let failed = summary.trashFailed.joined(separator: ", ")
            toast = Toast(
                tr("Not moved to the Trash: \(failed)", "Nie przeniesiono do Kosza: \(failed)"),
                subtext: tr(
                    "Check file permissions. Saved \(written) of \(plan.pendingCount) in \(album)/.",
                    "Sprawdź uprawnienia do plików. Zapisano \(written) z \(plan.pendingCount) w \(album)/."
                )
            )
        } else if summary.wasCancelled {
            toast = Toast(
                tr("Export stopped", "Eksport zatrzymany"),
                subtext: tr(
                    "Saved \(written) of \(plan.pendingCount).\(trashNote)",
                    "Zapisano \(written) z \(plan.pendingCount).\(trashNote)"
                )
            )
        } else if !summary.failed.isEmpty {
            let failed = summary.failed.joined(separator: ", ")
            toast = Toast(exported, subtext: tr("Errors: \(failed).\(trashNote)", "Błędy: \(failed).\(trashNote)"))
        } else {
            toast = Toast(
                exported,
                subtext: trashNote.isEmpty ? nil : String(trashNote.dropFirst())
            )
        }
        return summary
    }

    public func cancelExport() { exportTask?.cancel() }

    /// ⌘E / context menu: exports the current photo or the grid selection to Album/ without a sheet.
    /// Unlike `runExport`, nothing is moved to the Trash: photos marked for deletion are skipped.
    @discardableResult
    public func exportTargets() async -> ExportSummary {
        guard !isExporting else { return ExportSummary() }
        let items = targetIDs.compactMap(photo(id:))
        guard !items.isEmpty else { return ExportSummary() }
        flushPendingSaves()
        let plan = exporter.plan(items: items, states: states)
        guard plan.pendingCount > 0 else {
            toast = nothingToExportToast(plan)
            return ExportSummary()
        }
        isExporting = true
        let exporter = exporter
        let task = Task.detached { await exporter.run(plan: plan) }
        exportTask = task
        let summary = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        exportTask = nil
        isExporting = false
        refreshExportCount()
        toast = exportTargetsToast(plan: plan, summary: summary)
        return summary
    }

    private func exportTargetsToast(plan: ExportPlan, summary: ExportSummary) -> Toast {
        let album = folderNames.album
        let written = summary.copied + summary.rendered
        let pending = plan.entries.filter { $0.status == .notExported || $0.status == .changed }
        let label = pending.count == 1 && written == 1 ? pending[0].item.id : L10n.photos(written)
        var details: [String] = []
        if !summary.failed.isEmpty {
            let failed = summary.failed.joined(separator: ", ")
            details.append(tr("Couldn’t save: \(failed).", "Nie udało się zapisać: \(failed)."))
        }
        let skipped = plan.entries.count - pending.count
        if skipped > 0 { details.append(tr("Skipped: \(skipped).", "Pominięte: \(skipped).")) }
        if summary.wasCancelled { details.append(tr("Export was stopped.", "Eksport został zatrzymany.")) }
        if written == 0 {
            return Toast(tr("Nothing saved to \(album)/", "Nic nie zapisano w \(album)/"), subtext: details.joined(separator: " "))
        }
        return Toast(
            tr("\(label) → \(album)/", "\(label) → \(album)/"),
            subtext: details.isEmpty ? nil : details.joined(separator: " ")
        )
    }

    /// Why none of the targets needs writing; for one photo the reason is named.
    private func nothingToExportToast(_ plan: ExportPlan) -> Toast {
        let album = folderNames.album
        guard plan.entries.count == 1, let entry = plan.entries.first else {
            return Toast(
                tr("Nothing to export", "Nic do eksportu"),
                subtext: tr(
                    "The selected photos are up to date in \(album)/, marked for deletion or RAW only.",
                    "Zaznaczone zdjęcia są aktualne w \(album)/, do usunięcia albo tylko RAW."
                )
            )
        }
        let id = entry.item.id
        switch entry.status {
        case .current:
            return Toast(tr("\(id) is up to date in \(album)/", "\(id) jest aktualne w \(album)/"))
        case .skipped(.deletion):
            return Toast(
                tr("\(id) is marked for deletion", "\(id) jest do usunięcia"),
                subtext: tr("Press X to unmark it, then export.", "Zdejmij oznaczenie (X) i eksportuj ponownie.")
            )
        case .skipped:
            return Toast(tr("\(id) has no JPEG to export", "\(id) nie ma JPEG-a do eksportu"))
        case .conflict:
            return Toast(
                tr("\(album)/ already has another \(id) file", "W \(album)/ jest już obcy plik \(id)"),
                subtext: tr("Photo Sift won’t overwrite it.", "Photo Sift go nie nadpisze.")
            )
        case .notExported, .changed:
            return Toast(tr("Nothing to export", "Nic do eksportu"))
        }
    }

    // MARK: Helpers

    static var noRawText: String { tr("No RAW file — can’t send to Darkroom", "Brak pliku RAW — nie można wysłać do Ciemni") }

    /// "A1 → Darkroom" / "A1: not for Darkroom".
    private static func darkroomToggleText(_ label: String, marking: Bool) -> String {
        marking
            ? tr("\(label) → Darkroom", "\(label) → Ciemnia")
            : tr("\(label): not for Darkroom", "\(label): bez Ciemni")
    }

    private func alreadySentToast(_ item: PhotoItem) -> Toast {
        let album = folder.lastPathComponent
        if isInPhotos(item) {
            return Toast(tr("RAW is already in Photos", "RAW jest już w Zdjęciach"), subtext: tr("Album “\(album)”.", "Album „\(album)”."))
        }
        let darkroom = folderNames.darkroom
        return Toast(
            tr("RAW is already in \(darkroom)/", "RAW jest już w \(darkroom)/"),
            subtext: tr(
                "To undo, move \(item.id).ARW back in Finder.",
                "Cofniesz to, przenosząc \(item.id).ARW w Finderze."
            )
        )
    }

    /// Takes "do usunięcia" off `items`; returns how many changed.
    private func clearDeletionMarks(of items: [PhotoItem]) -> Int {
        var count = 0
        for item in items where isMarkedForDeletion(item) {
            var state = self.state(of: item.id)
            state.markedForDeletion = false
            guard persistNow(state, for: item) else { continue }
            states[item.id] = state
            count += 1
        }
        if count > 0 { refreshExportCount() }
        return count
    }

    /// Moves every photo's JPEG, ARW and XMP to the Trash and drops the fully trashed ones from the session.
    /// The photo that took the first removed one's place becomes current, unless `keepingCurrent` and the current
    /// photo survived. Returns the removed ids, the trashed file kinds and the number of photos that failed.
    private func trash(_ ids: [String], keepingCurrent: Bool = false) -> (deleted: [String], types: [String], failed: Int) {
        guard !ids.isEmpty else { return ([], [], 0) }
        let firstIndex = visiblePhotos.map(\.id).firstIndex { ids.contains($0) } ?? 0
        var deleted: [String] = []
        var trashedTypes: [String] = []
        var failed = 0
        for id in ids {
            guard let item = photo(id: id) else { continue }
            let result = PhotoTrasher().trash(item)
            for kind in ["JPEG", "ARW", "XMP"] where result.trashed.contains(where: { Self.fileType($0) == kind }) {
                if !trashedTypes.contains(kind) { trashedTypes.append(kind) }
            }
            if result.isComplete {
                deleted.append(id)
            } else {
                failed += 1
                forget(result.trashed, of: id)
            }
        }
        if !deleted.isEmpty {
            let currentRemoved = currentID.map(deleted.contains) ?? false
            photos.removeAll { deleted.contains($0.id) }
            for id in deleted {
                states[id] = nil
                histories[id] = nil
            }
            deletedCount += deleted.count
            selection.subtract(deleted)
            if currentRemoved || !keepingCurrent { advanceAfterRemoval(firstIndex: firstIndex) }
        }
        return (deleted, trashedTypes, failed)
    }

    private func trashSubtext(_ types: [String]) -> String {
        tr("\(L10n.list(types)) · restore it in Finder", "\(L10n.list(types)) · przywrócisz w Finderze")
    }

    private static func fileType(_ url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "jpg", "jpeg": "JPEG"
        case "arw": "ARW"
        case "xmp": "XMP"
        default: url.pathExtension.uppercased()
        }
    }

    private static func slider(_ value: Double) -> String { String(format: "%.0f", value) }

    private func setCurrent(_ id: String?) {
        if id != currentID { endEditGesture() }
        currentID = id
        anchorID = id
        selection = id.map { [$0] } ?? []
    }

    /// After deletion the photo that took the deleted one's place becomes current.
    private func advanceAfterRemoval(firstIndex: Int) {
        let visible = visiblePhotos
        guard !visible.isEmpty else {
            setCurrent(nil)
            return
        }
        setCurrent(visible[min(firstIndex, visible.count - 1)].id)
    }

    private func editParams(for item: PhotoItem) -> EditParams {
        states[item.id]?.edit ?? .identity(for: orientedSize(of: item))
    }

    /// An edit equal to the identity is stored as "no edit".
    private func apply(_ params: EditParams, to item: PhotoItem) {
        var state = self.state(of: item.id)
        state.edit = params.isIdentity ? nil : params
        states[item.id] = state
    }

    /// Pixel size of the JPEG as displayed (EXIF orientation applied); 3:2 when unreadable.
    public func orientedSize(of item: PhotoItem) -> CGSize {
        if let cached = sizeCache[item.id] { return cached }
        var size = CGSize(width: 3, height: 2)
        if
            let url = item.jpegURL,
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(
                source, 0, [kCGImageSourceShouldCache: false] as CFDictionary
            ) as? [CFString: Any],
            let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
            let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue
        {
            let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
            size = (5...8).contains(orientation) ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
        }
        sizeCache[item.id] = size
        return size
    }

    private func canStep(_ stack: KeyPath<EditHistory, [EditParams?]>) -> Bool {
        guard let item = currentPhoto, !isEditLocked(item) else { return false }
        return !(histories[item.id]?[keyPath: stack].isEmpty ?? true)
    }

    private func step(
        from source: WritableKeyPath<EditHistory, [EditParams?]>,
        to destination: WritableKeyPath<EditHistory, [EditParams?]>
    ) {
        guard let item = currentPhoto, canStep(source), var history = histories[item.id] else { return }
        let target = history[keyPath: source].removeLast()
        history[keyPath: destination].append(states[item.id]?.edit)
        histories[item.id] = history
        var state = self.state(of: item.id)
        state.edit = target
        states[item.id] = state
        scheduleSave(item.id)
    }

    /// Records the step that turned `before` into the photo's current edit.
    private func recordStep(before: EditParams?, for id: String) {
        recordStep(before: before, after: states[id]?.edit, for: id)
    }

    private func recordStep(before: EditParams?, after: EditParams?, for id: String) {
        guard before != after else { return }
        var history = histories[id] ?? EditHistory()
        history.undo.append(before)
        history.redo.removeAll()
        histories[id] = history
    }

    private func scheduleSave(_ id: String) {
        dirty.insert(id)
        saveTasks[id]?.cancel()
        saveTasks[id] = Task { [weak self, saveDelay] in
            try? await Task.sleep(for: saveDelay)
            guard !Task.isCancelled else { return }
            self?.saveNow(id)
        }
    }

    private func saveNow(_ id: String, refreshing: Bool = true) {
        saveTasks[id]?.cancel()
        saveTasks[id] = nil
        dirty.remove(id)
        guard let item = photo(id: id) else { return }
        if !persistNow(state(of: id), for: item) {
            toast = Toast(tr("Couldn’t save the XMP file", "Nie udało się zapisać pliku XMP"), subtext: item.sidecarURL.lastPathComponent)
        }
        if refreshing { refreshExportCount() }
    }

    /// Writes the state only when the sidecar lies directly in the session folder.
    private func persistNow(_ state: SidecarState, for item: PhotoItem) -> Bool {
        guard item.sidecarURL.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL else {
            return false
        }
        do {
            try store.write(state, to: item.sidecarURL)
            return true
        } catch {
            return false
        }
    }

    /// Drops files that were already trashed from a photo whose deletion only partly succeeded.
    private func forget(_ trashed: [URL], of id: String) {
        guard let index = photos.firstIndex(where: { $0.id == id }) else { return }
        if let url = photos[index].jpegURL, trashed.contains(url) { photos[index].jpegURL = nil }
        if let url = photos[index].rawURL, trashed.contains(url) { photos[index].rawURL = nil }
    }

    private func refreshExportCount() {
        let plan = exportPlan()
        exportCount = plan.pendingCount
        exportStatuses = Dictionary(plan.entries.map { ($0.item.id, $0.status) }, uniquingKeysWith: { _, last in last })
    }
}
