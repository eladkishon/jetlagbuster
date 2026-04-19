import SwiftUI
import SwiftData
import JetLagCore
import PhosphorSwift

@Observable
final class TripSetupState {
    var flightNumber: String?
    var originIATA: String?
    var destinationIATA: String?
    var date: Date?

    var rawInput: String = ""
    var mode: Mode = .search

    var isLoading: Bool = false
    var searchError: String?
    var results: [FlightResult] = []
    var selected: FlightResult?

    // Manual-entry fields
    var manualOrigin: String = ""
    var manualDestination: String = ""
    var manualDeparture: Date = Date().addingTimeInterval(3 * 86400)
    var manualArrival: Date = Date().addingTimeInterval(3 * 86400 + 8 * 3600)

    enum Mode { case search, manual }

    var canSearch: Bool {
        originIATA != nil && destinationIATA != nil && date != nil
    }

    var canSaveManual: Bool {
        manualOrigin.count == 3 && manualDestination.count == 3 && manualArrival > manualDeparture
    }

    var nextPrompt: String {
        if originIATA == nil { return "Airport, city, or flight number" }
        if destinationIATA == nil { return "To where?" }
        if date == nil { return "When?" }
        return "Ready to search"
    }
}

struct TripSetupWizard: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfileModel]
    @State private var state: TripSetupState
    @FocusState private var focusedField: Bool
    @State private var noAdaptWarning: String?
    @State private var isGenerating = false
    private let service = FlightLookupService()
    private let editingTrip: TripModel?

    init(editingTrip: TripModel? = nil) {
        self.editingTrip = editingTrip
        let s = TripSetupState()
        if let trip = editingTrip {
            s.mode = .manual
            s.manualOrigin = trip.originIATA
            s.manualDestination = trip.destinationIATA
            s.manualDeparture = trip.departureDate
            s.manualArrival = trip.arrivalDate
        }
        _state = State(initialValue: s)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Tokens.bgBase.ignoresSafeArea()
                if isGenerating {
                    GeneratingOverlay()
                        .transition(.opacity)
                        .zIndex(100)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.s4) {
                        switch state.mode {
                        case .search:
                            searchChips
                            searchField
                            dateRow
                            searchButton
                            resultsSection
                            manualEntryLink
                        case .manual:
                            manualForm
                        }
                    }
                    .padding(.horizontal, Tokens.s5)
                    .padding(.top, Tokens.s4)
                    .padding(.bottom, Tokens.s12)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Tokens.bgBase, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Tokens.textSecondary)
                }
                ToolbarItem(placement: .principal) {
                    Text(titleText)
                        .font(Tokens.headline)
                        .foregroundStyle(Tokens.textPrimary)
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomBar
            }
            .alert("No plan needed", isPresented: Binding(
                get: { noAdaptWarning != nil },
                set: { if !$0 { noAdaptWarning = nil } }
            )) {
                Button("OK", role: .cancel) { noAdaptWarning = nil }
            } message: {
                Text(noAdaptWarning ?? "")
            }
        }
        .onAppear { focusedField = true }
    }

    // MARK: - Search mode

    private var searchChips: some View {
        FlowLayout(spacing: Tokens.s2) {
            if let origin = state.originIATA {
                Chip(label: origin, icon: .departure) {
                    state.originIATA = nil
                    state.results = []
                }
            }
            if let dest = state.destinationIATA {
                Chip(label: dest, icon: .arrival) {
                    state.destinationIATA = nil
                    state.results = []
                }
            }
            if let flight = state.flightNumber {
                Chip(label: flight, icon: .ticket, tint: Tokens.accent) {
                    state.flightNumber = nil
                    state.results = []
                }
            }
        }
        .frame(minHeight: state.originIATA != nil || state.destinationIATA != nil || state.flightNumber != nil ? 40 : 0)
    }

    private var searchField: some View {
        VStack(alignment: .leading, spacing: Tokens.s2) {
            HStack(spacing: Tokens.s2) {
                AppIcon.search(size: 18)
                    .foregroundStyle(Tokens.textTertiary)
                TextField(state.nextPrompt, text: $state.rawInput)
                    .font(Tokens.bodyMedium)
                    .foregroundStyle(Tokens.textPrimary)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .focused($focusedField)
                    .onSubmit { commitInput() }
                    .onChange(of: state.rawInput) { _, _ in maybeAutoCommit() }
                if !state.rawInput.isEmpty {
                    Button { state.rawInput = "" } label: {
                        AppIcon.xMark(size: 18)
                            .foregroundStyle(Tokens.textTertiary)
                    }
                }
            }
            .padding(Tokens.s4)
            .cardBackground(corner: Tokens.radiusMedium)

            // Hint below input
            if let hint = detectedHint {
                Text(hint)
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.accent)
                    .padding(.leading, Tokens.s3)
            }
        }
    }

    @ViewBuilder
    private var dateRow: some View {
        if state.originIATA != nil && state.destinationIATA != nil {
            VStack(alignment: .leading, spacing: Tokens.s2) {
                Text("DATE")
                    .font(Tokens.captionStrong)
                    .foregroundStyle(Tokens.textTertiary)
                    .tracking(1.2)
                DatePicker(
                    "",
                    selection: Binding(
                        get: { state.date ?? Date().addingTimeInterval(86400 * 3) },
                        set: { state.date = $0 }
                    ),
                    in: Date()...,
                    displayedComponents: [.date]
                )
                .labelsHidden()
                .datePickerStyle(.graphical)
                .tint(Tokens.accent)
                .padding(Tokens.s3)
                .cardBackground()
            }
        }
    }

    @ViewBuilder
    private var searchButton: some View {
        if state.canSearch {
            Button { Task { await search() } } label: {
                if state.isLoading {
                    ProgressView().tint(.white)
                } else {
                    Label("Find my flight", systemImage: "sparkles")
                }
            }
            .buttonStyle(GlassPrimaryButtonStyle(disabled: state.isLoading))
            .disabled(state.isLoading)
        }
    }

    @ViewBuilder
    private var resultsSection: some View {
        if let err = state.searchError {
            VStack(alignment: .leading, spacing: Tokens.s3) {
                HStack(alignment: .top, spacing: Tokens.s2) {
                    AppIcon.warning(size: 18)
                        .foregroundStyle(Tokens.danger)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(err)
                            .font(Tokens.bodyMedium)
                            .foregroundStyle(Tokens.textPrimary)
                        Text("Our search only finds direct flights. If yours is a connecting flight, or Kiwi doesn't index it, enter the trip manually below.")
                            .font(Tokens.caption)
                            .foregroundStyle(Tokens.textSecondary)
                    }
                }
                Button { switchToManual() } label: {
                    HStack(spacing: 6) {
                        AppIcon.checklist(size: 14)
                        Text("Enter trip manually")
                        Spacer()
                        AppIcon.chevronRight(size: 12)
                    }
                    .font(Tokens.captionStrong)
                    .foregroundStyle(Tokens.accent)
                    .padding(.horizontal, Tokens.s3)
                    .padding(.vertical, Tokens.s2)
                    .background(Capsule().fill(Tokens.accentSoft))
                }
                .buttonStyle(.plain)
            }
            .padding(Tokens.s4)
            .background(RoundedRectangle(cornerRadius: Tokens.radiusMedium).fill(Tokens.danger.opacity(0.08)))
        }

        if !state.results.isEmpty {
            VStack(alignment: .leading, spacing: Tokens.s3) {
                Text("\(state.results.count) FLIGHT\(state.results.count == 1 ? "" : "S")")
                    .font(Tokens.captionStrong)
                    .foregroundStyle(Tokens.textTertiary)
                    .tracking(1.2)
                VStack(spacing: Tokens.s2) {
                    ForEach(state.results) { result in
                        FlightCard(
                            result: result,
                            isSelected: state.selected?.id == result.id,
                            onTap: { state.selected = result }
                        )
                    }
                }
            }
        }
    }

    private var manualEntryLink: some View {
        Button { state.mode = .manual } label: {
            HStack(spacing: Tokens.s2) {
                AppIcon.checklist(size: 18)
                Text("Enter trip manually")
                Spacer()
                AppIcon.chevronRight(size: 12)
            }
            .font(Tokens.bodyMedium)
            .foregroundStyle(Tokens.textSecondary)
            .padding(Tokens.s4)
            .cardBackground(corner: Tokens.radiusMedium)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Manual mode

    private var manualForm: some View {
        VStack(alignment: .leading, spacing: Tokens.s4) {
            HStack(spacing: Tokens.s2) {
                AppIcon.info(size: 14)
                    .foregroundStyle(Tokens.textTertiary)
                Text("Enter trip details directly — no flight lookup.")
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textSecondary)
            }

            HStack(spacing: Tokens.s3) {
                iataField(title: "From", placeholder: "JFK", text: Binding(
                    get: { state.manualOrigin },
                    set: { state.manualOrigin = String($0.uppercased().filter(\.isLetter).prefix(3)) }
                ))
                PhosphorSwift.Ph.arrowRight.bold.resizable().aspectRatio(contentMode: .fit)
                    .frame(width: 16, height: 16)
                    .foregroundStyle(Tokens.textTertiary)
                iataField(title: "To", placeholder: "LHR", text: Binding(
                    get: { state.manualDestination },
                    set: { state.manualDestination = String($0.uppercased().filter(\.isLetter).prefix(3)) }
                ))
            }

            VStack(alignment: .leading, spacing: Tokens.s2) {
                Text("DEPARTURE")
                    .font(Tokens.captionStrong).foregroundStyle(Tokens.textTertiary).tracking(1.2)
                DatePicker("", selection: $state.manualDeparture, in: Date()...)
                    .labelsHidden()
                    .tint(Tokens.accent)
                    .padding(Tokens.s3)
                    .cardBackground(corner: Tokens.radiusMedium)
            }

            VStack(alignment: .leading, spacing: Tokens.s2) {
                Text("ARRIVAL")
                    .font(Tokens.captionStrong).foregroundStyle(Tokens.textTertiary).tracking(1.2)
                DatePicker("", selection: $state.manualArrival, in: state.manualDeparture...)
                    .labelsHidden()
                    .tint(Tokens.accent)
                    .padding(Tokens.s3)
                    .cardBackground(corner: Tokens.radiusMedium)
            }

            Button { state.mode = .search } label: {
                HStack(spacing: Tokens.s2) {
                    AppIcon.back(size: 14)
                    Text("Back to search")
                }
                .font(Tokens.bodyMedium)
                .foregroundStyle(Tokens.accent)
            }
            .padding(.top, Tokens.s2)
        }
    }

    private func iataField(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: Tokens.s2) {
            Text(title).font(Tokens.label).foregroundStyle(Tokens.textSecondary)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(Tokens.monoLarge)
                .foregroundStyle(Tokens.textPrimary)
                .padding(.vertical, Tokens.s3)
                .padding(.horizontal, Tokens.s4)
                .cardBackground(corner: Tokens.radiusMedium)
                .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        if state.mode == .manual && state.canSaveManual {
            Button { saveManualTrip() } label: {
                Label("Generate plan", systemImage: "sparkles")
            }
            .buttonStyle(GlassPrimaryButtonStyle())
            .padding(.horizontal, Tokens.s5)
            .padding(.bottom, Tokens.s3)
        } else if state.mode == .search && state.selected != nil {
            Button { generatePlan(from: state.selected!) } label: {
                Label("Generate plan", systemImage: "sparkles")
            }
            .buttonStyle(GlassPrimaryButtonStyle())
            .padding(.horizontal, Tokens.s5)
            .padding(.bottom, Tokens.s3)
        }
    }

    // MARK: - Input parsing

    private var flightNumberRegex: NSRegularExpression {
        try! NSRegularExpression(pattern: "^([A-Z]{2}|[A-Z][0-9]|[0-9][A-Z])\\s*([0-9]{1,4})$", options: .caseInsensitive)
    }

    private var airportCodeRegex: NSRegularExpression {
        try! NSRegularExpression(pattern: "^[A-Z]{3}$", options: .caseInsensitive)
    }

    private enum DetectedToken {
        case airport(String)
        case flight(String)
    }

    private func detect(_ raw: String) -> DetectedToken? {
        let t = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "").uppercased()
        let range = NSRange(t.startIndex..., in: t)
        if flightNumberRegex.firstMatch(in: t, range: range) != nil, t.count >= 3 {
            return .flight(t)
        }
        if airportCodeRegex.firstMatch(in: t, range: range) != nil {
            return .airport(t)
        }
        return nil
    }

    private var detectedHint: String? {
        guard !state.rawInput.isEmpty else { return nil }
        switch detect(state.rawInput) {
        case .airport(let code):
            return state.originIATA == nil ? "Tap return — airport \(code) (origin)" : "Tap return — airport \(code) (destination)"
        case .flight(let fn):
            return "Tap return — flight \(fn)"
        case .none:
            return nil
        }
    }

    private func maybeAutoCommit() {
        // Auto-commit if input looks complete (exactly 3 letters for airport, or 2+digits for flight and ends with a digit)
        let t = state.rawInput.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "").uppercased()
        if t.count == 3, airportCodeRegex.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil {
            commitInput()
        }
    }

    private func commitInput() {
        switch detect(state.rawInput) {
        case .airport(let code):
            if state.originIATA == nil {
                state.originIATA = code
            } else if state.destinationIATA == nil {
                state.destinationIATA = code
            }
            state.rawInput = ""
            state.results = []
            state.searchError = nil
        case .flight(let fn):
            state.flightNumber = fn
            state.rawInput = ""
            state.results = []
            state.searchError = nil
        case .none:
            break
        }
    }

    // MARK: - Actions

    private func search() async {
        guard let origin = state.originIATA,
              let dest = state.destinationIATA,
              let date = state.date else { return }
        state.isLoading = true
        state.searchError = nil
        state.results = []
        state.selected = nil
        defer { state.isLoading = false }
        do {
            let hits = try await service.lookup(
                flightNumber: state.flightNumber,
                departureIATA: origin,
                arrivalIATA: dest,
                date: date
            )
            state.results = hits
            if hits.isEmpty {
                state.searchError = "No flights found for \(origin) → \(dest) on \(formatDate(date))."
            }
        } catch {
            state.searchError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func formatDate(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "MMM d"
        return f.string(from: d)
    }

    private var titleText: String {
        if editingTrip != nil { return "Edit trip" }
        return state.mode == .manual ? "Manual trip" : "New trip"
    }

    private func switchToManual() {
        state.mode = .manual
        if state.manualOrigin.isEmpty, let o = state.originIATA { state.manualOrigin = o }
        if state.manualDestination.isEmpty, let d = state.destinationIATA { state.manualDestination = d }
        if let d = state.date {
            let cal = Calendar.current
            state.manualDeparture = cal.date(bySettingHour: 20, minute: 0, second: 0, of: d) ?? d
            state.manualArrival = state.manualDeparture.addingTimeInterval(8 * 3600)
        }
    }

    private func generatePlan(from selected: FlightResult) {
        guard let profile = profiles.first else {
            state.searchError = "Complete onboarding first — we need your sleep profile."
            return
        }

        let originTZ = AirportTZ.timeZone(forIATA: selected.departure.iata) ?? TimeZone.current.identifier
        let destTZ = AirportTZ.timeZone(forIATA: selected.arrival.iata) ?? TimeZone.current.identifier

        let trip = TripModel(
            originIATA: selected.departure.iata,
            originCity: selected.departure.name,
            originTZ: originTZ,
            destinationIATA: selected.arrival.iata,
            destinationCity: selected.arrival.name,
            destinationTZ: destTZ,
            departureDate: selected.departure.scheduled,
            arrivalDate: selected.arrival.scheduled,
            flightCode: selected.flightIata,
            airlineName: selected.airline.name,
            isActive: true
        )
        saveTrip(trip, profile: profile)
    }

    private func saveManualTrip() {
        guard let profile = profiles.first else {
            state.searchError = "Complete onboarding first — we need your sleep profile."
            return
        }
        let originTZ = AirportTZ.timeZone(forIATA: state.manualOrigin) ?? TimeZone.current.identifier
        let destTZ = AirportTZ.timeZone(forIATA: state.manualDestination) ?? TimeZone.current.identifier
        let trip = TripModel(
            originIATA: state.manualOrigin,
            originCity: state.manualOrigin,
            originTZ: originTZ,
            destinationIATA: state.manualDestination,
            destinationCity: state.manualDestination,
            destinationTZ: destTZ,
            departureDate: state.manualDeparture,
            arrivalDate: state.manualArrival,
            flightCode: nil,
            airlineName: nil,
            isActive: true
        )
        saveTrip(trip, profile: profile)
    }

    private func saveTrip(_ trip: TripModel, profile: UserProfileModel) {
        // Pre-check: don't save a trip that produces a no-adapt plan
        let plan = Planner.generate(trip: trip.toInput(), profile: profile.toInput())
        if plan.isNoAdapt {
            noAdaptWarning = plan.noAdaptReason ?? "This trip doesn't require a jet lag plan."
            return
        }

        withAnimation(.easeIn(duration: 0.2)) { isGenerating = true }
        // Give the overlay a minimum visible time so the user sees the loading UX
        let start = Date()
        let minDuration: TimeInterval = 2.2

        Task { @MainActor in
            // If editing an existing trip, clear its old actions first
            if let existing = editingTrip {
                NotificationScheduler.shared.clear(trip: existing)
                for action in existing.actions {
                    modelContext.delete(action)
                }
                existing.originIATA = trip.originIATA
                existing.originCity = trip.originCity
                existing.originTZ = trip.originTZ
                existing.destinationIATA = trip.destinationIATA
                existing.destinationCity = trip.destinationCity
                existing.destinationTZ = trip.destinationTZ
                existing.departureDate = trip.departureDate
                existing.arrivalDate = trip.arrivalDate
                existing.flightCode = trip.flightCode
                existing.airlineName = trip.airlineName
                attach(plan: plan, to: existing)
                do {
                    try modelContext.save()
                    NotificationScheduler.shared.schedule(trip: existing)
                } catch {
                    state.searchError = "Couldn't save trip: \(error.localizedDescription)"
                    isGenerating = false
                    return
                }
            } else {
                modelContext.insert(trip)
                attach(plan: plan, to: trip)
                do {
                    try modelContext.save()
                    await NotificationScheduler.shared.requestAuthorizationIfNeeded()
                    NotificationScheduler.shared.schedule(trip: trip)
                } catch {
                    state.searchError = "Couldn't save trip: \(error.localizedDescription)"
                    isGenerating = false
                    return
                }
            }

            // Ensure overlay is visible for at least minDuration
            let elapsed = Date().timeIntervalSince(start)
            if elapsed < minDuration {
                try? await Task.sleep(nanoseconds: UInt64((minDuration - elapsed) * 1_000_000_000))
            }
            dismiss()
        }
    }

    private func attach(plan: GeneratedPlan, to trip: TripModel) {
        for action in plan.actions {
            let model = PlanActionModel(from: action)
            model.trip = trip
            modelContext.insert(model)
        }
    }
}

// MARK: - Chip

enum ChipIcon {
    case departure, arrival, ticket
}

private struct Chip: View {
    let label: String
    let icon: ChipIcon
    var tint: Color = Tokens.textPrimary
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            iconView
                .foregroundStyle(tint)
            Text(label)
                .font(Tokens.captionStrong)
                .foregroundStyle(tint)
            Button(action: onRemove) {
                AppIcon.xMark(size: 14)
                    .foregroundStyle(tint.opacity(0.5))
            }
        }
        .padding(.horizontal, Tokens.s3)
        .padding(.vertical, 6)
        .background(Capsule().fill(Tokens.bgElev1))
        .overlay(Capsule().stroke(Tokens.border, lineWidth: 1))
    }

    @ViewBuilder
    private var iconView: some View {
        switch icon {
        case .departure: AppIcon.airplaneTakeoff(size: 11)
        case .arrival: AppIcon.airplaneLanding(size: 11)
        case .ticket: AppIcon.ticket(size: 11)
        }
    }
}

// MARK: - FlowLayout

private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 300
        let rects = layout(in: width, subviews: subviews)
        let maxY = rects.map { $0.maxY }.max() ?? 0
        return CGSize(width: width, height: maxY)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rects = layout(in: bounds.width, subviews: subviews)
        for (i, sv) in subviews.enumerated() {
            sv.place(at: CGPoint(x: bounds.minX + rects[i].minX, y: bounds.minY + rects[i].minY), proposal: .unspecified)
        }
    }

    private func layout(in maxWidth: CGFloat, subviews: Subviews) -> [CGRect] {
        var rects: [CGRect] = []
        var cursor = CGPoint.zero
        var rowHeight: CGFloat = 0
        for sv in subviews {
            let size = sv.sizeThatFits(.unspecified)
            if cursor.x + size.width > maxWidth {
                cursor.x = 0
                cursor.y += rowHeight + spacing
                rowHeight = 0
            }
            rects.append(CGRect(origin: cursor, size: size))
            cursor.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return rects
    }
}

// MARK: - Flight card

private struct FlightCard: View {
    let result: FlightResult
    let isSelected: Bool
    let onTap: () -> Void

    private var depTime: String { timeFormatter.string(from: result.departure.scheduled) }
    private var arrTime: String { timeFormatter.string(from: result.arrival.scheduled) }
    private var depDate: String { dateFormatter.string(from: result.departure.scheduled) }

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: Tokens.s3) {
                HStack {
                    Text(result.flightIata)
                        .font(Tokens.captionStrong)
                        .foregroundStyle(Tokens.accent)
                    Text("·").foregroundStyle(Tokens.textTertiary)
                    Text(result.airline.name)
                        .font(Tokens.caption)
                        .foregroundStyle(Tokens.textSecondary)
                        .lineLimit(1)
                    Spacer()
                    Text(depDate)
                        .font(Tokens.caption)
                        .foregroundStyle(Tokens.textTertiary)
                }
                HStack(alignment: .top, spacing: Tokens.s3) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(depTime).font(Tokens.monoLarge).foregroundStyle(Tokens.textPrimary)
                        Text(result.departure.iata).font(Tokens.label).foregroundStyle(Tokens.textSecondary)
                    }
                    Spacer()
                    VStack(spacing: 2) {
                        Text(result.durationFormatted).font(Tokens.caption).foregroundStyle(Tokens.textTertiary)
                        Rectangle().fill(Tokens.borderStrong).frame(height: 1).frame(maxWidth: 80)
                        Text(stopsLabel)
                            .font(Tokens.captionStrong)
                            .foregroundStyle(result.isDirect ? Tokens.success : Tokens.accent)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(arrTime).font(Tokens.monoLarge).foregroundStyle(Tokens.textPrimary)
                        Text(result.arrival.iata).font(Tokens.label).foregroundStyle(Tokens.textSecondary)
                    }
                }
            }
            .padding(Tokens.s4)
            .background(
                RoundedRectangle(cornerRadius: Tokens.radiusMedium, style: .continuous)
                    .fill(isSelected ? Tokens.accentSoft : Tokens.bgElev1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.radiusMedium, style: .continuous)
                    .stroke(isSelected ? Tokens.accent : Tokens.border, lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var stopsLabel: String {
        if result.isDirect { return "Direct" }
        let n = result.stops ?? ((result.segments?.count ?? 1) - 1)
        return n == 1 ? "1 stop" : "\(n) stops"
    }

    private var timeFormatter: DateFormatter {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f
    }
    private var dateFormatter: DateFormatter {
        let f = DateFormatter(); f.dateFormat = "EEE, MMM d"; return f
    }
}
