import SwiftUI
import SwiftData
import JetLagCore

struct RootView: View {
    @Query private var profiles: [UserProfileModel]

    var body: some View {
        if profiles.isEmpty {
            OnboardingFlow()
        } else {
            HomeScreen()
        }
    }
}
