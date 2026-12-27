import ChimeKit
import PantryRules
import SwiftUI

/// Os sons da partida, tocados quando os números dela mudam.
struct PantrySounds: View, Equatable {
    struct Values: Equatable {
        var score, lives, level, crumbs, bells, home: Int
        var hasCheese, isOver: Bool

        init(_ state: PantryState) {
            score = state.score
            lives = state.lives
            level = state.level
            crumbs = state.crumbsLeft
            bells = state.bells.count
            home = state.cats.count { $0.waiting > 0 }
            hasCheese = state.cheese > 0
            isOver = state.isOver
        }
    }

    let chimes: Chimes
    let values: Values

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        Color.clear.onChange(of: values) { old, new in
            guard new.score >= old.score else { return }
            if new.level > old.level { return chimes.play(.bell, note: 76, volume: 0.25) }
            if new.crumbs < old.crumbs {
                chimes.play(.pluck, note: pentatonic(new.crumbs.isMultiple(of: 2) ? 5 : 7), volume: 0.07)
            }
            if new.bells < old.bells { chimes.play(.bell, note: 67, volume: 0.3) }
            if new.lives == old.lives, new.home > old.home { chimes.play(.bell, note: 81, volume: 0.25) }
            if old.hasCheese, !new.hasCheese, new.score >= old.score + 100 {
                chimes.play(.bell, note: 84, volume: 0.25)
            }
            if new.lives < old.lives { chimes.play(.low, note: 45, volume: 0.4) }
            if new.isOver, !old.isOver { chimes.play(.low, note: 38, volume: 0.4) }
        }
    }
}
