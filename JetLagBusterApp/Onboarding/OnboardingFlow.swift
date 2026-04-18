import SwiftUI
import SwiftData
import JetLagCore
import PhosphorSwift

struct OnboardingFlow: View {
    @Environment(\.modelContext) private var modelContext
    @State private var step = 0
    private let totalSteps = 4

    @State private var bedtime: Date = defaultTime(hour: 23)
    @State private var waketime: Date = defaultTime(hour: 7)
    @State private var chronotype: Chronotype = .neutral
    @State private var useCaffeine = true
    @State private var useMelatonin = true

    var body: some View {
        ZStack {
            Tokens.bgBase.ignoresSafeArea()
            VStack(spacing: 0) {
                progressBar
                TabView(selection: $step) {
                    welcomeStep.tag(0)
                    sleepStep.tag(1)
                    chronotypeStep.tag(2)
                    preferencesStep.tag(3)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut, value: step)

                footer
                    .padding(.horizontal, Tokens.s5)
                    .padding(.bottom, Tokens.s5)
            }
        }
    }

    private var progressBar: some View {
        HStack(spacing: Tokens.s2) {
            ForEach(0..<totalSteps, id: \.self) { i in
                Capsule()
                    .fill(i <= step ? Tokens.accent : Tokens.border)
                    .frame(height: 3)
            }
        }
        .padding(.horizontal, Tokens.s5)
        .padding(.top, Tokens.s4)
    }

    private var welcomeStep: some View {
        VStack(spacing: Tokens.s4) {
            Spacer(minLength: 0)
            ZStack {
                Circle()
                    .fill(Tokens.accentSoft)
                    .frame(width: 200, height: 200)
                    .blur(radius: 40)
                Ph.sunHorizon.fill.resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 96, height: 96)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Tokens.accent, Color(red: 0.95, green: 0.65, blue: 0.25)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
            }
            VStack(spacing: Tokens.s2) {
                Text("jetlagbuster")
                    .font(Tokens.displayLarge)
                    .foregroundStyle(Tokens.textPrimary)
                Text("Shift your body clock before you fly.")
                    .font(Tokens.body)
                    .foregroundStyle(Tokens.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Tokens.s8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.s5)
    }

    private var sleepStep: some View {
        VStack(alignment: .leading, spacing: Tokens.s6) {
            header("Your sleep", "When do you usually go to bed and wake up?")

            VStack(spacing: Tokens.s3) {
                timeRow(
                    title: "Bedtime",
                    icon: { Ph.moonStars.bold.resizable().aspectRatio(contentMode: .fit).frame(width: 22, height: 22) },
                    selection: $bedtime,
                    color: Tokens.color(for: .sleep)
                )
                timeRow(
                    title: "Wake time",
                    icon: { Ph.sun.bold.resizable().aspectRatio(contentMode: .fit).frame(width: 22, height: 22) },
                    selection: $waketime,
                    color: Tokens.accent
                )
            }

            Spacer()
        }
        .padding(.horizontal, Tokens.s5)
        .padding(.top, Tokens.s4)
    }

    private var chronotypeStep: some View {
        VStack(alignment: .leading, spacing: Tokens.s6) {
            header("What's your rhythm?", "Used to tune how quickly we shift your clock east vs. west.")

            VStack(spacing: Tokens.s3) {
                ForEach(Chronotype.allCases, id: \.self) { type in
                    chronotypeOption(type)
                }
            }

            Spacer()
        }
        .padding(.horizontal, Tokens.s5)
        .padding(.top, Tokens.s4)
    }

    private func chronotypeOption(_ type: Chronotype) -> some View {
        let isSelected = chronotype == type
        let icon: Image = {
            switch type {
            case .earlyBird: return Ph.sunHorizon.bold
            case .neutral: return Ph.circleHalf.bold
            case .nightOwl: return Ph.moonStars.bold
            }
        }()
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                chronotype = type
            }
        } label: {
            HStack(spacing: Tokens.s3) {
                icon.resizable().aspectRatio(contentMode: .fit)
                    .frame(width: 24, height: 24)
                    .foregroundStyle(isSelected ? Tokens.accent : Tokens.textTertiary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(isSelected ? Tokens.accentSoft : Tokens.border))
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.displayName)
                        .font(Tokens.headline)
                        .foregroundStyle(Tokens.textPrimary)
                    Text(type.subtitle)
                        .font(Tokens.caption)
                        .foregroundStyle(Tokens.textTertiary)
                }
                Spacer()
                if isSelected {
                    Ph.checkCircle.fill.resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 22, height: 22)
                        .foregroundStyle(Tokens.accent)
                }
            }
            .padding(Tokens.s4)
            .background(
                RoundedRectangle(cornerRadius: Tokens.radiusLarge, style: .continuous)
                    .fill(isSelected ? Tokens.accentSoft.opacity(0.5) : Tokens.bgElev1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.radiusLarge, style: .continuous)
                    .stroke(isSelected ? Tokens.accent : Tokens.border, lineWidth: isSelected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var preferencesStep: some View {
        VStack(alignment: .leading, spacing: Tokens.s6) {
            header("Preferences", "Toggle what you're open to using.")

            VStack(spacing: Tokens.s3) {
                preferenceRow(
                    title: "Caffeine",
                    subtitle: "Strategic coffee to support the shift",
                    icon: { Ph.coffee.bold.resizable().aspectRatio(contentMode: .fit).frame(width: 22, height: 22) },
                    tint: Tokens.color(for: .caffeineOK),
                    isOn: $useCaffeine
                )
                preferenceRow(
                    title: "Melatonin",
                    subtitle: "Low-dose (0.5 mg) fast-release",
                    icon: { Ph.pill.bold.resizable().aspectRatio(contentMode: .fit).frame(width: 22, height: 22) },
                    tint: Tokens.color(for: .melatonin),
                    isOn: $useMelatonin
                )
            }

            Spacer()
        }
        .padding(.horizontal, Tokens.s5)
        .padding(.top, Tokens.s4)
    }

    private func header(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.s2) {
            Text(title)
                .font(Tokens.title)
                .foregroundStyle(Tokens.textPrimary)
            Text(subtitle)
                .font(Tokens.body)
                .foregroundStyle(Tokens.textSecondary)
        }
    }

    private func timeRow<Icon: View>(title: String, @ViewBuilder icon: () -> Icon, selection: Binding<Date>, color: Color) -> some View {
        HStack(spacing: Tokens.s3) {
            icon()
                .foregroundStyle(color)
                .frame(width: 40, height: 40)
                .background(Circle().fill(color.opacity(0.12)))
            Text(title)
                .font(Tokens.headline)
                .foregroundStyle(Tokens.textPrimary)
            Spacer()
            DatePicker("", selection: selection, displayedComponents: [.hourAndMinute])
                .labelsHidden()
                .tint(Tokens.accent)
        }
        .padding(Tokens.s4)
        .cardBackground()
    }

    private func preferenceRow<Icon: View>(title: String, subtitle: String, @ViewBuilder icon: () -> Icon, tint: Color, isOn: Binding<Bool>) -> some View {
        HStack(spacing: Tokens.s3) {
            icon()
                .foregroundStyle(isOn.wrappedValue ? tint : Tokens.textTertiary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(isOn.wrappedValue ? tint.opacity(0.12) : Tokens.border))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Tokens.headline)
                    .foregroundStyle(Tokens.textPrimary)
                Text(subtitle)
                    .font(Tokens.caption)
                    .foregroundStyle(Tokens.textTertiary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(Tokens.accent)
        }
        .padding(Tokens.s4)
        .cardBackground()
    }

    private var footer: some View {
        HStack(spacing: Tokens.s3) {
            if step > 0 {
                Button("Back") { step = max(0, step - 1) }
                    .buttonStyle(GlassSecondaryButtonStyle())
            }
            Button(step == totalSteps - 1 ? "Get started" : "Continue") {
                if step < totalSteps - 1 {
                    step += 1
                } else {
                    saveProfile()
                }
            }
            .buttonStyle(GlassPrimaryButtonStyle())
        }
    }

    private func saveProfile() {
        let bedMinutes = minutesFromDate(bedtime)
        let wakeMinutes = minutesFromDate(waketime)
        let profile = UserProfileModel(
            habitualBedtimeMinutes: bedMinutes,
            habitualWaketimeMinutes: wakeMinutes,
            chronotype: chronotype,
            age: 30,
            sex: .unspecified,
            useCaffeine: useCaffeine,
            useMelatonin: useMelatonin
        )
        modelContext.insert(profile)
        try? modelContext.save()
    }

    private func minutesFromDate(_ d: Date) -> Int {
        let cal = Calendar.current
        let c = cal.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private static func defaultTime(hour: Int) -> Date {
        var c = DateComponents()
        c.hour = hour
        c.minute = 0
        return Calendar.current.date(from: c) ?? Date()
    }
}
