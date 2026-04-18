import SwiftUI
import PhosphorSwift

/// Full-screen overlay shown while a plan is being generated.
/// Orbiting sun+moon visualization — cute and suggestive of the circadian shift.
struct GeneratingOverlay: View {
    @State private var angle: Double = 0
    @State private var step: Int = 0

    private let steps = [
        "Mapping your circadian rhythm…",
        "Calculating light windows…",
        "Timing melatonin and caffeine…",
        "Stitching it together…"
    ]

    var body: some View {
        ZStack {
            Tokens.bgBase.opacity(0.98).ignoresSafeArea()

            VStack(spacing: Tokens.s6) {
                ZStack {
                    // Orbital dashed ring
                    Circle()
                        .stroke(
                            Tokens.accent.opacity(0.25),
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 6])
                        )
                        .frame(width: 180, height: 180)
                        .rotationEffect(.degrees(angle))

                    // Sun orbiting
                    Ph.sun.fill.resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 30, height: 30)
                        .foregroundStyle(Tokens.accent)
                        .offset(x: 90, y: 0)
                        .rotationEffect(.degrees(angle))

                    // Moon orbiting (opposite)
                    Ph.moonStars.fill.resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 26, height: 26)
                        .foregroundStyle(Color(red: 0.11, green: 0.15, blue: 0.32))
                        .offset(x: -90, y: 0)
                        .rotationEffect(.degrees(angle))

                    // Pulsing center — the user's clock
                    Circle()
                        .fill(Tokens.accent.opacity(0.15))
                        .frame(width: 60, height: 60)
                        .scaleEffect(1.0 + 0.08 * sin(angle * .pi / 180))
                    Ph.heartbeat.bold.resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 28, height: 28)
                        .foregroundStyle(Tokens.accent)
                }
                .frame(width: 200, height: 200)

                VStack(spacing: Tokens.s2) {
                    Text("Building your plan")
                        .font(Tokens.title)
                        .foregroundStyle(Tokens.textPrimary)
                    Text(steps[step % steps.count])
                        .font(Tokens.body)
                        .foregroundStyle(Tokens.textSecondary)
                        .id(step)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
        }
        .onAppear {
            withAnimation(.linear(duration: 4).repeatForever(autoreverses: false)) {
                angle = 360
            }
            Task {
                for i in 0..<steps.count {
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    withAnimation(.easeInOut(duration: 0.35)) { step = i }
                }
            }
        }
    }
}
