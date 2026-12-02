import PhotoSiftCore
import SwiftUI

/// "Send to Darkroom": confirms moving the marked photos' ARW (+ XMP) to the Darkroom folder, or importing the ARW into Photos
/// (the target is a setting).
/// Enter confirms, Esc cancels. Identifiers: `sheet.darkroom`, `sheet.darkroom.text`, `sheet.darkroom.files`,
/// `sheet.darkroom.note`, `sheet.darkroom.progress`, `sheet.darkroom.cancel`, `sheet.darkroom.confirm`.
struct DarkroomSheet: View {
    let session: Session
    @Environment(AppModel.self) private var model

    private var target: DarkroomTarget { model.darkroomTarget }
    private var albumTitle: String { session.folder.lastPathComponent }

    /// Set on the first confirm so a second Enter cannot start another send or close the sheet early.
    @State private var isConfirming = false

    private var items: [PhotoItem] { session.darkroomPending }

    var body: some View {
        let items = items
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "moon.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(Palette.amber)
                    .frame(width: 40, height: 40)
                    .background(Palette.amber.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("Send to Darkroom", "Do Ciemni")).font(.system(size: 15, weight: .semibold))
                    Text(descriptionText(count: items.count))
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("sheet.darkroom.text")
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(items) { item in
                        let name = item.rawURL?.lastPathComponent ?? item.id
                        Text(target == .photos
                            ? tr("\(name) → Photos: \(albumTitle)", "\(name) → Zdjęcia: \(albumTitle)")
                            : "\(name) + .xmp → \(session.folderNames.darkroom)/")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Palette.secondaryText)
                            .padding(.vertical, 5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 10)
            }
            .frame(maxHeight: 140)
            .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityIdentifier("sheet.darkroom.files")
            Text(target == .photos
                ? tr(
                    "These photos won’t be exported by Photo Sift — you’ll edit them in the Photos app.",
                    "Te zdjęcia nie trafią do eksportu z Photo Sift — obrobisz je w aplikacji Zdjęcia.")
                : tr(
                    "These photos won’t be exported by Photo Sift — export the finished files to \(session.folderNames.album)/ from Lightroom.",
                    "Te zdjęcia nie trafią do eksportu z Photo Sift — gotowe pliki wyeksportujesz do \(session.folderNames.album)/ z Lightrooma."))
                .font(.system(size: 11.5))
                .foregroundStyle(Palette.amber)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("sheet.darkroom.note")
            HStack {
                if session.isSendingToDarkroom {
                    ProgressView().controlSize(.small)
                    Text(tr("Adding to Photos…", "Dodawanie do Zdjęć…"))
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("sheet.darkroom.progress")
                }
                Spacer()
                Button(tr("Cancel", "Anuluj")) { model.sheet = nil }
                    .keyboardShortcut(.cancelAction)
                    .disabled(session.isSendingToDarkroom)
                    .accessibilityIdentifier("sheet.darkroom.cancel")
                Button(target == .photos ? tr("Add to Photos", "Dodaj do Zdjęć") : tr("Move RAWs", "Przenieś RAW-y")) { confirm() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.primary)
                    .disabled(session.isSendingToDarkroom)
                    .accessibilityIdentifier("sheet.darkroom.confirm")
            }
        }
        .padding(20)
        .frame(width: 480)
        .background(Palette.toolbar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sheet.darkroom")
    }

    private func descriptionText(count: Int) -> String {
        switch target {
        case .folder:
            tr(
                "\(L10n.rawFiles(count)) will be copied to \(session.folderNames.darkroom)/ (together with their XMP files). Files in the folder stay in place.",
                "\(L10n.rawFiles(count)) zostanie skopiowanych do \(session.folderNames.darkroom)/ (razem z plikami XMP). Pliki w folderze zostają na miejscu.")
        case .photos:
            tr(
                "\(L10n.rawFiles(count)) will be added to the “\(albumTitle)” album in Photos. Files in the folder stay unchanged.",
                "\(L10n.rawFiles(count)) zostanie dodanych do albumu „\(albumTitle)” w Zdjęciach. Pliki w folderze zostają bez zmian.")
        }
    }

    /// The sheet stays open (with a progress indicator) until the send finishes.
    private func confirm() {
        guard !isConfirming else { return }
        isConfirming = true
        let target = target
        Task {
            await session.sendToDarkroom(target: target)
            model.sheet = nil
        }
    }
}
