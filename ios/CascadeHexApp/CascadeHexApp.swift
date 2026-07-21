import SwiftUI
import CascadeEngine

@main
struct CascadeHexApp: App {
    @State private var vm = GameViewModel()
    @State private var store = StoreManager()
    @State private var limiter = GameLimiter()

    var body: some Scene {
        WindowGroup {
            ContentView(vm: vm, store: store, limiter: limiter)
                .preferredColorScheme(.dark)
        }
    }
}

struct ContentView: View {
    @Bindable var vm: GameViewModel
    var store: StoreManager
    var limiter: GameLimiter

    @State private var showMenu = false
    @State private var showPaywall = false
    @State private var startedOnce = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 12) {
                header
                HUD(vm: vm)
                BoardView(vm: vm)
                    .padding(.horizontal, 6)
                Spacer(minLength: 0)
            }
            .padding(.top, 6)

            if vm.state.gameOver {
                VStack {
                    GameOverCard(winner: vm.state.winner) {
                        if limiter.canStartGame(unlocked: store.isUnlocked) {
                            limiter.recordGameStart(unlocked: store.isUnlocked)
                            vm.newGame()
                        } else {
                            showPaywall = true
                        }
                    }
                    .padding(.top, 60)
                    Spacer()
                }
                .transition(.opacity)
            }
        }
        .sheet(isPresented: $showMenu) {
            MenuView(vm: vm, store: store, limiter: limiter,
                     onStart: { vm.newGame() },
                     onShowPaywall: { showMenu = false; showPaywall = true },
                     onStartOnline: { startOnline() })
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(store: store, limiter: limiter)
        }
        .onAppear {
            guard !startedOnce else { return }
            startedOnce = true
            // first game of the session counts against the free tier
            if limiter.canStartGame(unlocked: store.isUnlocked) {
                limiter.recordGameStart(unlocked: store.isUnlocked)
                vm.newGame()
            } else {
                showPaywall = true
            }
        }
    }

    private var header: some View {
        HStack {
            Text("CASCADE HEX")
                .font(.system(size: 19, weight: .heavy))
                .kerning(3)
                .foregroundStyle(
                    LinearGradient(colors: [Theme.players[0], Theme.players[3], Theme.players[1]],
                                   startPoint: .leading, endPoint: .trailing))
            Spacer()
            Button {
                showMenu = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.title3)
                    .foregroundStyle(Theme.muted)
                    .padding(8)
                    .background(Theme.panel2, in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
    }

    private func startOnline() {
        showMenu = false
        MatchManager.shared.authenticate()
        Task {
            try? await MatchManager.shared.findMatch(config: vm.config)
        }
    }
}
