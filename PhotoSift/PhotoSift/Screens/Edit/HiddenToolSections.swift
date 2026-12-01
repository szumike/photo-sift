import PhotoSiftCore
import SwiftUI

/// Shared slider plumbing of the hidden tool sections: a value bound to the current photo's edit, one undo
/// step per drag.
private struct EditBindings {
    let session: Session

    func binding(_ current: Double, apply: @escaping (inout EditParams, Double) -> Void) -> Binding<Double> {
        Binding(get: { current }, set: { newValue in session.updateEdit { apply(&$0, newValue) } })
    }

    func gesture(_ isEditing: Bool) {
        if isEditing { session.beginEditGesture() } else { session.endEditGesture() }
    }

    nonisolated static func signed(_ value: Double) -> String {
        String(format: "%+.0f", value + 0).replacingOccurrences(of: "+0", with: "0")
    }

    nonisolated static func plain(_ value: Double) -> String { String(format: "%.0f", value + 0) }

    nonisolated static func ev(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        guard rounded != 0 else { return "0 EV" }
        let text = String(format: "%+.2f EV", rounded)
        return L10n.language == .pl ? text.replacingOccurrences(of: ".", with: ",") : text
    }
}

/// Small segmented switch in the style of the tone curve's channel buttons.
private struct SegmentButton: View {
    let title: String
    let isSelected: Bool
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 22)
                .background(isSelected ? .white.opacity(0.18) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

// MARK: - HSL

/// "HSL" (hidden tools): one tab per colour band (a dot, ringed when the band is changed) and three sliders
/// for the selected band: Barwa, Nasycenie, Luminancja.
/// Identifiers: `edit.hsl.band.<band>` (tabs), `edit.hsl.hue|saturation|luminance` (sliders), `edit.hsl.reset`.
struct HSLSection: View {
    let session: Session
    let hsl: HSLAdjustments

    @State private var band: HSLAdjustments.Band = .red

    var body: some View {
        let bindings = EditBindings(session: session)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 2) {
                ForEach(HSLAdjustments.Band.allCases, id: \.self) { bandButton($0) }
                Button {
                    let reset = band
                    session.updateEdit { params in
                        for component in HSLAdjustments.Component.allCases { params.hsl[component, reset] = 0 }
                    }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11))
                        .frame(width: 26, height: 22)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!isEdited(band))
                .opacity(isEdited(band) ? 1 : 0.4)
                .help(tr("Reset color: \(Self.name(band))", "Resetuj kolor: \(Self.name(band).lowercased())"))
                .padding(.leading, 4)
                .accessibilityIdentifier("edit.hsl.reset")
            }
            ForEach(HSLAdjustments.Component.allCases, id: \.self) { component in
                let current = band
                EditSlider(
                    title: Self.title(component), id: "edit.hsl.\(component.rawValue)",
                    value: bindings.binding(hsl[component, current]) { $0.hsl[component, current] = $1 },
                    range: -100...100, step: 1, neutral: 0, track: .hsl(component, current), format: EditBindings.signed,
                    onEditingChanged: bindings.gesture, keyStep: 5
                )
            }
        }
    }

    private func isEdited(_ band: HSLAdjustments.Band) -> Bool {
        HSLAdjustments.Component.allCases.contains { hsl[$0, band] != 0 }
    }

    private func bandButton(_ value: HSLAdjustments.Band) -> some View {
        let isSelected = band == value
        return Button {
            band = value
        } label: {
            Circle()
                .fill(Color(hue: value.hue / 360, saturation: 0.85, brightness: 0.95))
                .frame(width: 12, height: 12)
                .overlay(Circle().stroke(.white, lineWidth: isEdited(value) ? 1.5 : 0).padding(-3))
                .frame(maxWidth: .infinity, minHeight: 22)
                .background(isSelected ? .white.opacity(0.18) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Self.name(value))
        .accessibilityLabel(Self.name(value))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("edit.hsl.band.\(value)")
    }

    static func title(_ component: HSLAdjustments.Component) -> String {
        switch component {
        case .hue: tr("Hue", "Barwa")
        case .saturation: tr("Saturation", "Nasycenie")
        case .luminance: tr("Luminance", "Luminancja")
        }
    }

    static func name(_ band: HSLAdjustments.Band) -> String {
        switch band {
        case .red: tr("Red", "Czerwony")
        case .orange: tr("Orange", "Pomarańczowy")
        case .yellow: tr("Yellow", "Żółty")
        case .green: tr("Green", "Zielony")
        case .aqua: tr("Aqua", "Akwamaryna")
        case .blue: tr("Blue", "Niebieski")
        case .purple: tr("Purple", "Fioletowy")
        case .magenta: tr("Magenta", "Magenta")
        }
    }
}

// MARK: - Vignette

/// "Winieta" (hidden tools): amount, midpoint, feather, roundness; relative to the crop.
/// Identifiers: `edit.vignette.amount|midpoint|feather|roundness`.
struct VignetteSection: View {
    let session: Session
    let vignette: Vignette

    var body: some View {
        let bindings = EditBindings(session: session)
        VStack(alignment: .leading, spacing: 10) {
            EditSlider(
                title: tr("Amount", "Ilość"), id: "edit.vignette.amount",
                value: bindings.binding(vignette.amount) { $0.vignette.amount = $1 },
                range: -100...100, step: 1, neutral: 0, track: .exposure, format: EditBindings.signed,
                onEditingChanged: bindings.gesture, keyStep: 5
            )
            EditSlider(
                title: tr("Midpoint", "Środek"), id: "edit.vignette.midpoint",
                value: bindings.binding(vignette.midpoint) { $0.vignette.midpoint = $1 },
                range: 0...100, step: 1, neutral: Vignette.defaultMidpoint, format: EditBindings.plain,
                onEditingChanged: bindings.gesture, keyStep: 5
            )
            EditSlider(
                title: tr("Feather", "Wtapianie"), id: "edit.vignette.feather",
                value: bindings.binding(vignette.feather) { $0.vignette.feather = $1 },
                range: 0...100, step: 1, neutral: Vignette.defaultFeather, format: EditBindings.plain,
                onEditingChanged: bindings.gesture, keyStep: 5
            )
            EditSlider(
                title: tr("Roundness", "Okrągłość"), id: "edit.vignette.roundness",
                value: bindings.binding(vignette.roundness) { $0.vignette.roundness = $1 },
                range: -100...100, step: 1, neutral: 0, format: EditBindings.signed,
                onEditingChanged: bindings.gesture, keyStep: 5
            )
        }
    }
}

// MARK: - Masks

extension EditMask {
    var isLinear: Bool {
        if case .linear = shape { return true }
        return false
    }

    var symbol: String { isLinear ? "line.3.horizontal" : "circle.dashed" }

    /// "Linear 2" / "Liniowa 2": the kind and the position in the list.
    func title(at index: Int) -> String {
        "\(isLinear ? tr("Linear", "Liniowa") : tr("Radial", "Radialna")) \(index + 1)"
    }
}

/// "Maski" (hidden tools): add a linear or radial mask, and the list of masks; a click opens one for editing.
/// Identifiers: `edit.mask.addLinear`, `edit.mask.addRadial`, `edit.mask.row.<index>`.
struct MaskListSection: View {
    let session: Session
    let params: EditParams?
    @Environment(ViewState.self) private var viewState

    var body: some View {
        let masks = params?.masks ?? []
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                addButton(tr("Linear", "Liniowa"), symbol: "line.3.horizontal", id: "edit.mask.addLinear") { crop, _ in
                    EditMask.defaultLinear(in: crop)
                }
                addButton(tr("Radial", "Radialna"), symbol: "circle.dashed", id: "edit.mask.addRadial") { crop, size in
                    EditMask.defaultRadial(in: crop, canvasSize: size)
                }
            }
            ForEach(Array(masks.enumerated()), id: \.element.id) { index, mask in
                Button {
                    viewState.selectedMaskID = mask.id
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: mask.symbol)
                            .frame(width: 16)
                        Text(mask.title(at: index))
                        if mask.inverted {
                            Text(tr("inv.", "odwr.")).foregroundStyle(Palette.secondaryText)
                        }
                        Spacer()
                        if !mask.enabled {
                            Image(systemName: "eye.slash").foregroundStyle(Palette.secondaryText)
                        } else if mask.adjustments.isIdentity {
                            Text(tr("no changes", "bez zmian")).foregroundStyle(Palette.secondaryText)
                        }
                        Image(systemName: "chevron.right")
                            .foregroundStyle(Palette.secondaryText)
                    }
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("edit.mask.row.\(index)")
            }
        }
    }

    private func addButton(
        _ title: String, symbol: String, id: String, make: @escaping (CGRect, CGSize) -> EditMask
    ) -> some View {
        Button {
            guard let item = session.currentPhoto, let crop = session.currentEditParams?.crop else { return }
            let mask = make(crop, session.orientedSize(of: item))
            if session.updateEdit({ $0.masks.append(mask) }) {
                viewState.selectedMaskID = mask.id
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "plus")
                Image(systemName: symbol)
                Text(title)
            }
            .font(.system(size: 12, weight: .medium))
            .frame(maxWidth: .infinity, minHeight: 28)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(tr("Add mask: \(title.lowercased())", "Dodaj maskę: \(title.lowercased())"))
        .accessibilityIdentifier(id)
    }
}

/// Settings of the selected mask, shown in the "Maski" tab. The mask's handles are on the photo.
/// Identifiers: `edit.mask.back`, `edit.mask.enabled`, `edit.mask.delete`, `edit.mask.invert`, `edit.mask.overlay`,
/// `edit.mask.feather`, `edit.mask.<setting>`.
struct MaskPanel: View {
    let session: Session
    let mask: EditMask
    let index: Int
    @Environment(ViewState.self) private var viewState

    var body: some View {
        let bindings = EditBindings(session: session)
        let a = mask.adjustments
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Button {
                    viewState.selectedMaskID = nil
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Image(systemName: mask.symbol)
                        Text(mask.title(at: index))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 8)
                    .frame(minHeight: 24)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(tr("Back to photo settings (Esc)", "Wróć do ustawień zdjęcia (Esc)"))
                .accessibilityIdentifier("edit.mask.back")
                Spacer()
                Button {
                    update { $0.enabled.toggle() }
                } label: {
                    Image(systemName: mask.enabled ? "eye" : "eye.slash")
                        .font(.system(size: 12))
                        .foregroundStyle(mask.enabled ? Color.white : Palette.secondaryText)
                        .frame(width: 28, height: 24)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(mask.enabled ? tr("Disable mask", "Wyłącz maskę") : tr("Enable mask", "Włącz maskę"))
                .accessibilityLabel(mask.enabled ? tr("Disable mask", "Wyłącz maskę") : tr("Enable mask", "Włącz maskę"))
                .accessibilityIdentifier("edit.mask.enabled")
                Button {
                    let id = mask.id
                    viewState.selectedMaskID = nil
                    session.updateEdit { $0.masks.removeAll { $0.id == id } }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12))
                        .frame(width: 28, height: 24)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(tr("Delete mask (⌫)", "Usuń maskę (⌫)"))
                .accessibilityIdentifier("edit.mask.delete")
            }
            HStack(spacing: 4) {
                SegmentButton(title: tr("Invert", "Odwróć"), isSelected: mask.inverted, id: "edit.mask.invert") {
                    update { $0.inverted.toggle() }
                }
                SegmentButton(title: tr("Show mask  O", "Pokaż maskę  O"), isSelected: viewState.showsMaskOverlay, id: "edit.mask.overlay") {
                    viewState.showsMaskOverlay.toggle()
                }
            }
            if case .radial(let radial) = mask.shape {
                EditSlider(
                    title: tr("Feather", "Wtapianie"), id: "edit.mask.feather",
                    value: bindings.binding(radial.feather) { params, value in
                        Self.update(&params, mask.id) { mask in
                            if case .radial(var shape) = mask.shape {
                                shape.feather = value
                                mask.shape = .radial(shape)
                            }
                        }
                    },
                    range: 0...100, step: 1, neutral: 50, format: EditBindings.plain,
                    onEditingChanged: bindings.gesture, keyStep: 5
                )
            }
            EditSectionLabel(tr("Light", "Światło")).padding(.top, 4)
            slider(tr("Exposure", "Ekspozycja"), "exposure", a.exposure, \.exposure, range: -4...4, step: 0.05, track: .exposure, format: EditBindings.ev, keyStep: 0.1)
            slider(tr("Contrast", "Kontrast"), "contrast", a.contrast, \.contrast)
            slider(tr("Highlights", "Światła"), "highlights", a.highlights, \.highlights)
            slider(tr("Shadows", "Cienie"), "shadows", a.shadows, \.shadows)
            slider(tr("Clarity", "Clarity"), "clarity", a.clarity, \.clarity)
            EditSectionLabel(tr("Color", "Kolor")).padding(.top, 4)
            slider(tr("Temp", "Temperatura"), "temperature", a.temperature, \.temperature, track: .temperature)
            slider(tr("Tint", "Tint"), "tint", a.tint, \.tint, track: .tint)
            slider(tr("Vibrance", "Vibrance"), "vibrance", a.vibrance, \.vibrance, track: .vibrance)
            slider(tr("Saturation", "Nasycenie"), "saturation", a.saturation, \.saturation, track: .vibrance)
        }
        .padding(.top, 16)
    }

    private func slider(
        _ title: String, _ key: String, _ value: Double, _ path: WritableKeyPath<MaskAdjustments, Double>,
        range: ClosedRange<Double> = -100...100, step: Double = 1, track: SliderTrack = .plain,
        format: @escaping (Double) -> String = EditBindings.signed, keyStep: Double = 5
    ) -> some View {
        let bindings = EditBindings(session: session)
        let id = mask.id
        return EditSlider(
            title: title, id: "edit.mask.\(key)",
            value: bindings.binding(value) { params, newValue in
                Self.update(&params, id) { $0.adjustments[keyPath: path] = newValue }
            },
            range: range, step: step, neutral: 0, track: track, format: format,
            onEditingChanged: bindings.gesture, keyStep: keyStep
        )
    }

    private func update(_ change: @escaping (inout EditMask) -> Void) {
        let id = mask.id
        session.updateEdit { Self.update(&$0, id, change) }
    }

    static func update(_ params: inout EditParams, _ id: UUID, _ change: (inout EditMask) -> Void) {
        guard let index = params.masks.firstIndex(where: { $0.id == id }) else { return }
        change(&params.masks[index])
    }
}
