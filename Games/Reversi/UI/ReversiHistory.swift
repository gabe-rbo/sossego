import ReversiRules
import SuiteCore

/// Uma vez na partida. `point` é `nil` quando a pessoa daquela cor não tinha onde jogar.
struct ReversiTurn {
    let color: ReversiColor
    let point: GridPoint?

    var text: String { point?.reversiName ?? "passa" }
}

/// Refaz a partida pelas regras para saber quem jogou e quem passou a vez.
func reversiTurns(_ match: Match<ReversiRules>?) -> [ReversiTurn] {
    guard let match else { return [] }
    var state = match.initialState
    var turns = state.passed.map { [ReversiTurn(color: $0, point: nil)] } ?? []
    for entry in match.entries.prefix(match.cursor) {
        let color = state.position.colorToMove
        guard let next = ReversiRules.applying(entry.move, to: state) else { break }
        state = next
        turns.append(ReversiTurn(color: color, point: entry.move))
        if let passed = state.passed { turns.append(ReversiTurn(color: passed, point: nil)) }
    }
    return turns
}
