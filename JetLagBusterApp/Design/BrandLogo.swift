import SwiftUI

/// In-app logo — renders the actual app icon PNG so it matches what the user sees
/// on their home screen. Non-interactive.
struct BrandLogo: View {
    var size: CGFloat = 32

    var body: some View {
        Image("BrandLogo")
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: size, height: size)
            .clipShape(Circle())
    }
}

/// Small horizontal wordmark for settings, etc.
struct BrandWordmark: View {
    var body: some View {
        HStack(spacing: 6) {
            BrandLogo(size: 22)
            Text("jetlag")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Tokens.textPrimary)
            + Text("buster")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Tokens.accent)
        }
    }
}
