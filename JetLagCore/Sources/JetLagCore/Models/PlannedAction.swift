import Foundation

public struct PlannedAction: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let kind: ActionKind
    public let startsAt: Date
    public let endsAt: Date
    public let rationale: String

    public init(
        id: UUID = UUID(),
        kind: ActionKind,
        startsAt: Date,
        endsAt: Date,
        rationale: String
    ) {
        self.id = id
        self.kind = kind
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.rationale = rationale
    }

    public var duration: TimeInterval { endsAt.timeIntervalSince(startsAt) }

    public var isPointEvent: Bool { duration < 60 }
}

public struct ProfileInput: Codable, Hashable, Sendable {
    public var habitualBedtimeMinutes: Int
    public var habitualWaketimeMinutes: Int
    public var chronotype: Chronotype
    public var age: Int
    public var sex: BiologicalSex
    public var useCaffeine: Bool
    public var useMelatonin: Bool

    public init(
        habitualBedtimeMinutes: Int,
        habitualWaketimeMinutes: Int,
        chronotype: Chronotype = .neutral,
        age: Int = 30,
        sex: BiologicalSex = .unspecified,
        useCaffeine: Bool = true,
        useMelatonin: Bool = true
    ) {
        self.habitualBedtimeMinutes = habitualBedtimeMinutes
        self.habitualWaketimeMinutes = habitualWaketimeMinutes
        self.chronotype = chronotype
        self.age = age
        self.sex = sex
        self.useCaffeine = useCaffeine
        self.useMelatonin = useMelatonin
    }
}

public struct TripInput: Codable, Hashable, Sendable {
    public var originTZ: String
    public var destinationTZ: String
    public var departureDate: Date
    public var arrivalDate: Date

    public init(originTZ: String, destinationTZ: String, departureDate: Date, arrivalDate: Date) {
        self.originTZ = originTZ
        self.destinationTZ = destinationTZ
        self.departureDate = departureDate
        self.arrivalDate = arrivalDate
    }
}

public struct GeneratedPlan: Codable, Hashable, Sendable {
    public let signedDeltaHours: Double
    public let direction: Direction
    public let noAdaptReason: String?
    public let actions: [PlannedAction]

    public enum Direction: String, Codable, Sendable {
        case east       // phase advance
        case west       // phase delay
        case none
    }

    public init(signedDeltaHours: Double, direction: Direction, noAdaptReason: String?, actions: [PlannedAction]) {
        self.signedDeltaHours = signedDeltaHours
        self.direction = direction
        self.noAdaptReason = noAdaptReason
        self.actions = actions
    }

    public var isNoAdapt: Bool { noAdaptReason != nil }
}
