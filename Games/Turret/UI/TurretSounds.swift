import ChimeKit
import TurretRules
import SwiftUI

/// Os sons da partida, tocados quando os números dela mudam.
struct TurretSounds: View, Equatable {
    struct Values: Equatable {
        var score, count, courses: Int
        var isOver: Bool

        init(_ state: TurretState) {
            score = state.score
            count = state.count
            courses = state.courses
            isOver = state.isOver
        }
    }

    let chimes: Chimes
    let values: Values

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        Color.clear.onChange(of: values) { old, new in
            guard new.score >= old.score, new.count >= old.count else { return }
            if new.courses > old.courses {
                chimes.play(.bell, note: pentatonic(new.courses % 8 + 3), volume: 0.25)
            } else if new.count > old.count {
                chimes.play(.wood, note: 55, volume: 0.3)
            }
            if new.isOver, !old.isOver { chimes.play(.low, note: 41, volume: 0.4) }
        }
    }
}
