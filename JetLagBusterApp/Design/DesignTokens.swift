import SwiftUI
import JetLagCore

enum Tokens {

    // MARK: - Warm, light, circadian palette (inspired by Timeshifter)

    static let bgBase = Color(red: 0.956, green: 0.933, blue: 0.886)       // #F4EEE2 warm cream
    static let bgElev1 = Color(red: 0.976, green: 0.957, blue: 0.914)      // slightly brighter cream
    static let bgBand = Color(red: 0.914, green: 0.886, blue: 0.835)       // tan band separator
    static let bgHatch = Color(red: 0.86, green: 0.83, blue: 0.78)         // diagonal hatching

    static let textPrimary = Color(red: 0.16, green: 0.13, blue: 0.09)     // deep warm black
    static let textSecondary = Color(red: 0.35, green: 0.31, blue: 0.26)
    static let textTertiary = Color(red: 0.55, green: 0.50, blue: 0.44)
    static let textQuaternary = Color(red: 0.70, green: 0.66, blue: 0.60)

    static let border = Color.black.opacity(0.08)
    static let borderStrong = Color.black.opacity(0.16)

    // Accent — warm orange (sunrise)
    static let accent = Color(red: 0.85, green: 0.44, blue: 0.16)          // #D97029
    static let accentSoft = Color(red: 0.85, green: 0.44, blue: 0.16).opacity(0.12)

    static let danger = Color(red: 0.79, green: 0.26, blue: 0.22)
    static let success = Color(red: 0.27, green: 0.55, blue: 0.38)

    // MARK: - Action kind colors (match Timeshifter visual grammar)

    /// Returns (fill, stroke). For "filled" kinds, fill is the body color and stroke matches.
    /// For "outlined" kinds, fill is bgElev1 (the card bg) and stroke is the color.
    static func styling(for kind: ActionKind) -> (fill: Color, stroke: Color, icon: Color) {
        switch kind {
        case .sleep:
            let c = Color(red: 0.11, green: 0.15, blue: 0.32)              // deep navy
            return (c, c, .white)
        case .nap:
            let c = Color(red: 0.33, green: 0.38, blue: 0.55)              // softer slate-blue
            return (c, c, .white)
        case .sleepIfPossible:
            let c = Color(red: 0.11, green: 0.15, blue: 0.32)              // deep navy (outline)
            return (bgElev1, c, c)
        case .seekLight:
            let c = Color(red: 0.87, green: 0.45, blue: 0.13)              // orange solid
            return (c, c, .white)
        case .avoidLight:
            let c = Color(red: 0.87, green: 0.45, blue: 0.13)              // orange outlined
            return (bgElev1, c, c)
        case .caffeineOK:
            let c = Color(red: 0.36, green: 0.24, blue: 0.12)              // coffee brown solid
            return (c, c, Color(red: 0.94, green: 0.78, blue: 0.25))
        case .caffeineAvoid:
            let c = Color(red: 0.45, green: 0.32, blue: 0.17)              // brown outlined
            return (bgElev1, c, c)
        case .melatonin:
            let c = Color(red: 0.47, green: 0.29, blue: 0.64)              // violet
            return (c, c, .white)
        case .meal:
            let c = Color(red: 0.78, green: 0.42, blue: 0.30)              // terracotta
            return (c, c, .white)
        case .exercise:
            let c = Color(red: 0.20, green: 0.56, blue: 0.45)              // teal/jade
            return (c, c, .white)
        }
    }

    static func color(for kind: ActionKind) -> Color {
        styling(for: kind).stroke
    }

    static func tint(for kind: ActionKind) -> Color {
        styling(for: kind).stroke.opacity(0.14)
    }

    // MARK: - Shape

    static let radiusPill: CGFloat = 22
    static let radiusSmall: CGFloat = 10
    static let radiusMedium: CGFloat = 16
    static let radiusLarge: CGFloat = 24
    static let radiusHero: CGFloat = 28

    // MARK: - Spacing (4pt grid)

    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 20
    static let s6: CGFloat = 24
    static let s8: CGFloat = 32
    static let s10: CGFloat = 40
    static let s12: CGFloat = 48

    // MARK: - Typography
    // Rounded design everywhere for a soft, friendly, cute feel.
    // Display serif is used only for the IATA codes in the hero for a touch of elegance.

    static let displayLarge = Font.system(size: 44, weight: .bold, design: .rounded).monospacedDigit()
    static let displaySerif = Font.system(size: 30, weight: .semibold, design: .serif).monospacedDigit()
    static let title = Font.system(size: 28, weight: .bold, design: .rounded)
    static let titleMedium = Font.system(size: 22, weight: .bold, design: .rounded)
    static let headline = Font.system(size: 17, weight: .semibold, design: .rounded)
    static let subhead = Font.system(size: 15, weight: .semibold, design: .rounded)
    static let body = Font.system(size: 15, weight: .regular, design: .rounded)
    static let bodyMedium = Font.system(size: 15, weight: .medium, design: .rounded)
    static let label = Font.system(size: 13, weight: .medium, design: .rounded)
    static let caption = Font.system(size: 12, weight: .regular, design: .rounded)
    static let captionStrong = Font.system(size: 12, weight: .bold, design: .rounded)
    static let mono = Font.system(size: 14, weight: .medium, design: .monospaced).monospacedDigit()
    static let monoLarge = Font.system(size: 34, weight: .semibold, design: .monospaced).monospacedDigit()
    static let hourLabel = Font.system(size: 14, weight: .medium, design: .rounded).monospacedDigit()

    // MARK: - Timeline metrics

    static let hourHeight: CGFloat = 56
    static let pillLaneWidth: CGFloat = 44
}

// MARK: - Glass modifiers (iOS 26 Liquid Glass)

struct CardBackground: ViewModifier {
    var corner: CGFloat = Tokens.radiusLarge
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Tokens.bgElev1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .stroke(Tokens.border, lineWidth: 1)
            )
    }
}

struct HeroBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: Tokens.radiusHero, style: .continuous)
                    .fill(Tokens.bgElev1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.radiusHero, style: .continuous)
                    .stroke(Tokens.border, lineWidth: 1)
            )
    }
}

extension View {
    func cardBackground(corner: CGFloat = Tokens.radiusLarge) -> some View {
        modifier(CardBackground(corner: corner))
    }

    func heroBackground() -> some View {
        modifier(HeroBackground())
    }

    /// Soft floating glass surface (for bottom bars / floating elements)
    @ViewBuilder
    func floatingGlass(corner: CGFloat = Tokens.radiusLarge) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: corner))
        } else {
            self.background(.regularMaterial, in: RoundedRectangle(cornerRadius: corner))
        }
    }

    @ViewBuilder
    func prominentGlass(corner: CGFloat = Tokens.radiusLarge) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.tint(Tokens.accent).interactive(), in: .rect(cornerRadius: corner))
        } else {
            self.background(Tokens.accent, in: RoundedRectangle(cornerRadius: corner))
        }
    }
}

// MARK: - Buttons (Liquid Glass)

struct GlassPrimaryButtonStyle: ButtonStyle {
    var disabled: Bool = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Tokens.headline)
            .foregroundStyle(disabled ? Tokens.textTertiary : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .prominentGlass(corner: Tokens.radiusMedium)
            .opacity(disabled ? 0.55 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

struct GlassSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Tokens.headline)
            .foregroundStyle(Tokens.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .floatingGlass(corner: Tokens.radiusMedium)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

// Keep old style names for compat with screens
typealias PrimaryButtonStyle = GlassPrimaryButtonStyle
typealias SecondaryButtonStyle = GlassSecondaryButtonStyle
