import ChimeKit
import InvasionRules
import SwiftUI

/// Os sons da partida, tocados quando os números dela mudam.
struct InvasionSounds: View, Equatable {
    struct Values: Equatable {
        var score, lives, wave, shots, bugs: Int
        var hasFirefly, isOver: Bool

        init(_ state: InvasionState) {
            score = state.score
            lives = state.lives
            wave = state.wave
            shots = state.shots.count
            bugs = state.bugs.count
            hasFirefly = state.firefly != nil
            isOver = state.isOver
        }
    }

    let chimes: Chimes
    let values: Values

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        Color.clear.onChange(of: values) { old, new in
            guard new.score >= old.score else { return }
            if new.shots > old.shots { chimes.play(.wood, note: 76, volume: 0.08) }
            if new.bugs < old.bugs { chimes.play(.pluck, note: pentatonic(new.bugs % 8), volume: 0.18) }
            if old.hasFirefly, !new.hasFirefly, new.score > old.score { chimes.play(.bell, note: 88, volume: 0.25) }
            if new.lives < old.lives { chimes.play(.low, note: 45, volume: 0.4) }
            if new.wave > old.wave, old.wave > 0 { chimes.play(.bell, note: 74, volume: 0.2) }
            if new.isOver, !old.isOver { chimes.play(.low, note: 40, volume: 0.4) }
        }
    }
}
