import AppKit
import PhotoSiftCore

/// Maps every shortcut of `docs/workflow.md` to `Session` and `AppModel` actions.
///
/// Uses a local `NSEvent` monitor, so it sees keyUp (hold Z, M and B) and ⌘-shortcuts before the menu does,
/// whatever view has focus. A text field or a focused slider keeps its own keys.
@MainActor
final class KeyboardRouter {
    private enum Key: Equatable {
        case left, right, up, down, delete, enter, escape
        case character(String)

        init(_ event: NSEvent) {
            switch event.keyCode {
            case 123: self = .left
            case 124: self = .right
            case 125: self = .down
            case 126: self = .up
            case 51, 117: self = .delete
            // Return, keypad Enter, and the legacy Enter key (52) that XCUITest synthesizes for `.enter`.
            case 36, 52, 76: self = .enter
            case 53: self = .escape
            default:
                if event.characters == "?" {
                    self = .character("?")
                } else {
                    self = .character(event.charactersIgnoringModifiers?.lowercased() ?? "")
                }
            }
        }

        var isArrow: Bool { [.left, .right, .up, .down].contains(self) }
    }

    private weak var model: AppModel?
    private var monitor: Any?

    func install(model: AppModel) {
        guard monitor == nil else { return }
        self.model = model
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            let consumed = MainActor.assumeIsolated { self?.handle(event) ?? false }
            return consumed ? nil : event
        }
    }

    /// Returns true when the event was handled and must not travel further.
    private func handle(_ event: NSEvent) -> Bool {
        guard let model, let window = NSApp.keyWindow, !(window is NSPanel), window.sheetParent == nil,
              window.identifier?.rawValue.contains("Settings") != true else { return false }
        let key = Key(event)
        if event.type == .keyUp {
            releaseHold(key, model.viewState)
            return false
        }
        if let responder = window.firstResponder {
            if responder is NSText { return false }
            if responder is NSSlider && key.isArrow { return false }
        }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])

        if model.showShortcuts {
            guard key == .escape || key == .character("?") else { return false }
            model.showShortcuts = false
            return true
        }
        if model.sheet != nil { return false }
        // keyCode 3 is F; with ⌃ the characters are a control code, so match the key, not the text.
        if modifiers == [.command, .control] && event.keyCode == 3 {
            window.toggleFullScreen(nil)
            return true
        }
        // ⇧⌘D (keyCode 2): the hidden tools mode.
        if modifiers == [.command, .shift] && event.keyCode == 2 {
            model.hiddenToolsEnabled.toggle()
            // The "Maski" tab disappears with the mode.
            if !model.hiddenToolsEnabled, let session = model.session, session.tool == .masks {
                session.enterEdit(tool: .color)
            }
            return true
        }
        if modifiers == .command && key == .character("o") {
            model.chooseFolder()
            return true
        }
        if modifiers == .shift && key == .character("?") {
            model.showShortcuts = true
            return true
        }
        guard let session = model.session else { return false }
        guard model.screen == .browse else { return false }
        if event.isARepeat && modifiers.isEmpty && [.character("z"), .character("m"), .character("b"), .character("c"), .character("x"), .character("f"), .character("p"), .delete].contains(key) { return true }
        // ⌘E: export the current photo (or the grid selection) to Album/, in every view.
        if modifiers == .command && key == .character("e") {
            model.exportTargets()
            return true
        }
        if model.viewState.isPresenting { return handlePresentation(key, modifiers, session, model) }
        if modifiers.isEmpty && key == .character("f") {
            model.startPresentation(in: window)
            return true
        }
        return session.viewMode == .grid
            ? handleGrid(key, modifiers, session, model)
            : handleSingle(key, modifiers, session, model)
    }

    /// The mask open in the "Maski" tab (hidden tools), when the current photo has it.
    private func openMaskID(_ session: Session, _ model: AppModel) -> UUID? {
        guard model.hiddenToolsEnabled, session.mode == .edit, session.tool == .masks,
              let id = model.viewState.selectedMaskID,
              session.currentEditParams?.masks.contains(where: { $0.id == id }) == true else { return nil }
        return id
    }

    private func releaseHold(_ key: Key, _ viewState: ViewState) {
        if key == .character("z") { viewState.isZoomHeld = false }
        if key == .character("m") { viewState.isBeforeHeld = false }
        if key == .character("b") { viewState.isRawHeld = false }
    }

    private func handleSingle(_ key: Key, _ modifiers: NSEvent.ModifierFlags, _ session: Session, _ model: AppModel) -> Bool {
        let viewState = model.viewState
        let comparing = model.isComparing
        switch (modifiers, key) {
        // In the comparison the pair moves by one; → stops when the right photo is the last one.
        case ([], .right): comparing ? session.nextPair() : session.next()
        case ([], .left): session.previous()
        case ([], .character("c")): model.toggleCompare()
        case ([], .delete):
            // With a mask open, ⌫ removes the mask, never the photo.
            if let maskID = openMaskID(session, model) {
                viewState.selectedMaskID = nil
                session.updateEdit { $0.masks.removeAll { $0.id == maskID } }
            } else {
                session.delete()
            }
        case ([], .character("o")):
            guard openMaskID(session, model) != nil else { return false }
            viewState.showsMaskOverlay.toggle()
        case ([.command, .shift], .character("r")): session.resetEdit()
        case ([], .character("p")): session.toggleDarkroom()
        case ([], .character("x")): session.toggleDeletion()
        // D toggles editing (as Develop in Lightroom Classic): opens Light, or leaves edit mode from any tab.
        case ([], .character("d")): session.mode == .edit ? session.exitEdit() : model.openTool(.color)
        case ([], .character("r")): model.openTool(.crop)
        case ([], .character("g")): session.toggleView()
        case ([], .character("z")):
            if canZoom(session) && session.currentID != nil { viewState.isZoomHeld = true }
        // While zoom is held (Z or mouse): = / + one level closer, - one level back.
        case ([], .character("=")), ([.shift], .character("=")), ([.shift], .character("+")), ([], .character("-")):
            guard viewState.isZoomHeld else { return false }
            model.stepZoom(by: key == .character("-") ? -1 : 1)
        case ([], .character("m")):
            if session.currentID != nil { viewState.isBeforeHeld = true }
        case ([], .character("b")):
            if session.currentID != nil { viewState.isRawHeld = true }
        case ([], .escape):
            if comparing {
                viewState.isComparing = false
            } else if openMaskID(session, model) != nil {
                viewState.selectedMaskID = nil
            } else if session.mode == .edit {
                session.exitEdit()
            }
        case ([], .enter):
            guard session.mode == .edit, session.tool == .crop else { return false }
            session.exitEdit()
        default: return handleShared(key, modifiers, session)
        }
        return true
    }

    /// F mode: browsing and decisions as in the single view; editing and the grid are off.
    private func handlePresentation(_ key: Key, _ modifiers: NSEvent.ModifierFlags, _ session: Session, _ model: AppModel) -> Bool {
        switch (modifiers, key) {
        case ([], .character("f")), ([], .escape): model.endPresentation()
        case ([], .character("r")), ([], .character("d")), ([], .character("g")), ([], .enter): break
        case ([.command], .character("a")), ([.command, .shift], .character("r")): break
        default: return handleSingle(key, modifiers, session, model)
        }
        return true
    }

    private func handleGrid(_ key: Key, _ modifiers: NSEvent.ModifierFlags, _ session: Session, _ model: AppModel) -> Bool {
        switch (modifiers, key) {
        case ([], .right): session.moveCurrent(by: 1)
        case ([], .left): session.moveCurrent(by: -1)
        case ([], .down): session.moveCurrent(by: model.viewState.gridColumns)
        case ([], .up): session.moveCurrent(by: -model.viewState.gridColumns)
        case ([], .enter): if let id = session.currentID { session.openInSingle(id) }
        case ([], .delete): session.delete()
        case ([], .character("p")): session.toggleDarkroom()
        case ([], .character("x")): session.toggleDeletion()
        case ([], .character("g")): session.toggleView()
        case ([], .character("c")): model.toggleCompare()
        case ([], .character("d")): model.openTool(.color)
        case ([], .character("r")): model.openTool(.crop)
        case ([], .escape): session.clearSelection()
        default: return handleShared(key, modifiers, session)
        }
        return true
    }

    /// Shortcuts that behave the same in the single view and the grid.
    private func handleShared(_ key: Key, _ modifiers: NSEvent.ModifierFlags, _ session: Session) -> Bool {
        switch (modifiers, key) {
        case ([.command], .character("z")): session.undoEdit()
        case ([.command, .shift], .character("z")): session.redoEdit()
        case ([.command, .shift], .character("c")): session.copyEdit()
        case ([.command, .shift], .character("v")): session.pasteEdit()
        case ([.command], .character("a")): session.selectAll()
        case ([.command], .character("1")): session.setFilter(.all)
        case ([.command], .character("2")): session.setFilter(.darkroom)
        case ([.command], .character("3")): session.setFilter(.edited)
        case ([.command], .character("4")): session.setFilter(.deletion)
        default: return false
        }
        return true
    }

    /// Zoom is not available while the crop tool is open, unless the photo is locked (then there is no crop).
    private func canZoom(_ session: Session) -> Bool {
        guard session.mode == .edit, session.tool == .crop else { return true }
        return session.currentPhoto.map(session.isEditLocked) ?? true
    }
}
