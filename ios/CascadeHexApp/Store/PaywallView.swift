import SwiftUI

/// The unlock pitch. Shown when the daily free games run out or a locked
/// feature (extra human seats, online) is tapped.
struct PaywallView: View {
    var store: StoreManager
    var limiter: GameLimiter
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            Text("⬡").font(.system(size: 44))
            Text("Unlock Cascade Hex")
                .font(.title2.weight(.heavy))
                .foregroundStyle(Theme.ink)

            VStack(alignment: .leading, spacing: 10) {
                bullet("∞", "Unlimited games — no daily cap")
                bullet("👥", "Pass-and-play with 2–4 players on one device")
                bullet("🌐", "Online matches against friends via Game Center")
                bullet("♾️", "One-time purchase. Yours forever, on all your devices.")
            }
            .padding(16)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))

            if limiter.remainingToday == 0 && !store.isUnlocked {
                Text("You've played your \(GameLimiter.freeGamesPerDay) free games today — come back tomorrow, or unlock now.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }

            Button {
                Task {
                    if await store.purchaseUnlock() { dismiss() }
                }
            } label: {
                Text(store.unlockProduct.map { "Unlock — \($0.displayPrice)" } ?? "Unlock")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Theme.players[0], in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(Theme.background)
            }
            .buttonStyle(.plain)

            Button("Restore Purchases") {
                Task { await store.restorePurchases() }
            }
            .font(.footnote)
            .foregroundStyle(Theme.muted)

            if let err = store.purchaseError {
                Text(err).font(.caption).foregroundStyle(Theme.players[1])
                    .multilineTextAlignment(.center)
            }

            Button("Not now") { dismiss() }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.muted)
        }
        .padding(24)
        .frame(maxWidth: 420)
        .task { await store.loadProducts() }
        .presentationBackground(Theme.background)
    }

    private func bullet(_ glyph: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(glyph).frame(width: 24)
            Text(text).font(.subheadline).foregroundStyle(Theme.ink)
        }
    }
}
