import BlastRules
import ChimeKit
import SuiteUI
import SwiftUI

/// Os sons da partida, tocados quando os números dela mudam, e o relógio acelerado para quem já caiu.
struct BlastEvents: View, Equatable {
    struct Values: Equatable {
        var bombs, burning, strength, alive, round: Int
        var isOut: Bool
        var winner: Int?

        init(_ state: BlastState) {
            bombs = state.bombs.count
            burning = state.flames.count { $0 == BlastRules.flameTicks }
            strength = state.tatus.indices.filter { state.isPerson($0) }.reduce(0) {
                let tatu = state.tatus[$1]
                return $0 + tatu.range + tatu.capacity + tatu.sandals + tatu.claws
                    + (tatu.kick ? 1 : 0) + (tatu.shell ? 1 : 0)
            }
            alive = state.alive.count
            round = state.round
            isOut = state.peopleAreOut && state.phase == .playing
            winner = state.roundWinner
        }
    }

    let session: RealtimeSession<BlastRules>
    let chimes: Chimes
    let values: Values

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        Color.clear
            // Sem ninguém de pé, a rodada passa depressa.
            .onChange(of: values.isOut, initial: true) { session.speed = values.isOut ? 4 : 1 }
            .onChange(of: values) { old, new in
                if new.round != old.round {
                    if new.winner != nil { chimes.play(.bell, note: 81, volume: 0.25) }
                    return
                }
                if new.burning > 0 { chimes.play(.low, note: 42, volume: 0.35) }
                if new.bombs > old.bombs { chimes.play(.wood, note: 57, volume: 0.25) }
                if new.strength > old.strength { chimes.play(.pluck, note: 78, volume: 0.2) }
                if new.alive < old.alive { chimes.play(.low, note: 35, volume: 0.4) }
            }
            // O fim da partida: vitória só se quem ganhou é uma pessoa.
            .onChange(of: session.status) { old, new in
                guard old == .playing, case .finished(let outcome) = new else { return }
                guard case .won(let seats) = outcome else { return chimes.play(.turn) }
                let people = session.run?.state.options.people ?? 1
                chimes.play(seats.contains { $0.index < people } ? .win : .loss)
            }
    }
}
