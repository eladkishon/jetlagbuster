import SwiftUI
import SwiftData
import JetLagCore
import PhosphorSwift

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfileModel]
    @State private var notificationStatus: NotificationStatus = .unknown

    enum NotificationStatus { case unknown, granted, denied, notDetermined }

    var body: some View {
        NavigationStack {
            ZStack {
                Tokens.bgBase.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.s5) {
                        if let profile = profiles.first {
                            profileSection(profile)
                        }
                        notificationsSection
                        aboutSection
                    }
                    .padding(.horizontal, Tokens.s5)
                    .padding(.vertical, Tokens.s4)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Tokens.bgBase, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Settings")
                        .font(Tokens.headline)
                        .foregroundStyle(Tokens.textPrimary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Tokens.accent)
                }
            }
        }
        .task {
            notificationStatus = await NotificationScheduler.shared.currentStatus()
        }
    }

    private func profileSection(_ profile: UserProfileModel) -> some View {
        VStack(alignment: .leading, spacing: Tokens.s3) {
            sectionHeader("Your profile")
            VStack(spacing: 0) {
                timeRow(
                    title: "Bedtime",
                    icon: { Ph.moonStars.bold.resizable().aspectRatio(contentMode: .fit).frame(width: 18, height: 18) },
                    tint: Tokens.color(for: .sleep),
                    minutes: Binding(
                        get: { profile.habitualBedtimeMinutes },
                        set: { profile.habitualBedtimeMinutes = $0; try? modelContext.save() }
                    ))
                divider
                timeRow(
                    title: "Wake time",
                    icon: { Ph.sun.bold.resizable().aspectRatio(contentMode: .fit).frame(width: 18, height: 18) },
                    tint: Tokens.accent,
                    minutes: Binding(
                        get: { profile.habitualWaketimeMinutes },
                        set: { profile.habitualWaketimeMinutes = $0; try? modelContext.save() }
                    ))
                divider
                toggleRow(
                    title: "Caffeine",
                    icon: { Ph.coffee.bold.resizable().aspectRatio(contentMode: .fit).frame(width: 18, height: 18) },
                    tint: Tokens.color(for: .caffeineOK),
                    isOn: Binding(
                        get: { profile.useCaffeine },
                        set: { profile.useCaffeine = $0; try? modelContext.save() }
                    ))
                divider
                toggleRow(
                    title: "Melatonin",
                    icon: { Ph.pill.bold.resizable().aspectRatio(contentMode: .fit).frame(width: 18, height: 18) },
                    tint: Tokens.color(for: .melatonin),
                    isOn: Binding(
                        get: { profile.useMelatonin },
                        set: { profile.useMelatonin = $0; try? modelContext.save() }
                    ))
            }
            .cardBackground()
        }
    }

    private var notificationsSection: some View {
        VStack(alignment: .leading, spacing: Tokens.s3) {
            sectionHeader("Notifications")
            VStack(spacing: 0) {
                HStack {
                    AppIcon.bell(size: 18)
                        .foregroundStyle(Tokens.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(notificationStatusText)
                            .font(Tokens.bodyMedium)
                            .foregroundStyle(Tokens.textPrimary)
                        Text(notificationStatusSubtitle)
                            .font(Tokens.caption)
                            .foregroundStyle(Tokens.textTertiary)
                    }
                    Spacer()
                    if notificationStatus == .denied {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .font(Tokens.captionStrong)
                        .foregroundStyle(Tokens.accent)
                    } else if notificationStatus == .notDetermined {
                        Button("Enable") {
                            Task {
                                await NotificationScheduler.shared.requestAuthorizationIfNeeded()
                                notificationStatus = await NotificationScheduler.shared.currentStatus()
                            }
                        }
                        .font(Tokens.captionStrong)
                        .foregroundStyle(Tokens.accent)
                    }
                }
                .padding(Tokens.s4)

                if notificationStatus == .granted {
                    divider
                    Button {
                        Task { await NotificationScheduler.shared.sendTestNotification() }
                    } label: {
                        HStack {
                            AppIcon.paperPlane(size: 16)
                                .foregroundStyle(Tokens.textSecondary)
                            Text("Send test notification")
                                .font(Tokens.bodyMedium)
                                .foregroundStyle(Tokens.textPrimary)
                            Spacer()
                        }
                        .padding(Tokens.s4)
                    }
                    .buttonStyle(.plain)
                }
            }
            .cardBackground()
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: Tokens.s3) {
            sectionHeader("The science")
            VStack(alignment: .leading, spacing: Tokens.s3) {
                Text("jetlagbuster shifts your circadian clock toward your destination using the light phase-response curve.")
                    .font(Tokens.body)
                    .foregroundStyle(Tokens.textPrimary)
                Text("Pre-trip, small daily shifts in sleep, light, caffeine, and melatonin move your body clock up to ~2 hours per day west and ~1.5 hours per day east — roughly twice as fast as natural drift.")
                    .font(Tokens.body)
                    .foregroundStyle(Tokens.textSecondary)
                Text("Burgess (2011) protocol; Roach & Sargent (2019) for in-flight rules. Open about every assumption — see the \"Why this plan\" sheet on any trip for full math + sources.")
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textTertiary)
            }
            .padding(Tokens.s4)
            .cardBackground()

            sectionHeader("Made by")
            VStack(alignment: .leading, spacing: Tokens.s2) {
                Text("Built solo by Elad Kishon.")
                    .font(Tokens.bodyMedium)
                    .foregroundStyle(Tokens.textPrimary)
                Link(destination: URL(string: "mailto:elad.kishon@gmail.com?subject=jetlagbuster")!) {
                    HStack(spacing: 6) {
                        Ph.envelope.bold.resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 14, height: 14)
                            .foregroundStyle(Tokens.accent)
                        Text("elad.kishon@gmail.com")
                            .font(Tokens.bodyMedium)
                            .foregroundStyle(Tokens.accent)
                    }
                }
                Text("Version \(appVersionString)")
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textTertiary)
            }
            .padding(Tokens.s4)
            .cardBackground()
        }
    }

    private var appVersionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(version) (\(build))"
    }

    private var divider: some View {
        Rectangle()
            .fill(Tokens.border)
            .frame(height: 1)
            .padding(.leading, Tokens.s4)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text.uppercased())
            .font(Tokens.captionStrong)
            .foregroundStyle(Tokens.textTertiary)
            .tracking(1.2)
    }

    private func timeRow<Icon: View>(title: String, @ViewBuilder icon: () -> Icon, tint: Color, minutes: Binding<Int>) -> some View {
        HStack(spacing: Tokens.s3) {
            icon()
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(Circle().fill(tint.opacity(0.12)))
            Text(title)
                .font(Tokens.bodyMedium)
                .foregroundStyle(Tokens.textPrimary)
            Spacer()
            DatePicker(
                "",
                selection: Binding(
                    get: {
                        var c = DateComponents()
                        c.hour = minutes.wrappedValue / 60
                        c.minute = minutes.wrappedValue % 60
                        return Calendar.current.date(from: c) ?? Date()
                    },
                    set: { newDate in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                        minutes.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                    }
                ),
                displayedComponents: [.hourAndMinute]
            )
            .labelsHidden()
            .tint(Tokens.accent)
        }
        .padding(Tokens.s4)
    }

    private func toggleRow<Icon: View>(title: String, @ViewBuilder icon: () -> Icon, tint: Color, isOn: Binding<Bool>) -> some View {
        HStack(spacing: Tokens.s3) {
            icon()
                .foregroundStyle(isOn.wrappedValue ? tint : Tokens.textTertiary)
                .frame(width: 32, height: 32)
                .background(Circle().fill(isOn.wrappedValue ? tint.opacity(0.12) : Tokens.border))
            Text(title)
                .font(Tokens.bodyMedium)
                .foregroundStyle(Tokens.textPrimary)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(Tokens.accent)
        }
        .padding(Tokens.s4)
    }

    private var notificationStatusText: String {
        switch notificationStatus {
        case .unknown: return "Checking…"
        case .granted: return "Enabled"
        case .denied: return "Disabled in Settings"
        case .notDetermined: return "Not yet enabled"
        }
    }

    private var notificationStatusSubtitle: String {
        switch notificationStatus {
        case .granted: return "You'll be reminded at each action time."
        case .denied: return "Turn on notifications in Settings."
        case .notDetermined: return "Get reminded when it's time to act."
        default: return ""
        }
    }
}
