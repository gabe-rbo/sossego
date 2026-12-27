import ChimeKit
import BricksRules
import SwiftUI

/// Os sons da partida, tocados quando os números dela mudam.
struct BricksSounds: View, Equatable {
    struct Values: Equatable {
        var score, lives, level: Int
        var isBouncing: Bool
        var end: BricksState.End?

        init(_ state: BricksState) {
            score = state.score
            lives = state.lives
            level = state.level
            // Uma bola subindo rente à raquete acabou de ser rebatida.
            isBouncing = state.balls.contains {
                $0.direction.y < 0 && $0.position.y > BricksState.paddleTop - 0.7
            }
            end = state.end
        }
    }

    let chimes: Chimes
    let values: Values

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        Color.clear.onChange(of: values) { old, new in
            guard new.score >= old.score else { return }
            if new.isBouncing, !old.isBouncing { chimes.play(.wood, note: 67, volume: 0.25) }
            if new.score > old.score { chimes.play(.pluck, note: pentatonic(new.score / 10 % 10), volume: 0.15) }
            if new.level > old.level { chimes.play(.bell, note: 76, volume: 0.25) }
            if new.lives < old.lives { chimes.play(.low, note: 48, volume: 0.35) }
            if old.end == nil, new.end == .won { chimes.play(.bell, note: 84, volume: 0.3) }
        }
    }
}
