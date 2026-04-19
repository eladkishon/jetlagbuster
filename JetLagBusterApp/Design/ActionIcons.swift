import SwiftUI
import PhosphorSwift
import JetLagCore

/// Consistent iconography across the app using Phosphor icons.
/// Replaces SF Symbols entirely for a unique, cohesive visual language.

struct ActionIcon: View {
    let kind: ActionKind
    var size: CGFloat = 24
    var strokeColor: Color
    var fillColor: Color = .clear  // retained for API compatibility

    var body: some View {
        baseIcon
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .foregroundStyle(strokeColor)
            .overlay {
                if needsSlash {
                    DiagonalSlash()
                        .stroke(
                            strokeColor,
                            style: StrokeStyle(lineWidth: max(1.8, size * 0.11), lineCap: .round)
                        )
                        .padding(size * 0.08)
                }
            }
    }

    private var baseIcon: Image {
        switch kind {
        case .seekLight, .avoidLight: return Ph.sun.bold
        case .sleep: return Ph.moonStars.bold
        case .nap: return Ph.bed.bold
        case .sleepIfPossible: return Ph.moon.bold
        case .caffeineOK, .caffeineAvoid: return Ph.coffee.bold
        case .melatonin: return Ph.pill.bold
        case .meal: return Ph.forkKnife.bold
        case .exercise: return Ph.personSimpleRun.bold
        }
    }

    private var needsSlash: Bool {
        kind == .avoidLight || kind == .caffeineAvoid
    }
}

struct DiagonalSlash: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let inset = rect.width * 0.08
        p.move(to: CGPoint(x: rect.minX + inset, y: rect.maxY - inset))
        p.addLine(to: CGPoint(x: rect.maxX - inset, y: rect.minY + inset))
        return p
    }
}

// MARK: - Decorative shapes (header art)

struct AirplaneIllustration: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let s = min(rect.width, rect.height)
        let cx = rect.midX
        let cy = rect.midY

        p.move(to: CGPoint(x: cx - s * 0.42, y: cy))
        p.addLine(to: CGPoint(x: cx + s * 0.35, y: cy - s * 0.08))
        p.addLine(to: CGPoint(x: cx + s * 0.42, y: cy))
        p.addLine(to: CGPoint(x: cx + s * 0.35, y: cy + s * 0.08))
        p.closeSubpath()

        p.move(to: CGPoint(x: cx - s * 0.1, y: cy - s * 0.04))
        p.addLine(to: CGPoint(x: cx - s * 0.2, y: cy - s * 0.28))
        p.addLine(to: CGPoint(x: cx + s * 0.05, y: cy - s * 0.08))

        p.move(to: CGPoint(x: cx - s * 0.1, y: cy + s * 0.04))
        p.addLine(to: CGPoint(x: cx - s * 0.2, y: cy + s * 0.28))
        p.addLine(to: CGPoint(x: cx + s * 0.05, y: cy + s * 0.08))

        return p
    }
}

struct CloudShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let h = rect.height
        let w = rect.width
        p.move(to: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: 0, y: h * 0.7))
        p.addArc(
            center: CGPoint(x: w * 0.22, y: h * 0.5),
            radius: h * 0.4,
            startAngle: .degrees(180),
            endAngle: .degrees(-30),
            clockwise: false
        )
        p.addArc(
            center: CGPoint(x: w * 0.6, y: h * 0.38),
            radius: h * 0.5,
            startAngle: .degrees(-150),
            endAngle: .degrees(0),
            clockwise: false
        )
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        return p
    }
}

// MARK: - Phosphor helpers for utility icons (consistent across the app)

enum AppIcon {
    static func user(size: CGFloat = 22) -> some View {
        Ph.userCircle.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func menu(size: CGFloat = 22) -> some View {
        Ph.dotsThreeCircle.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func search(size: CGFloat = 18) -> some View {
        Ph.magnifyingGlass.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func chevronRight(size: CGFloat = 14) -> some View {
        Ph.caretRight.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func bell(size: CGFloat = 20) -> some View {
        Ph.bell.fill.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func xMark(size: CGFloat = 14) -> some View {
        Ph.xCircle.fill.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func back(size: CGFloat = 18) -> some View {
        Ph.arrowLeft.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func sparkle(size: CGFloat = 18) -> some View {
        Ph.sparkle.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func calendar(size: CGFloat = 20) -> some View {
        Ph.calendarBlank.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func trash(size: CGFloat = 20) -> some View {
        Ph.trash.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func regenerate(size: CGFloat = 20) -> some View {
        Ph.arrowsClockwise.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func paperPlane(size: CGFloat = 18) -> some View {
        Ph.paperPlaneTilt.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func checklist(size: CGFloat = 18) -> some View {
        Ph.clipboardText.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func airplaneTakeoff(size: CGFloat = 14) -> some View {
        Ph.airplaneTakeoff.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func airplaneLanding(size: CGFloat = 14) -> some View {
        Ph.airplaneLanding.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func ticket(size: CGFloat = 14) -> some View {
        Ph.ticket.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func warning(size: CGFloat = 16) -> some View {
        Ph.warning.fill.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func info(size: CGFloat = 16) -> some View {
        Ph.info.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func chatBubble(size: CGFloat = 20) -> some View {
        Ph.chatCircle.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
    static func plus(size: CGFloat = 18) -> some View {
        Ph.plus.bold.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
    }
}
