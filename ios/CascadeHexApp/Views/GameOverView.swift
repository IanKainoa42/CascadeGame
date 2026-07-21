import SwiftUI

/// Compact game-over card pinned near the top so the slow-motion replay of
/// the winning cascade stays visible on the board behind it.
struct GameOverCard: View {
    var winner: Int?
    var onPlayAgain: () -> Void

    var body: some View {
        VStack(spacing: 11) {
            if let w = winner {
                Text("\(Theme.playerName(w)) wins")
                    .font(.title.weight(.heavy))
                    .foregroundStyle(Theme.players[w])
                    .shadow(color: Theme.players[w].opacity(0.7), radius: 13)
            } else {
                Text("Draw").font(.title.weight(.heavy)).foregroundStyle(Theme.ink)
            }
            Text("Last color with orbs on the board.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            Button(action: onPlayAgain) {
                Text("Play again")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 22).padding(.vertical, 9)
                    .background(Theme.players[0], in: RoundedRectangle(cornerRadius: 11))
                    .foregroundStyle(Theme.background)
            }
            .buttonStyle(.plain)
            Text("↻ replaying the winning cascade — slow motion")
                .font(.system(size: 11))
                .foregroundStyle(Theme.hint)
        }
        .padding(.horizontal, 26).padding(.vertical, 18)
        .background(Theme.background.opacity(0.88), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line))
        .shadow(color: .black.opacity(0.6), radius: 22, y: 8)
    }
}
