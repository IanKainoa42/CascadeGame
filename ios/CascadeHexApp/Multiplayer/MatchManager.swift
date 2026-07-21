//
//  MatchManager.swift
//  CascadeHexApp
//
//  Game Center turn-based multiplayer bridge for Cascade·Hex.
//
//  Design notes
//  ============
//  The deterministic engine (`CascadeEngine`) is the single source of truth for
//  game rules. Game Center is used purely as a transport + matchmaking layer:
//  the *entire* match record shipped in `GKTurnBasedMatch.matchData` is a small
//  JSON envelope containing the immutable `GameConfig` the match was created
//  with plus the ordered list of every `Move` played so far. Each device
//  rebuilds the authoritative `GameState` locally by replaying that move list
//  through the engine. Because the engine is deterministic, both players always
//  arrive at the identical state, and the payload stays tiny regardless of how
//  large `GameState` grows.
//
//  Player-index convention: engine player index == index of the participant in
//  `GKTurnBasedMatch.participants`. Game Center guarantees the participant
//  array order is identical for every participant in a match, so this mapping
//  is stable across devices.
//
//  Concurrency: the class is `@MainActor` (it drives SwiftUI and presents
//  UIKit view controllers). GameKit delegate/listener protocols declare their
//  requirements nonisolated, so every conformance method in the extensions
//  below is written `nonisolated` and immediately hops back onto the main
//  actor with `Task { @MainActor in … }`. This pattern compiles cleanly under
//  Swift 5.10's default concurrency checking and is used consistently for all
//  GameKit callbacks in this file.
//

import GameKit
import SwiftUI
import UIKit
import CascadeEngine

// MARK: - Match envelope (the wire format)

/// The complete, authoritative record of one match, encoded as JSON and stored
/// in `GKTurnBasedMatch.matchData`.
///
/// `config` is written once when the match is created and never changes;
/// `moves` grows by exactly one entry per turn. The current `GameState` is
/// *never* serialized — it is always reconstructed by replaying `moves`
/// through the engine (see `MatchManager.rebuildState(from:)`), which keeps
/// the two players' states bit-identical and the payload small.
struct MatchEnvelope: Codable, Equatable, Sendable {
    /// The engine configuration the match was created with.
    var config: GameConfig
    /// Every move played so far, in play order.
    var moves: [Move]
}

// MARK: - Errors

/// Errors thrown by `MatchManager` for conditions GameKit itself does not
/// surface (GameKit's own errors are re-thrown untouched from the async APIs).
enum MatchError: LocalizedError {
    /// The local player has not (yet) authenticated with Game Center.
    case notAuthenticated
    /// No key window / root view controller was available to present UI on.
    case noRootViewController
    /// An operation that requires a loaded match was called without one.
    case noActiveMatch
    /// A move was submitted when it is not the local player's turn.
    case notLocalTurn
    /// Only 2-player matches are supported at the moment.
    case unsupportedPlayerCount

    var errorDescription: String? {
        switch self {
        case .notAuthenticated:       return "You are not signed in to Game Center."
        case .noRootViewController:   return "Unable to present Game Center UI."
        case .noActiveMatch:          return "No active match is loaded."
        case .notLocalTurn:           return "It is not your turn."
        case .unsupportedPlayerCount: return "Only 2-player matches are supported."
        }
    }
}

// MARK: - MatchManager

/// Singleton that owns all Game Center turn-based state for the app.
///
/// Observed by SwiftUI (`@Observable`): views can read `isAuthenticated`,
/// `matchState`, `isLocalTurn`, etc. directly and re-render when they change.
///
/// Typical flow:
///  1. `authenticate()` early in app launch (e.g. from the root view's task).
///  2. `findMatch(config:)` to present the Game Center matchmaker.
///  3. When a match is found (matchmaker delegate) or a turn event arrives
///     (`GKLocalPlayerListener`), `load(match:)` decodes the envelope and
///     rebuilds `matchState`.
///  4. The game view submits local moves via `submitMove(_:)`, which validates
///     against the engine, appends to the envelope, and hands the turn over
///     (or ends the match when the engine reports game over).
@MainActor
@Observable
final class MatchManager: NSObject {

    /// Shared app-wide instance. All Game Center state flows through this.
    static let shared = MatchManager()

    // MARK: Observable state (read by SwiftUI)

    /// Whether the local player is currently authenticated with Game Center.
    private(set) var isAuthenticated = false

    /// The Game Center match currently loaded into the UI, if any.
    private(set) var currentMatch: GKTurnBasedMatch?

    /// The engine state for `currentMatch`, rebuilt by replaying the
    /// envelope's move history. `nil` when no match is loaded *or* when the
    /// stored match data failed to decode/replay (corrupted data) — in the
    /// latter case `currentMatch` is non-nil, which the UI can treat as an
    /// unrecoverable-match condition.
    private(set) var matchState: GameState?

    /// The local participant's index in `currentMatch.participants`, which by
    /// convention is also the local player's engine player index. `nil` when
    /// no match is loaded or the local player is not a participant.
    private(set) var localPlayerIndex: Int?

    // MARK: Non-observable internals

    /// The decoded envelope for `currentMatch`. Kept alongside `matchState`
    /// so `submitMove(_:)` can append without re-decoding `matchData`.
    @ObservationIgnored private var currentEnvelope: MatchEnvelope?

    /// The config passed to the most recent `findMatch(config:)` call. Used
    /// to seed the envelope when Game Center hands us a brand-new match
    /// (whose `matchData` is empty).
    @ObservationIgnored private var pendingConfig: GameConfig?

    /// Guards against registering `self` as a `GKLocalPlayerListener` more
    /// than once (GameKit does not de-duplicate listener registrations).
    @ObservationIgnored private var isListenerRegistered = false

    private override init() {
        super.init()
    }

    // MARK: Derived state

    /// `true` when a playable match is loaded, the game is not over, and the
    /// engine says it is the local player's turn.
    ///
    /// Derived purely from engine state (`matchState.current`) and the
    /// participant-order convention; GameKit's `currentParticipant` should
    /// always agree because we advance both in lockstep in `submitMove(_:)`.
    var isLocalTurn: Bool {
        guard let state = matchState, let localIndex = localPlayerIndex else { return false }
        return !state.gameOver && state.current == localIndex
    }

    // MARK: State rebuilding

    /// Reconstructs a `GameState` by creating a fresh state from the
    /// envelope's config and replaying every recorded move in order.
    ///
    /// - Returns: the resulting state, or `nil` if any move fails to apply —
    ///   which means the stored match data is corrupted (or was produced by an
    ///   incompatible engine version) and the match cannot be trusted.
    nonisolated static func rebuildState(from envelope: MatchEnvelope) -> GameState? {
        var state = GameState(config: envelope.config)
        for move in envelope.moves {
            guard (try? state.applyMove(move)) != nil else { return nil }
        }
        return state
    }

    // MARK: Authentication

    /// Starts the standard Game Center authentication flow.
    ///
    /// GameKit invokes the handler at least once: with a view controller when
    /// the player needs to sign in (we present it), with an error on failure,
    /// or with neither on success. The handler can also fire again later
    /// (e.g. the player signs out in Settings), so `isAuthenticated` always
    /// mirrors `GKLocalPlayer.local.isAuthenticated`.
    ///
    /// On success, registers `self` for `GKLocalPlayerListener` callbacks so
    /// turn events and match-ended events arrive even when the app was
    /// launched from a Game Center notification.
    func authenticate() {
        // Deliberately a plain (nonisolated) closure: GameKit's
        // `authenticateHandler` is not actor-isolated, so we hop to the main
        // actor explicitly inside.
        GKLocalPlayer.local.authenticateHandler = { [weak self] viewController, error in
            Task { @MainActor in
                guard let self else { return }

                if let viewController {
                    // Game Center needs the player to sign in — present its UI.
                    self.rootViewController?.present(viewController, animated: true)
                    return
                }

                if error != nil {
                    // Authentication failed or was declined. Leave the error
                    // handling policy to the UI; just reflect the state.
                    self.isAuthenticated = false
                    return
                }

                self.isAuthenticated = GKLocalPlayer.local.isAuthenticated
                if self.isAuthenticated, !self.isListenerRegistered {
                    GKLocalPlayer.local.register(self)
                    self.isListenerRegistered = true
                }
            }
        }
    }

    // MARK: Matchmaking

    /// Presents the system turn-based matchmaker for a new 2-player match.
    ///
    /// The `config` is remembered so that when Game Center returns a freshly
    /// created match (empty `matchData`), `load(match:)` can seed the envelope
    /// with it. The result of matchmaking arrives asynchronously through the
    /// `GKTurnBasedMatchmakerViewControllerDelegate` conformance below.
    ///
    /// - Throws: `MatchError.notAuthenticated`, `.unsupportedPlayerCount`, or
    ///   `.noRootViewController`.
    func findMatch(config: GameConfig) async throws {
        guard isAuthenticated else { throw MatchError.notAuthenticated }
        guard config.players == 2 else { throw MatchError.unsupportedPlayerCount }
        guard let root = rootViewController else { throw MatchError.noRootViewController }

        pendingConfig = config

        let request = GKMatchRequest()
        request.minPlayers = 2
        request.maxPlayers = 2
        request.defaultNumberOfPlayers = 2

        let matchmaker = GKTurnBasedMatchmakerViewController(matchRequest: request)
        matchmaker.turnBasedMatchmakerDelegate = self
        root.present(matchmaker, animated: true)
    }

    // MARK: Loading a match

    /// Adopts `match` as the current match: decodes (or seeds) the envelope,
    /// rebuilds the engine state, and works out which participant we are.
    ///
    /// Called from the matchmaker delegate (`didFind`), from turn-event and
    /// match-ended listener callbacks, and safe to call repeatedly with the
    /// same match (it fully re-derives all state each time).
    private func load(match: GKTurnBasedMatch) {
        currentMatch = match

        // Decode the envelope. Empty/missing matchData means Game Center just
        // created this match and no one has taken a turn yet — seed a fresh
        // envelope from the config we asked to find a match with.
        let envelope: MatchEnvelope?
        if let data = match.matchData, !data.isEmpty {
            envelope = try? JSONDecoder().decode(MatchEnvelope.self, from: data)
        } else {
            envelope = MatchEnvelope(config: pendingConfig ?? GameConfig(), moves: [])
        }

        currentEnvelope = envelope
        // nil envelope (undecodable data) or a failed replay both surface as
        // matchState == nil with currentMatch != nil: corrupted match.
        matchState = envelope.flatMap { Self.rebuildState(from: $0) }

        // Participant order == engine player order. Compare by gamePlayerID
        // rather than object identity — GameKit may hand back distinct
        // GKPlayer instances for the same player.
        let localID = GKLocalPlayer.local.gamePlayerID
        localPlayerIndex = match.participants.firstIndex { $0.player?.gamePlayerID == localID }
    }

    // MARK: Submitting a move

    /// Validates and submits one local move.
    ///
    /// The move is first applied to a *copy* of the current state so an
    /// engine-rejected (illegal) move throws before anything is sent to Game
    /// Center. On success the move is appended to the envelope and either:
    ///  - the match is ended (`endMatchInTurn`) with per-participant outcomes
    ///    when the engine reports `gameOver`, or
    ///  - the turn is passed to the next active participant (`endTurn`).
    ///
    /// Local observable state (`matchState`, `currentEnvelope`) is only
    /// updated after Game Center accepts the upload, so a network failure
    /// leaves the UI consistent with the server.
    ///
    /// - Throws: `MatchError.noActiveMatch` / `.notLocalTurn`, any engine
    ///   error from `applyMove`, encoding errors, or GameKit errors.
    func submitMove(_ move: Move) async throws {
        guard let match = currentMatch,
              var envelope = currentEnvelope,
              var state = matchState,
              let localIndex = localPlayerIndex
        else { throw MatchError.noActiveMatch }
        guard isLocalTurn else { throw MatchError.notLocalTurn }

        // Engine validation: throws (and we bail) on an illegal move.
        // The ResolutionTrace is not needed here; the game view replays it
        // for animation from its own applyMove call if desired.
        _ = try state.applyMove(move)

        envelope.moves.append(move)
        let data = try JSONEncoder().encode(envelope)

        if state.gameOver {
            // Record outcomes for every participant before ending the match —
            // GameKit requires all outcomes to be set by endMatchInTurn time.
            for (index, participant) in match.participants.enumerated() {
                if let winner = state.winner {
                    participant.matchOutcome = (index == winner) ? .won : .lost
                } else {
                    participant.matchOutcome = .tied
                }
            }
            try await match.endMatchInTurn(withMatch: data)
        } else {
            let next = nextParticipants(after: localIndex, in: match)
            try await match.endTurn(
                withNextParticipants: next,
                turnTimeout: GKTurnTimeoutDefault,
                match: data
            )
        }

        // Server accepted the turn — commit locally.
        currentEnvelope = envelope
        matchState = state
    }

    /// The participant(s) the turn should pass to after `localIndex`.
    ///
    /// Walks the participant array in seating order starting just past the
    /// local player, skipping anyone who is finished (`status == .done`) or
    /// has quit (`matchOutcome == .quit`). Note `GKTurnBasedParticipant.Status`
    /// has no `.quit` case — a quitter shows up as `.done` with a `.quit`
    /// outcome, so both are checked. For 2-player matches this is simply "the
    /// other player" unless they have already left.
    ///
    /// Falls back to the naive next seat if everyone else is gone, since
    /// `endTurn` requires a non-empty next-participants array.
    private func nextParticipants(after localIndex: Int, in match: GKTurnBasedMatch) -> [GKTurnBasedParticipant] {
        let participants = match.participants
        let count = participants.count
        guard count > 1 else { return participants }

        for offset in 1..<count {
            let candidate = participants[(localIndex + offset) % count]
            let hasLeft = candidate.status == .done || candidate.matchOutcome == .quit
            if !hasLeft { return [candidate] }
        }
        // Everyone else has left; hand GameKit the next seat anyway.
        return [participants[(localIndex + 1) % count]]
    }

    // MARK: Forfeiting

    /// Resigns the local player from the current match.
    ///
    /// GameKit distinguishes quitting during your own turn (which must also
    /// hand the turn to someone) from quitting while waiting, so both paths
    /// are handled. The remaining player receives a turn/match event and can
    /// claim the win from their side.
    ///
    /// - Throws: `MatchError.noActiveMatch` or GameKit errors.
    func forfeit() async throws {
        guard let match = currentMatch else { throw MatchError.noActiveMatch }

        if isLocalTurn, let localIndex = localPlayerIndex {
            let next = nextParticipants(after: localIndex, in: match)
            try await match.participantQuitInTurn(
                with: .quit,
                nextParticipants: next,
                turnTimeout: GKTurnTimeoutDefault,
                match: match.matchData ?? Data()
            )
        } else {
            try await match.participantQuitOutOfTurn(with: .quit)
        }
    }

    // MARK: UIKit presentation plumbing

    /// The view controller Game Center UI is presented on: the root view
    /// controller of the key window of the first foreground-active window
    /// scene (falling back to any connected window scene).
    private var rootViewController: UIViewController? {
        let windowScenes = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
        let scene = windowScenes.first { $0.activationState == .foregroundActive }
            ?? windowScenes.first
        return scene?.keyWindow?.rootViewController
    }
}

// MARK: - GKTurnBasedMatchmakerViewControllerDelegate

/// Matchmaker UI callbacks. GameKit invokes these on the main thread, but the
/// protocol requirements are nonisolated, so each method hops onto the main
/// actor explicitly (see the concurrency note at the top of the file).
extension MatchManager: GKTurnBasedMatchmakerViewControllerDelegate {

    /// The player dismissed the matchmaker without choosing a match.
    nonisolated func turnBasedMatchmakerViewControllerWasCancelled(
        _ viewController: GKTurnBasedMatchmakerViewController
    ) {
        Task { @MainActor in
            viewController.dismiss(animated: true)
        }
    }

    /// Matchmaking failed (network error, Game Center restriction, …).
    nonisolated func turnBasedMatchmakerViewController(
        _ viewController: GKTurnBasedMatchmakerViewController,
        didFailWithError error: Error
    ) {
        Task { @MainActor in
            viewController.dismiss(animated: true)
        }
    }

    /// The player selected (or Game Center created) a match.
    ///
    /// Note: this delegate method has been deprecated since iOS 9 in favor of
    /// `player(_:receivedTurnEventFor:didBecomeActive:)`, but GameKit still
    /// calls it when implemented and it remains the most direct hook for
    /// "the user just picked this match in the matchmaker UI". The listener
    /// path below covers the modern flow as well; both funnel into
    /// `load(match:)`, which is idempotent.
    nonisolated func turnBasedMatchmakerViewController(
        _ viewController: GKTurnBasedMatchmakerViewController,
        didFind match: GKTurnBasedMatch
    ) {
        Task { @MainActor in
            viewController.dismiss(animated: true)
            self.load(match: match)
        }
    }
}

// MARK: - GKLocalPlayerListener (turn-based events)

/// Turn-based event callbacks, registered in `authenticate()` via
/// `GKLocalPlayer.local.register(self)`. `GKLocalPlayerListener` aggregates
/// several listener protocols; only the `GKTurnBasedEventListener`
/// requirements we care about are implemented — the rest have default
/// (optional) status and can be added as features grow.
extension MatchManager: GKLocalPlayerListener {

    /// A turn event arrived: the opponent moved, a match was created, the
    /// player accepted an invite, or the player tapped a Game Center
    /// notification (`didBecomeActive == true`). In every case the freshest
    /// truth is the match object itself, so reload it wholesale.
    nonisolated func player(
        _ player: GKPlayer,
        receivedTurnEventFor match: GKTurnBasedMatch,
        didBecomeActive: Bool
    ) {
        Task { @MainActor in
            self.load(match: match)
        }
    }

    /// The match ended (opponent's winning move, forfeit, expiration).
    /// Reload so `matchState.gameOver` / `winner` and participant outcomes
    /// are reflected in the UI.
    nonisolated func player(_ player: GKPlayer, matchEnded match: GKTurnBasedMatch) {
        Task { @MainActor in
            self.load(match: match)
        }
    }
}
