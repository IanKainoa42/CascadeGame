import SwiftUI
import CascadeEngine

/// Pre-game configuration: players, board, capture, terrain, speed, seats.
/// Free tier: solo vs AI, 3 games/day. Extra human seats and online matches
/// sit behind the unlock.
struct MenuView: View {
    @Bindable var vm: GameViewModel
    var store: StoreManager
    var limiter: GameLimiter
    var onStart: () -> Void
    var onShowPaywall: () -> Void
    var onStartOnline: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var terrain: Terrain = .normal

    var body: some View {
        NavigationStack {
            Form {
                Section("Match") {
                    Picker("Players", selection: $vm.config.players) {
                        ForEach(2...4, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Picker("Board", selection: $vm.config.radius) {
                        Text("Small · 19").tag(2)
                        Text("Medium · 37").tag(3)
                        Text("Large · 61").tag(4)
                    }
                    Picker("Capture", selection: $vm.config.captureMode) {
                        Text("Clash").tag(CaptureMode.clash)
                        Text("Instant").tag(CaptureMode.instant)
                    }
                    Picker("Terrain", selection: $terrain) {
                        Text("Stable").tag(Terrain.stable)
                        Text("Normal").tag(Terrain.normal)
                        Text("Brittle").tag(Terrain.brittle)
                    }
                    Picker("Speed", selection: $vm.waveDelay) {
                        Text("Calm").tag(0.30)
                        Text("Normal").tag(0.185)
                        Text("Fast").tag(0.105)
                    }
                }

                Section {
                    ForEach(0..<vm.config.players, id: \.self) { p in
                        seatRow(p)
                    }
                } header: {
                    Text("Seats")
                } footer: {
                    if !store.isUnlocked {
                        Text("Free games are you vs the AI. Unlock to hand seats to friends (pass-and-play).")
                    }
                }

                Section {
                    Button {
                        startTapped()
                    } label: {
                        HStack {
                            Text("New game").font(.headline)
                            Spacer()
                            if !store.isUnlocked {
                                Text("\(limiter.remainingToday) of \(GameLimiter.freeGamesPerDay) free today")
                                    .font(.caption)
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                    }

                    Button {
                        if store.isUnlocked { onStartOnline() } else { onShowPaywall() }
                    } label: {
                        HStack {
                            Text("Online match")
                            Spacer()
                            if !store.isUnlocked { Image(systemName: "lock.fill").font(.caption) }
                        }
                    }
                }
            }
            .navigationTitle("Cascade Hex")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: terrain, initial: true) { _, t in
            vm.config.crackLimit = t.crackLimit
        }
    }

    private func seatRow(_ p: Int) -> some View {
        HStack {
            Circle().fill(Theme.players[p]).frame(width: 11, height: 11)
            Text(Theme.playerName(p))
            Spacer()
            Picker("", selection: seatBinding(p)) {
                Text("Human").tag(SeatKind.human)
                Text("AI").tag(SeatKind.ai)
            }
            .pickerStyle(.segmented)
            .frame(width: 150)
        }
    }

    /// Seat 0 is always the local human. Other seats need the unlock to be
    /// human (pass-and-play is a paid feature); tapping the lock shows the pitch.
    private func seatBinding(_ p: Int) -> Binding<SeatKind> {
        Binding {
            vm.seats[p]
        } set: { newValue in
            if p == 0 { vm.seats[p] = .human; return }
            if newValue == .human && !store.isUnlocked {
                onShowPaywall()
                return
            }
            vm.seats[p] = newValue
        }
    }

    private func startTapped() {
        guard limiter.canStartGame(unlocked: store.isUnlocked) else {
            onShowPaywall()
            return
        }
        limiter.recordGameStart(unlocked: store.isUnlocked)
        onStart()
        dismiss()
    }
}
