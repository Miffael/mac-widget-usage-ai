import SwiftUI

/// A soft toggle: a sunken track with a raised knob that slides across.
/// When on, an accent glow fills the track behind the knob.
public struct SoftToggle: View {
    let isOn: Bool
    let isEnabled: Bool
    let onChange: (Bool) -> Void

    @Environment(\.colorScheme) private var scheme

    public init(isOn: Bool, isEnabled: Bool = true, onChange: @escaping (Bool) -> Void) {
        self.isOn = isOn
        self.isEnabled = isEnabled
        self.onChange = onChange
    }

    public var body: some View {
        let palette = SoftPalette(scheme)
        let width: CGFloat = 50, height: CGFloat = 28, knob: CGFloat = 22

        ZStack(alignment: isOn ? .trailing : .leading) {
            SoftSurface(Capsule(), depth: -1, elevation: 4)
            Capsule()
                .fill(palette.accent.opacity(isOn ? 0.85 : 0))
                .padding(4)
            SoftSurface(Circle(), depth: 1, elevation: 3)
                .frame(width: knob, height: knob)
                .padding(3)
        }
        .frame(width: width, height: height)
        .opacity(isEnabled ? 1 : 0.45)
        .contentShape(Capsule())
        .onTapGesture {
            guard isEnabled else { return }
            withAnimation(.spring(duration: 0.35, bounce: 0.25)) { onChange(!isOn) }
        }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isOn ? "включено" : "выключено")
    }
}

/// A soft segmented control: a sunken track; the chosen segment is raised.
public struct SoftSegmented<Value: Hashable>: View {
    let options: [Value]
    let selected: Value
    let label: (Value) -> String
    let onSelect: (Value) -> Void

    @Environment(\.colorScheme) private var scheme

    public init(options: [Value], selected: Value, label: @escaping (Value) -> String, onSelect: @escaping (Value) -> Void) {
        self.options = options
        self.selected = selected
        self.label = label
        self.onSelect = onSelect
    }

    public var body: some View {
        let palette = SoftPalette(scheme)
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selected
                Text(label(option))
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? palette.text : palette.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .background(SoftSurface(Capsule(), depth: isSelected ? 1 : 0, elevation: 3))
                    .contentShape(Capsule())
                    .onTapGesture {
                        guard !isSelected else { return }
                        withAnimation(.spring(duration: 0.4, bounce: 0.2)) { onSelect(option) }
                    }
                    .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : [.isButton])
            }
        }
        .padding(4)
        .softSurface(Capsule(), depth: -1, elevation: 4)
    }
}
