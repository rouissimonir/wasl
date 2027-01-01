import SwiftUI

extension Color {
    static let waslIvory = Color(red: 250 / 255, green: 248 / 255, blue: 242 / 255)
    static let waslInk = Color(red: 22 / 255, green: 47 / 255, blue: 43 / 255)
    static let waslTeal = Color(red: 16 / 255, green: 102 / 255, blue: 83 / 255)
    static let waslGold = Color(red: 170 / 255, green: 128 / 255, blue: 56 / 255)
    static let waslDark = Color(red: 16 / 255, green: 28 / 255, blue: 26 / 255)
    static let waslDarkText = Color(red: 242 / 255, green: 239 / 255, blue: 229 / 255)
    static let waslCover = Color(red: 22 / 255, green: 47 / 255, blue: 43 / 255).opacity(0.12)
    static let waslOnPrimary = Color(red: 250 / 255, green: 248 / 255, blue: 242 / 255)
    static let waslMuted = Color(red: 58 / 255, green: 82 / 255, blue: 76 / 255)
    static let waslDarkMuted = Color(red: 196 / 255, green: 206 / 255, blue: 198 / 255)
    static let waslCard = Color(red: 16 / 255, green: 102 / 255, blue: 83 / 255).opacity(0.08)
    static let waslDarkCard = Color.white.opacity(0.08)
}

struct WaslBackground: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background(scheme == .dark ? Color.waslDark : Color.waslIvory)
            .foregroundStyle(scheme == .dark ? Color.waslDarkText : Color.waslInk)
            .tint(.waslTeal)
    }
}

struct WaslCardBackground: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                scheme == .dark ? Color.waslDarkCard : Color.waslCard,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
    }
}

struct WaslPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(isEnabled ? Color.waslOnPrimary : (scheme == .dark ? Color.waslDarkMuted : Color.waslMuted))
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 16)
            .background(
                isEnabled
                    ? Color.waslTeal.opacity(configuration.isPressed ? 0.86 : 1)
                    : Color.waslTeal.opacity(scheme == .dark ? 0.28 : 0.16),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
    }
}

struct WaslSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(scheme == .dark ? Color.waslDarkText : Color.waslTeal)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 16)
            .background(
                (scheme == .dark ? Color.white.opacity(0.08) : Color.waslTeal.opacity(0.10))
                    .opacity(configuration.isPressed ? 0.7 : 1),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.waslTeal.opacity(isEnabled ? 0.35 : 0.16), lineWidth: 1)
            )
            .opacity(isEnabled ? 1 : 0.55)
    }
}

struct WaslUnavailableButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(scheme == .dark ? Color.waslDarkMuted : Color.waslMuted)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 16)
            .background(
                scheme == .dark ? Color.white.opacity(0.06) : Color.waslInk.opacity(0.06),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        (scheme == .dark ? Color.waslDarkMuted : Color.waslMuted).opacity(0.35),
                        style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                    )
            )
    }
}

struct WaslChipButtonStyle: ButtonStyle {
    var selected: Bool
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(selected ? Color.waslOnPrimary : (scheme == .dark ? Color.waslDarkText : Color.waslInk))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                selected
                    ? Color.waslTeal
                    : (scheme == .dark ? Color.white.opacity(0.10) : Color.waslInk.opacity(0.08)),
                in: Capsule()
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

extension View {
    func waslBackground() -> some View {
        modifier(WaslBackground())
    }

    func waslCard() -> some View {
        modifier(WaslCardBackground())
    }

    func waslMutedForeground() -> some View {
        modifier(WaslMutedForeground())
    }
}

private struct WaslMutedForeground: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.foregroundStyle(scheme == .dark ? Color.waslDarkMuted : Color.waslMuted)
    }
}
