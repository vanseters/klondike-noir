import SwiftUI

/// How big the status bar's buttons are. Chosen under View ▸ Button Size.
enum ButtonSize: Int, CaseIterable, Identifiable {
    case standard, large, extraLarge

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .standard: return "Standard"
        case .large: return "Large"
        case .extraLarge: return "Extra Large"
        }
    }

    var height: CGFloat {
        switch self {
        case .standard: return 22
        case .large: return 32
        case .extraLarge: return 40
        }
    }

    var fontSize: CGFloat {
        switch self {
        case .standard: return 13
        case .large: return 15
        case .extraLarge: return 18
        }
    }

    var padding: CGFloat { (height * 0.4).rounded() }
    var cornerRadius: CGFloat { (height * 0.24).rounded() }
    var spacing: CGFloat { self == .standard ? 14 : 12 }
    /// Space above and below the buttons.
    var barPadding: CGFloat { 10 }
    var barHeight: CGFloat { height + 2 * barPadding }
}

/// The face of a status bar button. Drawn by the app, because the system's own buttons come in few sizes and
/// those differ between macOS versions.
private struct BarFace: ViewModifier {
    let size: ButtonSize
    var isOn = false
    var isPressed = false
    var isEnabled = true
    var rounded = true

    func body(content: Content) -> some View {
        content
            .font(.system(size: size.fontSize))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, size.padding)
            .frame(height: size.height)
            .foregroundStyle(isOn ? Palette.ink : Palette.paper)
            .background(isOn ? Palette.gold : Color.white.opacity(isPressed ? 0.28 : 0.15))
            .clipShape(RoundedRectangle(cornerRadius: rounded ? size.cornerRadius : 0, style: .continuous))
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.4)
    }
}

struct BarButtonStyle: ButtonStyle {
    let size: ButtonSize
    var isEnabled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(BarFace(size: size, isPressed: configuration.isPressed, isEnabled: isEnabled))
    }
}

/// A row of joined buttons, one of which is on.
struct BarSegments: View {
    let size: ButtonSize
    let options: [(title: String, value: Int)]
    let selection: Int
    let select: (Int) -> Void

    var body: some View {
        HStack(spacing: 1) {
            ForEach(options, id: \.value) { option in
                let isOn = option.value == selection
                Button { if !isOn { select(option.value) } } label: {
                    Text(option.title)
                }
                .buttonStyle(SegmentStyle(size: size, isOn: isOn))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous))
    }

    private struct SegmentStyle: ButtonStyle {
        let size: ButtonSize
        let isOn: Bool

        func makeBody(configuration: Configuration) -> some View {
            configuration.label.modifier(BarFace(size: size, isOn: isOn, isPressed: configuration.isPressed,
                                                 rounded: false))
        }
    }
}

/// A button that opens a menu, labelled with the current choice.
struct BarMenu<Items: View>: View {
    let size: ButtonSize
    let title: String
    @ViewBuilder let items: () -> Items

    var body: some View {
        Menu(content: items) {
            HStack(spacing: size.padding * 0.7) {
                Text(title)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: size.fontSize * 0.72, weight: .semibold))
                    .foregroundStyle(Palette.gold)
            }
            .modifier(BarFace(size: size))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}
