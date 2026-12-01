import PhotoSiftCore
import SwiftUI

/// The Settings window (⌘,): language, zoom level, Darkroom target and the Darkroom / Album folder names.
/// Identifiers: `settings.language`, `settings.language.en|pl`, `settings.zoomLevel`, `settings.zoomLevel.<percent>`
/// per option, `settings.darkroomTarget`, `settings.darkroomTarget.folder|photos`, `settings.folder.darkroom`,
/// `settings.folder.album`, `settings.folder.error`.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var darkroomName = ""
    @State private var albumName = ""

    var body: some View {
        @Bindable var model = model
        Form {
            Picker(tr("Language", "Język"), selection: $model.language) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Text(language.displayName)
                        .tag(language)
                        .accessibilityIdentifier("settings.language.\(language.rawValue)")
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("settings.language")
            Picker(tr("Zoom level", "Powiększenie zoomu"), selection: $model.zoomLevel) {
                ForEach(AppModel.zoomLevels, id: \.self) { level in
                    Text("\(Int((level * 100).rounded()))%")
                        .tag(level)
                        .accessibilityIdentifier("settings.zoomLevel.\(Int((level * 100).rounded()))")
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("settings.zoomLevel")
            Picker(tr("“Send to Darkroom” target", "Cel „Do Ciemni”"), selection: $model.darkroomTarget) {
                Text(tr("Folder \(model.folderNames.darkroom)/", "Folder \(model.folderNames.darkroom)/"))
                    .tag(DarkroomTarget.folder)
                    .accessibilityIdentifier("settings.darkroomTarget.folder")
                Text(tr("Photos", "Zdjęcia (Photos)"))
                    .tag(DarkroomTarget.photos)
                    .accessibilityIdentifier("settings.darkroomTarget.photos")
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("settings.darkroomTarget")
            Section {
                TextField(tr("Darkroom folder", "Folder Ciemni"), text: $darkroomName)
                    .onSubmit(applyFolderNames)
                    .accessibilityIdentifier("settings.folder.darkroom")
                TextField(tr("Album folder", "Folder Album"), text: $albumName)
                    .onSubmit(applyFolderNames)
                    .accessibilityIdentifier("settings.folder.album")
                if !pendingNames.isValid {
                    Text(tr(
                        "Names must be different, not empty, without “/” or “:” and not start with a dot.",
                        "Nazwy muszą się różnić, nie mogą być puste, zawierać „/” ani „:” ani zaczynać się kropką."
                    ))
                    .font(.caption)
                    .foregroundStyle(Palette.red)
                    .accessibilityIdentifier("settings.folder.error")
                }
            } header: {
                Text(tr("Subfolders of the session folder", "Podfoldery folderu sesji"))
            } footer: {
                Text(tr(
                    "Applied with Return or when Settings close. The open folder is reloaded; existing subfolders are not renamed.",
                    "Zmiana działa po Return albo po zamknięciu Ustawień. Otwarty folder zostanie wczytany ponownie; istniejące podfoldery nie zmieniają nazwy."
                ))
                .font(.caption)
                .foregroundStyle(Palette.secondaryText)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize()
        .onAppear {
            darkroomName = model.folderNames.darkroom
            albumName = model.folderNames.album
        }
        .onDisappear(perform: applyFolderNames)
    }

    private var pendingNames: FolderNames { FolderNames(darkroom: darkroomName, album: albumName) }

    private func applyFolderNames() {
        model.setFolderNames(pendingNames)
    }
}
