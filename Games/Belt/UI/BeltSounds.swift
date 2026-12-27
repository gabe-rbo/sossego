import ChimeKit
import BeltRules
import SwiftUI

/// Os sons da partida, tocados quando os números dela mudam.
struct BeltSounds: View, Equatable {
    struct Values: Equatable {
        var score, lives, wave, shots: Int

        init(_ state: BeltState) {
            score = state.score
            lives = state.lives
            wave = state.wave
            shots = state.shots.count
        }
    }

    let chimes: Chimes
    let values: Values

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        Color.clear.onChange(of: values) { old, new in
            guard new.score >= old.score else { return }
            if new.shots > old.shots { chimes.play(.wood, note: 74, volume: 0.08) }
            if new.score > old.score { chimes.play(.low, note: 55, volume: 0.25) }
            if new.lives < old.lives { chimes.play(.low, note: 41, volume: 0.4) }
            if new.lives > old.lives { chimes.play(.bell, note: 81, volume: 0.25) }
            if new.wave > old.wave, old.wave > 0 { chimes.play(.bell, note: 72, volume: 0.2) }
        }
    }
}
