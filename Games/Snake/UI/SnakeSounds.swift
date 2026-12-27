import ChimeKit
import SnakeRules
import SwiftUI

/// Os sons da partida, tocados quando os números dela mudam.
struct SnakeSounds: View, Equatable {
    struct Values: Equatable {
        var score, eaten: Int
        var end: SnakeState.End?

        init(_ state: SnakeState) {
            score = state.score
            eaten = state.eaten
            end = state.end
        }
    }

    let chimes: Chimes
    let values: Values

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        Color.clear.onChange(of: values) { old, new in
            // Partida nova: os pontos só voltam atrás aí.
            guard new.score >= old.score else { return }
            if new.eaten > old.eaten {
                chimes.play(.pluck, note: pentatonic(new.eaten % 10), volume: 0.2)
            } else if new.score > old.score {
                chimes.play(.bell, note: 83, volume: 0.2)
            }
            if old.end == nil, new.end != nil {
                chimes.play(new.end == .filled ? .bell : .low, note: new.end == .filled ? 74 : 47, volume: 0.35)
            }
        }
    }
}
