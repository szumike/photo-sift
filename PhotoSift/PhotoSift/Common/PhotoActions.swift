import PhotoSiftCore
import SwiftUI

/// File menu: New (another app instance), Open…, Open Recent and Export to Album/ (⌘E), all in the `.newItem`
/// group, so the system's Close (⌘W) stays last. View menu: grid ↔ single photo.
/// The keyboard router handles ⌘O, ⌘E and G first; the items make them discoverable.
struct PhotoCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(tr("New", "Nowe")) { model.openNewInstance() }
                .keyboardShortcut("n", modifiers: .command)
            Button(tr("Open…", "Otwórz…")) { model.chooseFolder() }
                .keyboardShortcut("o", modifiers: .command)
                .disabled(!model.canOpenFolder)
            openRecent
            Divider()
            Button(tr("Export to \(model.folderNames.album)/", "Eksportuj do \(model.folderNames.album)/")) {
                model.exportTargets()
            }
            .keyboardShortcut("e", modifiers: .command)
            .disabled(!model.canExportTargets)
            Divider()
        }
        CommandGroup(before: .toolbar) {
            // No key equivalent: a bare G in the menu would also fire while typing in a text field (Settings).
            Button(gridTitle) { model.toggleGrid() }
                .disabled(!model.canToggleGrid)
            Divider()
        }
    }

    private var gridTitle: String {
        model.session?.viewMode == .grid
            ? tr("Show Single Photo", "Pokaż pojedyncze zdjęcie")
            : tr("Show Grid", "Pokaż siatkę")
    }

    private var openRecent: some View {
        // Read the open folder so the list is rebuilt after every folder change.
        _ = model.session?.folder
        let folders = model.recentFoldersStore.folders()
        return Menu(tr("Open Recent", "Otwórz ostatnie")) {
            ForEach(folders, id: \.path) { folder in
                Button(folder.name) { model.openFolder(URL(fileURLWithPath: folder.path, isDirectory: true)) }
            }
            Divider()
            Button(tr("Clear Menu", "Wyczyść menu")) {
                model.recentFoldersStore.clear()
                model.recentsVersion += 1
            }
            .disabled(folders.isEmpty)
        }
        .disabled(!model.canOpenFolder)
        .id(model.recentsVersion)
    }
}

/// Right-click menu of a photo (stage, filmstrip, grid): export, Darkroom, deletion mark, Show in Finder.
/// `prepare` makes the clicked photo the target first (e.g. selects it), so the actions apply to it
/// exactly as the keyboard shortcuts would.
struct PhotoContextMenu: ViewModifier {
    let session: Session
    let item: PhotoItem
    var prepare: () -> Void = {}
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.contextMenu { menu }
    }

    @ViewBuilder
    private var menu: some View {
        Button(tr("Export to \(session.folderNames.album)/", "Eksportuj do \(session.folderNames.album)/")) {
            prepare()
            model.exportTargets()
        }
        .keyboardShortcut("e", modifiers: .command)
        .disabled(session.isExporting || model.sheet != nil)
        Divider()
        Button(session.isMarked(item) ? tr("Unmark Darkroom", "Bez Ciemni") : tr("Mark for Darkroom", "Do Ciemni")) {
            prepare()
            session.toggleDarkroom()
        }
        .keyboardShortcut("p", modifiers: [])
        Button(session.isMarkedForDeletion(item)
            ? tr("Unmark for Deletion", "Bez usuwania")
            : tr("Mark for Deletion", "Do usunięcia")) {
            prepare()
            session.toggleDeletion()
        }
        .keyboardShortcut("x", modifiers: [])
        Divider()
        Button(tr("Show in Finder", "Pokaż w Finderze")) {
            prepare()
            model.revealTargets()
        }
    }
}

extension View {
    func photoContextMenu(session: Session, item: PhotoItem, prepare: @escaping () -> Void = {}) -> some View {
        modifier(PhotoContextMenu(session: session, item: item, prepare: prepare))
    }
}
