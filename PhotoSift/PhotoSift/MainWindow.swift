import AppKit
import PhotoSiftCore
import SwiftUI

/// App-wide state: the open session, the screen it implies, overlays and sheets.
/// Screens read it with `@Environment(AppModel.self)`; `ImageLoader` is `model.loader`.
@MainActor @Observable
final class AppModel {
    enum Screen { case start, emptyFolder, browse }
    enum Sheet: Identifiable {
        case darkroom, export
        var id: Self { self }
    }

    private(set) var session: Session?
    private(set) var isEmptyFolder = false
    var sheet: Sheet?
    var showShortcuts = false
    /// Whether the single-view filmstrip is collapsed; persisted under `ui.filmstripHidden`.
    var filmstripHidden: Bool {
        didSet { defaults.set(filmstripHidden, forKey: Self.filmstripHiddenKey) }
    }

    /// Zoom level of the hold-to-zoom, relative to one image pixel per physical screen pixel (1 = 100%);
    /// one of `zoomLevels`, persisted under `ui.zoomLevel`.
    var zoomLevel: Double {
        didSet { defaults.set(zoomLevel, forKey: Self.zoomLevelKey) }
    }
    static let zoomLevels: [Double] = [1, 1.5, 2, 3]

    /// Internal testing mode (⇧⌘D): shows the hidden edit tools. App-wide, not per photo, and never
    /// announced in the interface. Persisted under `ui.hiddenTools`.
    var hiddenToolsEnabled: Bool {
        didSet { defaults.set(hiddenToolsEnabled, forKey: Self.hiddenToolsKey) }
    }

    /// Interface language (Settings); persisted under `ui.language`, English by default. Applied at once:
    /// `MainWindow` and `SettingsView` rebuild when it changes.
    var language: AppLanguage {
        didSet {
            L10n.language = language
            defaults.set(language.rawValue, forKey: Self.languageKey)
        }
    }

    /// Darkroom and Album subfolder names (Settings); persisted under `folders.darkroom` and `folders.album`.
    /// Use `setFolderNames(_:)`, which also reopens the open folder with the new names.
    private(set) var folderNames: FolderNames

    /// Where "Send to Darkroom" sends the RAWs; persisted under `darkroom.target`.
    var darkroomTarget: DarkroomTarget {
        didSet { defaults.set(darkroomTarget.rawValue, forKey: Self.darkroomTargetKey) }
    }

    let viewState = ViewState()
    let loader = ImageLoader()
    @ObservationIgnored let recentFoldersStore: RecentFoldersStore
    @ObservationIgnored let resumeStore: ResumeStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private static let filmstripHiddenKey = "ui.filmstripHidden"
    @ObservationIgnored private static let zoomLevelKey = "ui.zoomLevel"
    @ObservationIgnored private static let darkroomTargetKey = "darkroom.target"
    @ObservationIgnored private static let hiddenToolsKey = "ui.hiddenTools"
    @ObservationIgnored private static let languageKey = "ui.language"
    @ObservationIgnored private static let darkroomFolderKey = "folders.darkroom"
    @ObservationIgnored private static let albumFolderKey = "folders.album"
    @ObservationIgnored private let keyboard = KeyboardRouter()
    @ObservationIgnored private var didStart = false
    @ObservationIgnored private var terminationObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var fullScreenExitObserver: (any NSObjectProtocol)?
    /// The window F mode put into macOS full screen; F mode takes it out of full screen again on exit.
    @ObservationIgnored private weak var presentationFullScreenWindow: NSWindow?

    /// `defaults` is where recents and resume positions are kept; UI tests pass a throwaway suite.
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        filmstripHidden = defaults.bool(forKey: Self.filmstripHiddenKey)
        let storedZoom = defaults.double(forKey: Self.zoomLevelKey)
        zoomLevel = Self.zoomLevels.contains(storedZoom) ? storedZoom : 1
        hiddenToolsEnabled = defaults.bool(forKey: Self.hiddenToolsKey)
        darkroomTarget = defaults.string(forKey: Self.darkroomTargetKey).flatMap(DarkroomTarget.init) ?? .folder
        let language = defaults.string(forKey: Self.languageKey).flatMap(AppLanguage.init) ?? .en
        self.language = language
        L10n.language = language
        // Installs from before 0.10.0 used a fixed `Ciemnia/`; keep it for them so their sessions still match.
        let isEarlierInstall = defaults.object(forKey: RecentFoldersStore.key) != nil
            || defaults.object(forKey: Self.zoomLevelKey) != nil
            || defaults.object(forKey: Self.darkroomTargetKey) != nil
        let storedNames = FolderNames(
            darkroom: defaults.string(forKey: Self.darkroomFolderKey) ?? (isEarlierInstall ? "Ciemnia" : FolderNames.standard.darkroom),
            album: defaults.string(forKey: Self.albumFolderKey) ?? FolderNames.standard.album
        )
        folderNames = storedNames.isValid ? storedNames : .standard
        recentFoldersStore = RecentFoldersStore(defaults: defaults)
        resumeStore = ResumeStore(defaults: defaults)
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.session?.flushPendingSaves() }
        }
        fullScreenExitObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didExitFullScreenNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let window = notification.object as? NSWindow
            MainActor.assumeIsolated {
                // Leaving full screen another way (⌃⌘F, green button) also ends F mode it started.
                guard let self, let window, window === self.presentationFullScreenWindow else { return }
                self.presentationFullScreenWindow = nil
                self.viewState.isPresenting = false
            }
        }
    }

    /// Moves the zoom level one step up (+1) or down (-1) in `zoomLevels`, clamped; the new level is persisted.
    func stepZoom(by offset: Int) {
        let levels = Self.zoomLevels
        let index = levels.firstIndex(of: zoomLevel) ?? 0
        zoomLevel = levels[min(max(index + offset, 0), levels.count - 1)]
    }

    /// "100%", "150%", ... for the active zoom level.
    var zoomLabel: String { "\(Int((zoomLevel * 100).rounded()))%" }

    var screen: Screen {
        session == nil ? .start : (isEmptyFolder ? .emptyFolder : .browse)
    }

    /// Installs the keyboard router and opens the `--open-folder` folder, once.
    func start(opening folder: URL?) {
        guard !didStart else { return }
        didStart = true
        keyboard.install(model: self)
        if let folder { openFolder(folder) }
    }

    // MARK: Folder

    /// Opens the folder of a photo file (Finder "Open With") on that photo; JPEG and ARW of a pair are one photo.
    func openPhoto(_ file: URL) {
        let file = file.standardizedFileURL
        openFolder(file.deletingLastPathComponent(), startingAt: file.deletingPathExtension().lastPathComponent)
    }

    /// Opens `url` on `photoID`, or on the remembered position when it is nil.
    func openFolder(_ url: URL, startingAt photoID: String? = nil) {
        session?.flushPendingSaves()
        let folder = url.standardizedFileURL
        let newSession: Session
        do {
            newSession = try Session(
                folder: folder, resumeID: photoID ?? resumeStore.lastPhotoID(in: folder), folderNames: folderNames
            )
        } catch {
            show(Toast(tr("Couldn’t open the folder", "Nie udało się otworzyć folderu"), subtext: folder.path))
            return
        }
        session = newSession
        isEmptyFolder = newSession.photos.isEmpty
        sheet = nil
        showShortcuts = false
        endPresentation()
        viewState.isComparing = false
        viewState.resetHolds()
        recentFoldersStore.record(RecentFolder(
            name: folder.lastPathComponent, path: folder.path, photoCount: newSession.photos.count, date: Date()
        ))
        let photos = newSession.photos
        Task { await loader.setItems(photos) }
        recordPosition()
        // The "resumed from photo N" toast only makes sense for the remembered position.
        if photoID == nil, let toast = newSession.toast { show(toast, from: newSession) }
    }

    /// Stores valid folder names and reopens the open folder on the same photo, so Darkroom and Album states
    /// are read from the new subfolders. Returns false (nothing changed) for invalid names.
    @discardableResult
    func setFolderNames(_ names: FolderNames) -> Bool {
        guard names.isValid else { return false }
        guard names != folderNames else { return true }
        folderNames = names
        defaults.set(names.darkroom, forKey: Self.darkroomFolderKey)
        defaults.set(names.album, forKey: Self.albumFolderKey)
        if let session, sheet == nil, !session.isExporting, !session.isSendingToDarkroom {
            openFolder(session.folder, startingAt: session.currentID)
        }
        return true
    }

    /// Asks for a folder (folders only) and opens it.
    func chooseFolder() {
        guard canOpenFolder else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = tr("Open", "Otwórz")
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            MainActor.assumeIsolated { self?.openFolder(url) }
        }
    }

    /// Back to the start screen.
    func closeFolder() {
        session?.flushPendingSaves()
        session = nil
        isEmptyFolder = false
        sheet = nil
        showShortcuts = false
        endPresentation()
        viewState.isComparing = false
        viewState.resetHolds()
    }

    /// Remembers the current photo so the folder reopens on it.
    func recordPosition() {
        guard let session, let id = session.currentID else { return }
        resumeStore.setLastPhotoID(id, in: session.folder)
    }

    /// Warms the previews of the two photos on each side of the current one, one at a time:
    /// next, the one after it, then previous and the one before it (browsing goes mostly forward).
    func prefetchNeighbours(of session: Session) async {
        let visible = session.visiblePhotos
        guard let id = session.currentID, let index = visible.firstIndex(where: { $0.id == id }) else { return }
        let ids = [index + 1, index + 2, index - 1, index - 2]
            .filter { visible.indices.contains($0) }
            .map { visible[$0].id }
        await loader.prefetch(ids: ids)
    }

    // MARK: F mode (photo only, full screen)

    /// Shows only the current photo; puts `window` into macOS full screen unless it already is.
    func startPresentation(in window: NSWindow?) {
        guard let session, screen == .browse, session.currentID != nil, !viewState.isPresenting else { return }
        if session.viewMode == .grid { session.toggleView() }
        if session.mode == .edit { session.exitEdit() }
        viewState.resetHolds()
        viewState.isPresenting = true
        if let window, !window.styleMask.contains(.fullScreen) {
            presentationFullScreenWindow = window
            window.toggleFullScreen(nil)
        }
        NSCursor.setHiddenUntilMouseMoves(true)
    }

    /// Back to the normal single view; leaves full screen only if F mode entered it.
    func endPresentation() {
        guard viewState.isPresenting else { return }
        viewState.isPresenting = false
        viewState.resetHolds()
        if let window = presentationFullScreenWindow {
            presentationFullScreenWindow = nil
            if window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
        }
    }

    // MARK: Messages

    /// Shows a message; one from `from` is also cleared in the session when it expires.
    func show(_ toast: Toast, from session: Session? = nil) {
        viewState.present(toast) {
            if session?.toast?.id == toast.id { session?.dismissToast() }
        }
    }

    // MARK: Shared actions (toolbar and keyboard)

    /// P / toolbar: compares the current photo with the next one, or ends the comparison.
    /// From edit mode or the grid it switches to browsing the single view first.
    func toggleCompare() {
        guard let session, session.currentID != nil else { return }
        if isComparing {
            viewState.isComparing = false
        } else {
            if session.viewMode == .grid { session.toggleView() }
            if session.mode == .edit { session.exitEdit() }
            viewState.isComparing = true
        }
        viewState.isZoomHeld = false
    }

    /// The comparison is on screen (not hidden by edit mode or the grid).
    var isComparing: Bool {
        guard let session else { return false }
        return viewState.isComparing && session.mode == .browse && session.viewMode == .single
    }

    func toggleEdit() {
        guard let session, session.currentID != nil else { return }
        viewState.isZoomHeld = false
        if session.mode == .edit && session.viewMode == .single {
            session.exitEdit()
        } else {
            session.enterEdit(tool: session.tool)
        }
    }

    func openTool(_ tool: EditTool) {
        guard let session, session.currentID != nil else { return }
        viewState.isZoomHeld = false
        if session.mode == .edit && session.viewMode == .single && session.tool == tool {
            session.exitEdit()
        } else {
            session.enterEdit(tool: tool)
        }
    }

    /// G is available: a folder with photos is open, no sheet and not in F mode (as `KeyboardRouter`).
    var canToggleGrid: Bool {
        session != nil && screen == .browse && sheet == nil && !viewState.isPresenting
    }

    /// View menu: grid ↔ single photo, like G.
    func toggleGrid() {
        guard canToggleGrid, let session else { return }
        showShortcuts = false
        session.toggleView()
    }

    /// Opening another folder would not interrupt a sheet, an export or a send to Darkroom.
    var canOpenFolder: Bool {
        guard sheet == nil, let session else { return sheet == nil }
        return !session.isExporting && !session.isSendingToDarkroom
    }

    /// Bumped by File → Open Recent → Clear Menu, so the menu and the start screen rebuild.
    var recentsVersion = 0

    /// File → New (⌘N): launches another Photo Sift instance, so several folders can be open at once.
    /// Each instance has its own window and folder; settings and recent folders are shared.
    func openNewInstance() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            guard error != nil else { return }
            Task { @MainActor [weak self] in
                self?.show(Toast(tr("Couldn’t open a new window", "Nie udało się otworzyć nowego okna")))
            }
        }
    }

    /// ⌘E is available: a folder with photos is open and no sheet or export is running.
    var canExportTargets: Bool {
        guard let session, screen == .browse, sheet == nil else { return false }
        return !session.isExporting && !session.targetIDs.isEmpty
    }

    /// ⌘E / File menu / context menu: exports the current photo or the grid selection to Album/, without a sheet.
    func exportTargets() {
        guard canExportTargets, let session else { return }
        Task { await session.exportTargets() }
    }

    /// Context menu "Show in Finder": selects the targets' JPEG (or RAW when there is none) in Finder.
    func revealTargets() {
        guard let session else { return }
        let urls = session.targetIDs.compactMap(session.photo(id:)).compactMap { $0.jpegURL ?? $0.rawURL }
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    /// Opens a sheet only when it has something to do.
    func openSheet(_ newSheet: Sheet) {
        guard let session else { return }
        switch newSheet {
        case .darkroom where session.darkroomCount == 0: return
        case .export where !session.canExport: return
        default: break
        }
        showShortcuts = false
        endPresentation()
        viewState.resetHolds()
        sheet = newSheet
    }
}

/// The window: toolbar, the screen for the current state, messages, shortcuts overlay and sheets.
struct MainWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(ViewState.self) private var viewState

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            if viewState.isPresenting, model.screen == .browse, let session = model.session {
                PresentationView(session: session)
            } else {
                MainToolbar()
                content
            }
        }
        // Strings come from `tr(_:_:)`, which SwiftUI cannot observe: rebuild everything when the language changes.
        .id(model.language)
        .background(viewState.isPresenting ? Color.black : Palette.window)
        .foregroundStyle(.white.opacity(0.9))
        .overlay { if model.showShortcuts { ShortcutsOverlay() } }
        .overlay(alignment: .bottom) {
            if let toast = viewState.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 16)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: viewState.toast)
        .sheet(item: $model.sheet) { sheet in
            if let session = model.session {
                switch sheet {
                case .darkroom: DarkroomSheet(session: session)
                case .export: ExportSheet(session: session)
                }
            }
        }
        .onChange(of: model.session?.toast) { _, toast in
            if let toast, let session = model.session { model.show(toast, from: session) }
        }
        .onChange(of: model.session?.currentID) { model.recordPosition() }
        // Editing (E, R, toolbar) and the grid end the comparison.
        .onChange(of: model.session?.mode) { _, mode in if mode == .edit { viewState.isComparing = false } }
        .onChange(of: model.session?.viewMode) { _, mode in if mode == .grid { viewState.isComparing = false } }
        .onChange(of: model.session?.photos) { _, photos in
            if let photos { Task { await model.loader.setItems(photos) } }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            viewState.resetHolds()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.screen {
        case .start:
            StartScreen()
        case .emptyFolder:
            EmptyFolderScreen()
        case .browse:
            if let session = model.session {
                switch session.viewMode {
                case .single: SinglePhotoView(session: session)
                case .grid: GridView(session: session)
                }
            }
        }
    }
}
