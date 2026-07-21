import SwiftUI
import CascadeEngine

/// Score chips + move bar + status line.
struct HUD: View {
    @Bindable var vm: GameViewModel

    var body: some View {
        VStack(spacing: 10) {
            scoreChips
            moveBar
            Text(vm.statusText)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .center)
                .lineLimit(2)
                .animation(.none, value: vm.statusText)
        }
    }

    private var scoreChips: some View {
        HStack(spacing: 8) {
            ForEach(0..<vm.config.players, id: \.self) { p in
                let color = Theme.players[p]
                let isCurrent = p == vm.state.current && !vm.state.gameOver
                HStack(spacing: 6) {
                    Circle().fill(color).frame(width: 9, height: 9)
                    Text(Theme.playerName(p)).font(.caption.weight(.bold))
                    Text(vm.seats[p] == .ai ? "AI" : "You")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                    Text("\(vm.state.orbCount(of: p))")
                        .font(.caption.weight(.heavy))
                        .monospacedDigit()
                }
                .foregroundStyle(color)
                .padding(.horizontal, 11).padding(.vertical, 6)
                .background(color.opacity(0.10), in: Capsule())
                .overlay(Capsule().strokeBorder(color.opacity(isCurrent ? 1 : 0.35),
                                                lineWidth: isCurrent ? 1.5 : 1))
                .opacity(vm.state.alive[p] ? 1 : 0.35)
            }
        }
    }

    private var moveBar: some View {
        HStack(spacing: 7) {
            ForEach(MoveKind.allCases, id: \.self) { kind in
                moveButton(kind)
            }
        }
    }

    private func moveButton(_ kind: MoveKind) -> some View {
        let charge = vm.charges(kind)
        let selected = vm.selectedMove == kind
        let color = moveColor(kind)
        let disabled = !vm.activeSeatIsHuman || (charge ?? 1) <= 0
        return Button {
            vm.selectedMove = kind
        } label: {
            HStack(spacing: 5) {
                Text(moveGlyph(kind)).font(.system(size: 14))
                Text(moveName(kind)).font(.caption.weight(.semibold))
                if let charge {
                    Text("\(charge)")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(Theme.background)
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(color, in: Capsule())
                }
            }
            .foregroundStyle(Color(hex: 0xCDD6EE))
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11)
                .strokeBorder(selected ? color : Theme.line, lineWidth: selected ? 1.5 : 1))
            .opacity(disabled ? 0.4 : 1)
        }
        .disabled(disabled)
        .buttonStyle(.plain)
    }

    private func moveGlyph(_ k: MoveKind) -> String {
        switch k {
        case .seed: return "+"
        case .catalyst: return "⚡"
        case .dampen: return "❄"
        case .siphon: return "◇"
        case .bulwark: return "▦"
        }
    }
    private func moveName(_ k: MoveKind) -> String {
        switch k {
        case .seed: return "Seed"
        case .catalyst: return "Catalyst"
        case .dampen: return "Dampen"
        case .siphon: return "Siphon"
        case .bulwark: return "Bulwark"
        }
    }
    private func moveColor(_ k: MoveKind) -> Color {
        switch k {
        case .seed: return Color(hex: 0x9FB3D8)
        case .catalyst: return Color(hex: 0xF5B53D)
        case .dampen: return Color(hex: 0x7FD0FF)
        case .siphon: return Color(hex: 0x8AFFC1)
        case .bulwark: return Theme.wallAccent
        }
    }
}
