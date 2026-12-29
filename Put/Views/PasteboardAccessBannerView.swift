import SwiftUI

/// Slim Liquid Glass banner shown between the top bar and cards while capture is restricted.
struct PasteboardAccessBannerView: View {
    let status: PasteboardAccessStatus
    let onOpenSystemSettings: () -> Void

    var body: some View {
        if banner.isVisible {
            HStack(spacing: 10) {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .accessibilityHidden(true)
                Text(PasteboardAccessBanner.message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                if banner.showsOpenSystemSettings {
                    Button(banner.openButtonTitle, action: onOpenSystemSettings)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(.white)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .glassEffect(.regular, in: Capsule())
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
    }

    private var banner: PasteboardAccessBanner {
        PasteboardAccessBanner(status: status)
    }
}
