import PhotoSiftCore
import SwiftUI

/// "Światło": copy and paste buttons for all of its settings, the exposure, contrast, highlights and
/// shadows sliders, "Balans bieli" (temperature and tint) and "Kolor" (vibrance).
/// Identifiers: `edit.copy`, `edit.paste`, `edit.temperature`, `edit.temperature.value`,
/// `edit.tint`, `edit.tint.value`, `edit.exposure`, `edit.exposure.value`, `edit.contrast`, `edit.contrast.value`,
/// `edit.vibrance`, `edit.vibrance.value`, and in the hidden tools mode `edit.clarity`, `edit.clarity.value`
/// and those of `ToneCurveEditor`, `HSLSection` and `VignetteSection`,
/// `edit.highlights`, `edit.highlights.value`, `edit.shadows`, `edit.shadows.value`.
struct WhiteBalanceSection: View {
    let session: Session
    /// Highlights, shadows, clarity and the tone curve: only in the hidden tools mode (⇧⌘D).
    let showsHiddenTools: Bool

    var body: some View {
        let params = session.currentEditParams
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                EditSectionLabel(tr("Light", "Światło"))
                Spacer()
                HStack(spacing: 4) {
                    iconButton("doc.on.doc", help: tr("Copy light and color settings (⇧⌘C)", "Kopiuj ustawienia światła i koloru (⇧⌘C)"), id: "edit.copy") {
                        session.copyEdit()
                    }
                    iconButton(
                        "doc.on.clipboard",
                        help: pasteHelp,
                        id: "edit.paste",
                        disabled: session.editClipboard == nil
                    ) {
                        session.pasteEdit()
                    }
                }
            }
            EditSlider(
                title: tr("Exposure", "Ekspozycja"), id: "edit.exposure",
                value: binding(params?.exposure ?? 0) { $0.exposure = $1 },
                range: -2...2, step: 0.05, neutral: 0, track: .exposure, format: Self.formatEV,
                onEditingChanged: gesture, keyStep: 0.1
            )
            EditSlider(
                title: tr("Contrast", "Kontrast"), id: "edit.contrast",
                value: binding(params?.contrast ?? 0) { $0.contrast = $1 },
                range: -100...100, step: 1, neutral: 0, track: .plain, format: Self.format,
                onEditingChanged: gesture, keyStep: 5
            )
            .padding(.bottom, showsHiddenTools ? 0 : 14)
            if showsHiddenTools {
                EditSlider(
                    title: tr("Highlights", "Światła"), id: "edit.highlights",
                    value: binding(params?.highlights ?? 0) { $0.highlights = $1 },
                    range: -100...100, step: 1, neutral: 0, track: .plain, format: Self.format,
                    onEditingChanged: gesture, keyStep: 5
                )
                EditSlider(
                    title: tr("Shadows", "Cienie"), id: "edit.shadows",
                    value: binding(params?.shadows ?? 0) { $0.shadows = $1 },
                    range: -100...100, step: 1, neutral: 0, track: .plain, format: Self.format,
                    onEditingChanged: gesture, keyStep: 5
                )
                EditSlider(
                    title: tr("Clarity", "Clarity"), id: "edit.clarity",
                    value: binding(params?.clarity ?? 0) { $0.clarity = $1 },
                    range: -100...100, step: 1, neutral: 0, track: .plain, format: Self.format,
                    onEditingChanged: gesture, keyStep: 5
                )
                .padding(.bottom, 14)
            }
            EditSectionLabel(tr("White balance", "Balans bieli"))
            EditSlider(
                title: tr("Temp", "Temperatura"), id: "edit.temperature",
                value: binding(params?.temperature ?? 0) { $0.temperature = $1 },
                range: -EditRenderer.WhiteBalance.temperatureLimit...EditRenderer.WhiteBalance.temperatureLimit,
                step: 1, neutral: 0, track: .temperature, format: Self.format,
                onEditingChanged: gesture, keyStep: 5
            )
            EditSlider(
                title: tr("Tint", "Tint"), id: "edit.tint",
                value: binding(params?.tint ?? 0) { $0.tint = $1 },
                range: -100...100, step: 1, neutral: 0, track: .tint, format: Self.format,
                onEditingChanged: gesture, keyStep: 5
            )
            .padding(.bottom, 14)
            EditSectionLabel(tr("Color", "Kolor"))
            EditSlider(
                title: tr("Vibrance", "Vibrance"), id: "edit.vibrance",
                value: binding(params?.vibrance ?? 0) { $0.vibrance = $1 },
                range: -100...100, step: 1, neutral: 0, track: .vibrance, format: Self.format,
                onEditingChanged: gesture, keyStep: 5
            )
            if showsHiddenTools {
                EditSlider(
                    title: tr("Saturation", "Nasycenie"), id: "edit.saturation",
                    value: binding(params?.saturation ?? 0) { $0.saturation = $1 },
                    range: -100...100, step: 1, neutral: 0, track: .vibrance, format: Self.format,
                    onEditingChanged: gesture, keyStep: 5
                )
                EditSectionLabel(tr("Tone curve", "Krzywa"))
                    .padding(.top, 14)
                ToneCurveEditor(session: session, curves: params?.curves ?? .identity)
                EditSectionLabel("HSL")
                    .padding(.top, 14)
                HSLSection(session: session, hsl: params?.hsl ?? .identity)
                EditSectionLabel(tr("Vignette", "Winieta"))
                    .padding(.top, 14)
                VignetteSection(session: session, vignette: params?.vignette ?? .none)
            }
        }
        .padding(.top, 16)
    }

    private var pasteHelp: String {
        session.targetIDs.count > 1
            ? tr("Paste settings to \(session.targetIDs.count) selected (⇧⌘V)", "Wklej ustawienia na \(session.targetIDs.count) zaznaczone (⇧⌘V)")
            : tr("Paste settings (⇧⌘V)", "Wklej ustawienia (⇧⌘V)")
    }

    private static func format(_ value: Double) -> String {
        String(format: "%+.0f", value + 0).replacingOccurrences(of: "+0", with: "0")
    }

    /// "+0,5 EV" with the decimal comma in Polish ("+0.5 EV" in English); zero reads "0 EV".
    private static func formatEV(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        guard rounded != 0 else { return "0 EV" }
        let text = String(format: "%+.1f EV", rounded)
        return L10n.language == .pl ? text.replacingOccurrences(of: ".", with: ",") : text
    }

    private func gesture(_ isEditing: Bool) {
        if isEditing { session.beginEditGesture() } else { session.endEditGesture() }
    }

    private func binding(_ current: Double, apply: @escaping (inout EditParams, Double) -> Void) -> Binding<Double> {
        Binding(
            get: { current },
            set: { newValue in session.updateEdit { apply(&$0, newValue) } }
        )
    }

    private func iconButton(
        _ symbol: String, help: String, id: String, disabled: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12))
                .frame(width: 28, height: 24)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityIdentifier(id)
    }
}
