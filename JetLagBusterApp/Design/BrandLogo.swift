import SwiftUI

/// Cute circular logo — sun-moon hybrid symbolizing the circadian shift.
struct BrandLogo: View {
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            // Gradient disc — dawn-to-dusk
            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            Color(red: 0.98, green: 0.70, blue: 0.35),    // orange sunrise
                            Color(red: 0.88, green: 0.55, blue: 0.30),
                            Color(red: 0.30, green: 0.25, blue: 0.55),    // deep evening
                            Color(red: 0.11, green: 0.15, blue: 0.32),    // night navy
                            Color(red: 0.98, green: 0.70, blue: 0.35),    // wrap back
                        ],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    )
                )
                .frame(width: size, height: size)

            // Inner crescent moon — creates the "bitten" sun effect
            Circle()
                .fill(Tokens.bgBase)
                .frame(width: size * 0.7, height: size * 0.7)
                .offset(x: size * 0.18, y: -size * 0.08)

            // Small star / sparkle
            Circle()
                .fill(.white)
                .frame(width: size * 0.08, height: size * 0.08)
                .offset(x: -size * 0.22, y: size * 0.02)
        }
        .frame(width: size, height: size)
    }
}

/// Small horizontal wordmark for settings, etc.
struct BrandWordmark: View {
    var body: some View {
        HStack(spacing: 6) {
            BrandLogo(size: 22)
            Text("jetlag")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Tokens.textPrimary)
            + Text("buster")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Tokens.accent)
        }
    }
}
