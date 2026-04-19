import Foundation

// Calls the same `lookup-flight` Supabase Edge Function used by the nomadpoint iOS app.
// Endpoint: https://gxhdcvoveufbkthhendf.supabase.co/functions/v1/lookup-flight
// The function requires dep_iata + arr_iata in addition to flight_date; flight_iata refines the match.

public struct FlightLookupConfig: Sendable {
    public let functionURL: URL
    public let anonKey: String

    public static let `default` = FlightLookupConfig(
        functionURL: URL(string: "https://gxhdcvoveufbkthhendf.supabase.co/functions/v1/lookup-flight")!,
        anonKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imd4aGRjdm92ZXVmYmt0aGhlbmRmIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjQ1OTY1NjMsImV4cCI6MjA4MDE3MjU2M30.cuTCon2jjq8VcQ_SKA-JEu1aIA467MC_3vBQFA8Sduo"
    )

    public init(functionURL: URL, anonKey: String) {
        self.functionURL = functionURL
        self.anonKey = anonKey
    }
}

public struct FlightEndpoint: Codable, Hashable, Sendable {
    public let iata: String
    public let name: String
    public let scheduled: Date
    public let terminal: String?
}

public struct FlightAirline: Codable, Hashable, Sendable {
    public let iata: String
    public let name: String
}

public struct FlightAircraft: Codable, Hashable, Sendable {
    public let iata: String?
}

public struct FlightSegment: Codable, Hashable, Sendable {
    public let flightIata: String
    public let airline: FlightAirline
    public let departure: FlightEndpoint
    public let arrival: FlightEndpoint
}

public struct FlightResult: Codable, Hashable, Sendable, Identifiable {
    public let flightIata: String
    public let flightNumber: String
    public let airline: FlightAirline
    public let departure: FlightEndpoint
    public let arrival: FlightEndpoint
    public let aircraft: FlightAircraft?
    public let stops: Int?
    public let segments: [FlightSegment]?

    public var id: String { "\(flightIata)_\(Int(departure.scheduled.timeIntervalSince1970))" }

    public var isDirect: Bool { (stops ?? 0) == 0 && (segments?.count ?? 1) <= 1 }

    public var durationMinutes: Int {
        Int(arrival.scheduled.timeIntervalSince(departure.scheduled) / 60)
    }

    public var durationFormatted: String {
        let h = durationMinutes / 60
        let m = durationMinutes % 60
        if h == 0 { return "\(m)m" }
        if m == 0 { return "\(h)h" }
        return "\(h)h \(m)m"
    }
}

private struct FlightSearchResponse: Codable {
    let data: [FlightResult]?
    let error: String?
    let cached: Bool?
    let availableDates: [String]?
}

public enum FlightLookupError: LocalizedError {
    case insufficientParameters
    case serverError(String)
    case httpError(status: Int)
    case emptyResult

    public var errorDescription: String? {
        switch self {
        case .insufficientParameters: return "Enter origin airport, destination airport, and flight date."
        case .serverError(let msg): return msg
        case .httpError(let status): return "Flight lookup failed (HTTP \(status))."
        case .emptyResult: return "No flights found for this route and date."
        }
    }
}

public final class FlightLookupService: @unchecked Sendable {

    private let config: FlightLookupConfig
    private let session: URLSession

    public init(config: FlightLookupConfig = .default, session: URLSession = .shared) {
        self.config = config
        self.session = session
    }

    /// Looks up flights on a given route + date, optionally filtered by flight number and airline.
    /// Returns all matching flights so the caller can show a picker.
    public func lookup(
        flightNumber: String? = nil,
        airlineCode: String? = nil,
        departureIATA: String,
        arrivalIATA: String,
        date: Date
    ) async throws -> [FlightResult] {
        guard !departureIATA.isEmpty, !arrivalIATA.isEmpty else {
            throw FlightLookupError.insufficientParameters
        }

        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        dateFormatter.timeZone = TimeZone(identifier: "UTC")

        var body: [String: String] = [
            "flight_date": dateFormatter.string(from: date),
            "dep_iata": departureIATA.uppercased(),
            "arr_iata": arrivalIATA.uppercased()
        ]
        if let n = flightNumber, !n.isEmpty {
            body["flight_iata"] = n.uppercased().replacingOccurrences(of: " ", with: "")
        }
        if let a = airlineCode, !a.isEmpty {
            body["airline_iata"] = a.uppercased()
        }

        var request = URLRequest(url: config.functionURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(config.anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw FlightLookupError.httpError(status: 0)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw FlightLookupError.httpError(status: http.statusCode)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { dec in
            let container = try dec.singleValueContainer()
            let str = try container.decode(String.self)
            let withFractional = ISO8601DateFormatter()
            withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = withFractional.date(from: str) { return d }
            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            if let d = plain.date(from: str) { return d }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "Invalid date \(str)"))
        }

        let parsed = try decoder.decode(FlightSearchResponse.self, from: data)
        if let err = parsed.error { throw FlightLookupError.serverError(err) }
        let raw = parsed.data ?? []

        // "Reasonable" filters: drop itineraries longer than 24h total (usually 20h+ layovers)
        // and drop anything with more than 2 stops.
        let reasonable = raw.filter { f in
            (f.stops ?? 0) <= 2 && f.durationMinutes <= 24 * 60
        }

        // De-duplicate codeshares: same origin + destination + departure time + arrival time =
        // same physical flight listed under multiple marketing airlines. Keep one per group,
        // preferring the result whose marketing airline matches the IATA prefix of its flight code.
        var buckets: [String: FlightResult] = [:]
        for f in reasonable {
            let key = "\(f.departure.iata)|\(f.arrival.iata)|\(Int(f.departure.scheduled.timeIntervalSince1970))|\(Int(f.arrival.scheduled.timeIntervalSince1970))"
            if let existing = buckets[key] {
                let existingMatches = existing.flightIata.hasPrefix(existing.airline.iata)
                let newMatches = f.flightIata.hasPrefix(f.airline.iata)
                if newMatches && !existingMatches {
                    buckets[key] = f
                }
            } else {
                buckets[key] = f
            }
        }

        // Sort: direct first, then by departure time.
        return buckets.values.sorted { a, b in
            if a.isDirect != b.isDirect { return a.isDirect }
            return a.departure.scheduled < b.departure.scheduled
        }
    }
}

// Best-effort mapping from IATA airport code to IANA time zone identifier.
// Covers the top ~60 international airports. For anything not in this table the caller
// falls back to asking the user to pick a time zone manually.
public enum AirportTZ {
    public static func timeZone(forIATA code: String) -> String? {
        table[code.uppercased()]
    }

    public static let table: [String: String] = [
        "JFK": "America/New_York", "LGA": "America/New_York", "EWR": "America/New_York",
        "LAX": "America/Los_Angeles", "SFO": "America/Los_Angeles", "SAN": "America/Los_Angeles",
        "ORD": "America/Chicago", "MDW": "America/Chicago", "DFW": "America/Chicago", "IAH": "America/Chicago",
        "ATL": "America/New_York", "BOS": "America/New_York", "MIA": "America/New_York", "PHL": "America/New_York",
        "SEA": "America/Los_Angeles", "PDX": "America/Los_Angeles",
        "DEN": "America/Denver", "SLC": "America/Denver", "PHX": "America/Phoenix",
        "LAS": "America/Los_Angeles",
        "YYZ": "America/Toronto", "YVR": "America/Vancouver", "YUL": "America/Toronto",
        "MEX": "America/Mexico_City", "CUN": "America/Cancun",
        "GRU": "America/Sao_Paulo", "GIG": "America/Sao_Paulo", "EZE": "America/Argentina/Buenos_Aires",
        "LHR": "Europe/London", "LGW": "Europe/London", "STN": "Europe/London", "MAN": "Europe/London",
        "CDG": "Europe/Paris", "ORY": "Europe/Paris",
        "FRA": "Europe/Berlin", "MUC": "Europe/Berlin", "BER": "Europe/Berlin",
        "AMS": "Europe/Amsterdam",
        "MAD": "Europe/Madrid", "BCN": "Europe/Madrid",
        "FCO": "Europe/Rome", "MXP": "Europe/Rome",
        "ZRH": "Europe/Zurich", "VIE": "Europe/Vienna",
        "CPH": "Europe/Copenhagen", "OSL": "Europe/Oslo", "ARN": "Europe/Stockholm",
        "HEL": "Europe/Helsinki", "DUB": "Europe/Dublin",
        "IST": "Europe/Istanbul", "ATH": "Europe/Athens",
        "SVO": "Europe/Moscow", "DME": "Europe/Moscow",
        "DXB": "Asia/Dubai", "AUH": "Asia/Dubai", "DOH": "Asia/Qatar",
        "TLV": "Asia/Jerusalem",
        "BKK": "Asia/Bangkok", "SIN": "Asia/Singapore", "KUL": "Asia/Kuala_Lumpur",
        "HKG": "Asia/Hong_Kong", "TPE": "Asia/Taipei",
        "NRT": "Asia/Tokyo", "HND": "Asia/Tokyo", "KIX": "Asia/Tokyo",
        "ICN": "Asia/Seoul", "PEK": "Asia/Shanghai", "PVG": "Asia/Shanghai", "CAN": "Asia/Shanghai",
        "DEL": "Asia/Kolkata", "BOM": "Asia/Kolkata", "BLR": "Asia/Kolkata",
        "SYD": "Australia/Sydney", "MEL": "Australia/Melbourne", "BNE": "Australia/Brisbane",
        "AKL": "Pacific/Auckland",
        "JNB": "Africa/Johannesburg", "CPT": "Africa/Johannesburg",
        "CAI": "Africa/Cairo", "NBO": "Africa/Nairobi",
        "HNL": "Pacific/Honolulu"
    ]
}
