import CoroaRules
import Foundation
import Observation
import SuiteCore
import SuiteUI

/// Leva o grupo pelo mapa: tecla segurada ou caminho até onde se clicou. Parado, não faz nada.
@MainActor @Observable
final class Walker {
    /// Duração de um passo.
    static let pace = 0.15

    /// O passo que está sendo desenhado.
    private(set) var startedAt: Date?
    /// Onde estão o líder e quem vem atrás, antes e depois do passo.
    private(set) var from: [GridPoint] = []
    private(set) var trail: [GridPoint] = []
    private(set) var stride = 0

    @ObservationIgnored private var held: [GridDirection] = []
    @ObservationIgnored private var path: [GridDirection] = []
    @ObservationIgnored private var interactsAtEnd = false
    @ObservationIgnored private var task: Task<Void, Never>?

    var isWalking: Bool { startedAt != nil }

    func press(_ direction: GridDirection, _ session: GameSession<CoroaRules>) {
        path = []
        held.removeAll { $0 == direction }
        held.append(direction)
        run(session)
    }

    func release(_ direction: GridDirection) { held.removeAll { $0 == direction } }

    /// Vai até uma casa e, se há alguma coisa nela, interage ao chegar.
    func go(to goal: GridPoint, _ session: GameSession<CoroaRules>) {
        guard let state = session.state, state.scene == .field else { return }
        if goal == state.spot.point {
            session.play(.interact)
            return
        }
        guard let route = state.route(to: goal) else { return }
        path = route
        interactsAtEnd = state.isBlocked(goal)
        run(session)
    }

    func stop() {
        held = []
        path = []
    }

    /// O grupo apareceu em outro lugar: todos juntos.
    func reset(at point: GridPoint) {
        path = []
        trail = Array(repeating: point, count: 4)
        from = trail
        startedAt = nil
    }

    private func run(_ session: GameSession<CoroaRules>) {
        guard task == nil else { return }
        task = Task { [weak self] in
            await self?.walk(session)
            self?.task = nil
        }
    }

    private func walk(_ session: GameSession<CoroaRules>) async {
        var clock = Date()
        while let direction = held.last ?? path.first, let before = session.state, before.scene == .field {
            guard session.acceptsInput else {
                // O mapa novo ainda está sendo guardado.
                try? await Task.sleep(for: .milliseconds(20))
                clock = Date()
                continue
            }
            if held.isEmpty {
                path.removeFirst()
                if path.isEmpty, interactsAtEnd {
                    if before.facing != direction { session.play(.walk(direction)) }
                    session.play(.interact)
                    break
                }
            }
            session.play(.walk(direction))
            guard let after = session.state else { break }
            if after.spot.place != before.spot.place {
                reset(at: after.spot.point)
                clock = Date()
            } else if after.spot.point != before.spot.point {
                if trail.first != before.spot.point { reset(at: before.spot.point) }
                from = trail
                trail = [after.spot.point] + trail.dropLast()
                stride += 1
                // O passo começa quando o anterior deveria ter acabado, para o andar não engasgar.
                clock = max(clock, Date().addingTimeInterval(-0.03))
                startedAt = clock
                clock = clock.addingTimeInterval(Self.pace)
                try? await Task.sleep(for: .seconds(max(0, clock.timeIntervalSinceNow)))
            } else {
                path = []
                startedAt = nil
                try? await Task.sleep(for: .milliseconds(50))
                clock = Date()
            }
        }
        startedAt = nil
        from = trail
        if session.state?.scene != .field { stop() }
    }
}
