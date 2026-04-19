import Foundation

public enum ActionKind: String, Codable, CaseIterable, Sendable {
    case sleep              // full target nighttime sleep window
    case nap                // short intentional nap (1–3h)
    case sleepIfPossible    // flexible "rest if you can" window — typically in-flight
    case seekLight
    case avoidLight
    case caffeineOK
    case caffeineAvoid
    case melatonin
    case meal               // anchor meal time at destination (entrains peripheral clocks)
    case exercise           // morning aerobic exercise advances; afternoon/evening delays

    public var displayName: String {
        switch self {
        case .sleep: return "Sleep"
        case .nap: return "Nap"
        case .sleepIfPossible: return "Sleep if possible"
        case .seekLight: return "Seek bright light"
        case .avoidLight: return "Avoid light"
        case .caffeineOK: return "Caffeine OK"
        case .caffeineAvoid: return "Avoid caffeine"
        case .melatonin: return "Melatonin"
        case .meal: return "Anchor meal"
        case .exercise: return "Exercise"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .sleep: return "moon.stars.fill"
        case .nap: return "moon.zzz.fill"
        case .sleepIfPossible: return "bed.double.fill"
        case .seekLight: return "sun.max.fill"
        case .avoidLight: return "sun.max.trianglebadge.exclamationmark.fill"
        case .caffeineOK: return "cup.and.saucer.fill"
        case .caffeineAvoid: return "nosign"
        case .melatonin: return "pill.fill"
        case .meal: return "fork.knife"
        case .exercise: return "figure.run"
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

/// Simplified chronotype — affects how the clock shifts (larks advance faster east;
/// owls delay faster west). We map to a bias in shiftPerDay and CBTmin estimate.
public enum Chronotype: String, Codable, CaseIterable, Sendable {
    case earlyBird      // lark — prefers earlier bedtime/wake
    case neutral
    case nightOwl       // owl — prefers later bedtime/wake

    public var displayName: String {
        switch self {
        case .earlyBird: return "Early bird"
        case .neutral: return "Neutral"
        case .nightOwl: return "Night owl"
        }
    }

    public var subtitle: String {
        switch self {
        case .earlyBird: return "I'm up with the sun"
        case .neutral: return "Average schedule"
        case .nightOwl: return "I come alive at night"
        }
    }

    /// Bias applied to CBTmin offset from wake.
    /// Burgess (2011): "CBTmin occurs 3 hours before your habitual wake-up time" (Carrier 1999).
    /// Larks shift earlier (~3.5h), owls shift later (~2.5h).
    public var cbtMinHoursBeforeWake: Double {
        switch self {
        case .earlyBird: return 3.5
        case .neutral: return 3.0
        case .nightOwl: return 2.5
        }
    }

    /// Shift per day bias. Larks advance (east) more easily; owls delay (west) more easily.
    /// Returns a multiplier ∈ [0.8, 1.2] applied to base 1.5h/day.
    public func shiftMultiplier(eastward: Bool) -> Double {
        switch (self, eastward) {
        case (.earlyBird, true): return 1.15   // larks good at advancing
        case (.earlyBird, false): return 0.85
        case (.nightOwl, true): return 0.85    // owls struggle to advance
        case (.nightOwl, false): return 1.15
        case (.neutral, _): return 1.0
        }
    }
}
