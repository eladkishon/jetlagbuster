import Foundation

public enum ActionKind: String, Codable, CaseIterable, Sendable {
    case sleep
    case seekLight
    case avoidLight
    case caffeineOK
    case caffeineAvoid
    case melatonin

    public var displayName: String {
        switch self {
        case .sleep: return "Sleep"
        case .seekLight: return "Seek bright light"
        case .avoidLight: return "Avoid light"
        case .caffeineOK: return "Caffeine OK"
        case .caffeineAvoid: return "Avoid caffeine"
        case .melatonin: return "Melatonin"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .sleep: return "moon.stars.fill"
        case .seekLight: return "sun.max.fill"
        case .avoidLight: return "sun.max.trianglebadge.exclamationmark.fill"
        case .caffeineOK: return "cup.and.saucer.fill"
        case .caffeineAvoid: return "nosign"
        case .melatonin: return "pill.fill"
        }
    }
}

public enum BiologicalSex: String, Codable, CaseIterable, Sendable {
    case male
    case female
    case unspecified

    public var displayName: String {
        switch self {
        case .male: return "Male"
        case .female: return "Female"
        case .unspecified: return "Prefer not to say"
        }
    }
}
