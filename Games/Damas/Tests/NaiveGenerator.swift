import DamasRules
import SuiteCore

/// Gerador de lances escrito do zero para conferir o do jogo: trabalha com um mapa de casas em linha e coluna, tira as
/// peças do tabuleiro só no fim e aplica a lei da maioria depois de listar tudo.
struct NaiveBoard {
    let rules: DamasRuleSet
    var pieces: [GridPoint: DamasPosition.Piece] = [:]
    let color: DamasColor

    struct Outcome: Hashable {
        let from: GridPoint
        let to: GridPoint
        let taken: Set<GridPoint>
        let endsAsKing: Bool
    }

    init(_ position: DamasPosition) {
        rules = position.rules
        color = position.sideToMove
        for square in 0..<position.geometry.count {
            pieces[position.geometry.point(of: square)] = position.piece(at: square)
        }
    }

    private func isInside(_ p: GridPoint) -> Bool {
        (0..<Int(rules.side)).contains(p.row) && (0..<Int(rules.side)).contains(p.column)
    }

    private var forward: Int { color == .white ? -1 : 1 }
    private var crownRow: Int { color == .white ? 0 : Int(rules.side) - 1 }

    func outcomes() -> Set<Outcome> {
        var captures: [Outcome] = [], steps: [Outcome] = []
        for (start, piece) in pieces where piece.color == color {
            var board = pieces
            board[start] = nil
            captures += jumps(board, start: start, at: start, taken: [], isKing: piece.isKing)
            for (dr, dc) in [(-1, -1), (-1, 1), (1, -1), (1, 1)] where piece.isKing || dr == forward {
                let reach = piece.isKing && rules.flyingKings ? Int(rules.side) : 1
                for distance in 1...reach {
                    let p = GridPoint(start.row + dr * distance, start.column + dc * distance)
                    guard isInside(p), pieces[p] == nil else { break }
                    steps.append(Outcome(from: start, to: p, taken: [], endsAsKing: piece.isKing || p.row == crownRow))
                }
            }
        }
        if rules.majorityCapture, let most = captures.map(\.taken.count).max() {
            captures.removeAll { $0.taken.count < most }
        }
        return Set(captures.isEmpty || !rules.mandatoryCapture ? captures + steps : captures)
    }

    private func jumps(
        _ board: [GridPoint: DamasPosition.Piece], start: GridPoint, at: GridPoint, taken: Set<GridPoint>, isKing: Bool
    ) -> [Outcome] {
        var results: [Outcome] = []
        var canGoOn = false
        for (dr, dc) in [(-1, -1), (-1, 1), (1, -1), (1, 1)] {
            if !isKing, !rules.menCaptureBackward, dr != forward { continue }
            let isFlying = isKing && rules.flyingKings
            let ray = (1...Int(rules.side)).map { GridPoint(at.row + dr * $0, at.column + dc * $0) }.filter(isInside)
            guard let hit = ray.firstIndex(where: { board[$0] != nil }), isFlying || hit == 0,
                  board[ray[hit]]?.color == color.opposite, !taken.contains(ray[hit]) else { continue }
            let beyond = ray[(hit + 1)...].prefix { board[$0] == nil }
            for landing in isFlying ? beyond : beyond.prefix(1) {
                canGoOn = true
                results += jumps(board, start: start, at: landing, taken: taken.union([ray[hit]]),
                                 isKing: isKing || rules.crownsMidCapture && landing.row == crownRow)
            }
        }
        if !canGoOn, !taken.isEmpty {
            results.append(Outcome(from: start, to: at, taken: taken, endsAsKing: isKing || at.row == crownRow))
        }
        return results
    }
}
