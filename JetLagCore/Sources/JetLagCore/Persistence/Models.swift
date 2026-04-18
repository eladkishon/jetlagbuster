import Foundation
import SwiftData

// MARK: - UserProfileModel

@Model
public final class UserProfileModel {
    public var habitualBedtimeMinutes: Int
    public var habitualWaketimeMinutes: Int
    public var chronotypeRaw: String = Chronotype.neutral.rawValue
    public var age: Int
    public var sexRaw: String
    public var useCaffeine: Bool
    public var useMelatonin: Bool
    public var createdAt: Date

    public var sex: BiologicalSex {
        get { BiologicalSex(rawValue: sexRaw) ?? .unspecified }
        set { sexRaw = newValue.rawValue }
    }

    public var chronotype: Chronotype {
        get { Chronotype(rawValue: chronotypeRaw) ?? .neutral }
        set { chronotypeRaw = newValue.rawValue }
    }

    public init(
        habitualBedtimeMinutes: Int = 23 * 60,
        habitualWaketimeMinutes: Int = 7 * 60,
        chronotype: Chronotype = .neutral,
        age: Int = 30,
        sex: BiologicalSex = .unspecified,
        useCaffeine: Bool = true,
        useMelatonin: Bool = true,
        createdAt: Date = .now
    ) {
        self.habitualBedtimeMinutes = habitualBedtimeMinutes
        self.habitualWaketimeMinutes = habitualWaketimeMinutes
        self.chronotypeRaw = chronotype.rawValue
        self.age = age
        self.sexRaw = sex.rawValue
        self.useCaffeine = useCaffeine
        self.useMelatonin = useMelatonin
        self.createdAt = createdAt
    }

    public func toInput() -> ProfileInput {
        ProfileInput(
            habitualBedtimeMinutes: habitualBedtimeMinutes,
            habitualWaketimeMinutes: habitualWaketimeMinutes,
            chronotype: chronotype,
            age: age, sex: sex,
            useCaffeine: useCaffeine, useMelatonin: useMelatonin
        )
    }
}

// MARK: - TripModel

@Model
public final class TripModel: Identifiable {
    public var originIATA: String
    public var originCity: String
    public var originTZ: String
    public var destinationIATA: String
    public var destinationCity: String
    public var destinationTZ: String
    public var departureDate: Date
    public var arrivalDate: Date
    public var flightCode: String?
    public var airlineName: String?
    public var isActive: Bool
    public var createdAt: Date
    @Relationship(deleteRule: .cascade, inverse: \PlanActionModel.trip)
    public var actions: [PlanActionModel]

    public init(
        originIATA: String,
        originCity: String,
        originTZ: String,
        destinationIATA: String,
        destinationCity: String,
        destinationTZ: String,
        departureDate: Date,
        arrivalDate: Date,
        flightCode: String? = nil,
        airlineName: String? = nil,
        isActive: Bool = true,
        createdAt: Date = .now,
        actions: [PlanActionModel] = []
    ) {
        self.originIATA = originIATA
        self.originCity = originCity
        self.originTZ = originTZ
        self.destinationIATA = destinationIATA
        self.destinationCity = destinationCity
        self.destinationTZ = destinationTZ
        self.departureDate = departureDate
        self.arrivalDate = arrivalDate
        self.flightCode = flightCode
        self.airlineName = airlineName
        self.isActive = isActive
        self.createdAt = createdAt
        self.actions = actions
    }

    public func toInput() -> TripInput {
        TripInput(
            originTZ: originTZ,
            destinationTZ: destinationTZ,
            departureDate: departureDate,
            arrivalDate: arrivalDate
        )
    }
}

// MARK: - PlanActionModel

@Model
public final class PlanActionModel {
    public var kindRaw: String
    public var startsAt: Date
    public var endsAt: Date
    public var rationale: String
    public var notificationID: String?
    public var trip: TripModel?

    public var kind: ActionKind {
        get { ActionKind(rawValue: kindRaw) ?? .sleep }
        set { kindRaw = newValue.rawValue }
    }

    public init(
        kind: ActionKind,
        startsAt: Date,
        endsAt: Date,
        rationale: String,
        notificationID: String? = nil,
        trip: TripModel? = nil
    ) {
        self.kindRaw = kind.rawValue
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.rationale = rationale
        self.notificationID = notificationID
        self.trip = trip
    }

    public convenience init(from planned: PlannedAction) {
        self.init(
            kind: planned.kind,
            startsAt: planned.startsAt,
            endsAt: planned.endsAt,
            rationale: planned.rationale
        )
    }
}
