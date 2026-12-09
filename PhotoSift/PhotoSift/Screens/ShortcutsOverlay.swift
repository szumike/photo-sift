import PhotoSiftCore
import SwiftUI

/// "Keyboard shortcuts" cheat sheet. Open/close keys are handled by `KeyboardRouter`; a click on the dim area closes it.
/// Shortcuts come only from the table in `docs/workflow.md`.
/// Identifiers: `overlay.shortcuts`, `shortcut.<keys>` per row (e.g. `shortcut.G`, `shortcut.M`, `shortcut.D`).
struct ShortcutsOverlay: View {
    @Environment(AppModel.self) private var model

    private struct Shortcut: Identifiable {
        let label: String
        let keys: [String]
        /// Stable accessibility id (`shortcut.<id>`), independent of the language of the key labels.
        let id: String

        init(label: String, keys: [String], id: String? = nil) {
            self.label = label
            self.keys = keys
            self.id = id ?? keys.joined()
        }
    }

    private struct Group: Identifiable {
        let title: String
        let items: [Shortcut]
        var id: String { title }
    }

    /// Computed, so the labels follow the current interface language.
    private static var groups: [Group] { [
        Group(title: tr("Navigation", "Nawigacja"), items: [
            Shortcut(label: tr("Next / previous photo", "Następne / poprzednie zdjęcie"), keys: ["→", "←"]),
            Shortcut(label: tr("Grid ↔ single photo", "Siatka ↔ pojedyncze zdjęcie"), keys: ["G"]),
            Shortcut(label: tr("Compare with the next photo", "Porównaj z następnym zdjęciem"), keys: ["C"]),
            Shortcut(label: tr("Photo only, full screen", "Tylko zdjęcie, pełny ekran"), keys: ["F"]),
            Shortcut(label: tr("Window full screen", "Pełny ekran okna"), keys: ["⌃⌘F"]),
            Shortcut(label: tr("Open photo from the grid", "Otwórz zdjęcie z siatki"), keys: ["Enter", tr("double-click", "dwuklik")], id: "Enterdwuklik"),
            Shortcut(label: tr("Filters: All / Darkroom / Edited / To delete", "Filtry: Wszystkie / Ciemnia / Edytowane / Do usunięcia"), keys: ["⌘1", "⌘2", "⌘3", "⌘4"]),
            Shortcut(label: tr("Open folder", "Otwórz folder"), keys: ["⌘O"]),
            Shortcut(label: tr("New window (another instance)", "Nowe okno (kolejna instancja)"), keys: ["⌘N"]),
            Shortcut(label: tr("Settings", "Ustawienia"), keys: ["⌘,"]),
        ]),
        Group(title: tr("Decisions", "Decyzje"), items: [
            Shortcut(label: tr("Move to Trash right away", "Usuń od razu do Kosza"), keys: ["⌫"]),
            Shortcut(label: tr("Mark for deletion on export", "Do usunięcia przy eksporcie"), keys: ["X"]),
            Shortcut(label: tr("Darkroom", "Ciemnia"), keys: ["P"]),
            Shortcut(label: tr("Export photo to the album folder", "Eksportuj zdjęcie do folderu albumu"), keys: ["⌘E"]),
        ]),
        Group(title: tr("Preview (hold)", "Podgląd (przytrzymaj)"), items: [
            Shortcut(label: tr("Zoom", "Zoom"), keys: ["Z"]),
            Shortcut(label: tr("While zoomed: zoom in / out one step", "Przy zoomie: przybliż / oddal o stopień"), keys: ["=", "-"]),
            Shortcut(label: tr("Before/after", "Przed/po"), keys: ["M"]),
            Shortcut(label: tr("RAW preview", "Podgląd RAW"), keys: ["B"]),
        ]),
        Group(title: tr("Edit", "Edycja"), items: [
            Shortcut(label: tr("Light", "Światło"), keys: ["D"]),
            Shortcut(label: tr("Crop and straighten", "Kadr i prostowanie"), keys: ["R"]),
            Shortcut(label: tr("Back from editing to browsing", "Powrót z edycji do przeglądania"), keys: ["D", "Esc"]),
            Shortcut(label: tr("Reset edits", "Resetuj edycję"), keys: ["⇧⌘R"]),
            Shortcut(label: tr("Undo / redo edit", "Cofnij / ponów edycję"), keys: ["⌘Z", "⇧⌘Z"]),
            Shortcut(label: tr("Exit editing / clear selection", "Wyjście z edycji / wyczyszczenie zaznaczenia"), keys: ["Esc"]),
        ]),
        Group(title: tr("Light and color settings", "Ustawienia światła i koloru"), items: [
            Shortcut(label: tr("Copy", "Kopiuj"), keys: ["⇧⌘C"]),
            Shortcut(label: tr("Paste", "Wklej"), keys: ["⇧⌘V"]),
        ]),
        Group(title: tr("Selection", "Zaznaczanie"), items: [
            Shortcut(label: tr("Select all (grid)", "Zaznacz wszystkie (siatka)"), keys: ["⌘A"]),
            Shortcut(label: tr("Move around the grid", "Poruszanie się po siatce"), keys: ["←", "↑", "↓", "→"]),
            Shortcut(label: tr("Keyboard shortcuts", "Ściąga skrótów"), keys: ["?"]),
        ]),
    ] }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .contentShape(Rectangle())
                .onTapGesture { model.showShortcuts = false }
            dialog
        }
        .background { Color.clear.accessibilityIdentifier("overlay.shortcuts") }
    }

    private var dialog: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tr("Keyboard shortcuts", "Skróty klawiszowe")).font(.system(size: 17, weight: .semibold))
                Spacer()
                HStack(spacing: 4) {
                    KeyCap("?")
                    Text(tr("or", "lub"))
                    KeyCap("esc")
                    Text(tr("closes", "zamyka"))
                }
                .font(.system(size: 12))
                .foregroundStyle(Palette.secondaryText)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 28, alignment: .top), count: 3), alignment: .leading, spacing: 4) {
                ForEach(Self.groups) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(group.title.uppercased())
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Palette.secondaryText)
                            .padding(.top, 16).padding(.bottom, 4)
                        ForEach(group.items) { item in
                            HStack(spacing: 10) {
                                Text(item.label).font(.system(size: 12.5))
                                Spacer(minLength: 6)
                                HStack(spacing: 3) { ForEach(item.keys, id: \.self) { KeyCap($0) } }
                            }
                            .padding(.vertical, 5)
                            .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.06)).frame(height: 0.5) }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("shortcut.\(item.id)")
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
        }
        .padding(.horizontal, 30).padding(.top, 26).padding(.bottom, 24)
        .frame(width: 880)
        .background(Color(red: 40 / 255, green: 40 / 255, blue: 42 / 255, opacity: 0.97), in: RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.6), radius: 40, y: 30)
    }
}

private struct KeyCap: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
            .foregroundStyle(.white.opacity(0.9))
    }
}
