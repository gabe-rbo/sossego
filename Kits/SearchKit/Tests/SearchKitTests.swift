import SearchKit
import SuiteCore
import Testing

/// Tirar de 1 a 3 palitos de uma de duas pilhas; quem não tem o que tirar perde. Pequeno o bastante para resolver
/// por força bruta.
private struct Sticks: SearchPosition {
    var a: Int
    var b: Int

    struct Move: Equatable { let fromA: Bool, count: Int }

    var key: UInt64 { mixKey(mixKey(1, UInt64(a)), UInt64(b)) }
    var reversiblePlies: Int { 0 }
    var isDrawnByCount: Bool { false }
    var mustPlayNoisy: Bool { false }
    var evaluation: Int { 0 }
    var scoreWithoutMoves: Int { -SearchScore.win }
    static var historySize: Int { 8 }
    func isQuiet(_ move: Move) -> Bool { true }
    func historyIndex(_ move: Move) -> Int { (move.fromA ? 4 : 0) + move.count }

    func generateMoves(into moves: inout [Move], noisyOnly: Bool) {
        guard !noisyOnly else { return }
        for count in 1...3 {
            if count <= a { moves.append(Move(fromA: true, count: count)) }
            if count <= b { moves.append(Move(fromA: false, count: count)) }
        }
    }

    func applying(_ move: Move) -> Sticks {
        Sticks(a: move.fromA ? a - move.count : a, b: move.fromA ? b : b - move.count)
    }

    /// Meios-lances até o fim com os dois jogando o melhor, positivo se quem tem a vez vence.
    func solved(_ memo: inout [[Int?]]) -> Int {
        if let known = memo[a][b] { return known }
        var moves: [Move] = []
        generateMoves(into: &moves, noisyOnly: false)
        let replies = moves.map { applying($0).solved(&memo) }
        let result = if let win = replies.filter({ $0 <= 0 }).max() {
            1 - win
        } else if let loss = replies.max() {
            -(loss + 1)
        } else { 0 }
        memo[a][b] = result
        return result
    }
}

@Suite struct AlphaBetaTests {
    @Test func agreesWithBruteForce() throws {
        var memo = [[Int?]](repeating: Array(repeating: nil, count: 9), count: 9)
        for a in 0...8 {
            for b in 0...8 where a + b > 1 {
                let position = Sticks(a: a, b: b)
                let isWin = position.solved(&memo) > 0
                let search = AlphaBeta<Sticks>(limits: SearchLimits(depth: 20))
                let result = try search.run(from: position)
                let score = try #require(result.candidates.first?.score)
                #expect((score > SearchScore.decisive) == isWin, "\(a) e \(b)")
                #expect((score < -SearchScore.decisive) == !isWin, "\(a) e \(b)")
            }
        }
    }

    @Test func marginGivesEveryMoveItsOwnScore() throws {
        // A busca para ao provar uma vitória, então as outras jogadas podem ficar sem veredito, nunca com o errado.
        for (a, b) in [(5, 4), (4, 4), (7, 3), (8, 6)] {
            let position = Sticks(a: a, b: b)
            let result = try AlphaBeta<Sticks>(limits: SearchLimits(depth: 20)).run(from: position, margin: 60_000)
            var memo = [[Int?]](repeating: Array(repeating: nil, count: 9), count: 9)
            let isLost = position.solved(&memo) <= 0
            for candidate in result.candidates {
                let replyWins = position.applying(candidate.move).solved(&memo) > 0
                let score = try #require(candidate.score)
                #expect(abs(score) < SearchScore.decisive || (score < 0) == replyWins)
                if isLost { #expect(score < -SearchScore.decisive) }
            }
        }
    }

    @Test func neverTradesAWinForVariety() throws {
        let result = try AlphaBeta<Sticks>(limits: SearchLimits(depth: 20)).run(from: Sticks(a: 3, b: 0), margin: 500)
        for seed in 0..<50 as Range<UInt64> {
            var random = SeededGenerator(seed: seed)
            #expect(result.pick(margin: 500, random: &random) == Sticks.Move(fromA: true, count: 3))
        }
    }

    /// A vez muda um bit só, então trocar a vez e uma peça ao mesmo tempo não pode dar a mesma chave.
    @Test func keysTellTurnAndPiecesApart() {
        var keys: Set<UInt64> = []
        for turn in 0..<4 as Range<UInt64> {
            for pieces in 0..<4096 as Range<UInt64> { keys.insert(mixKey(mixKey(turn, pieces), 0)) }
        }
        #expect(keys.count == 4 * 4096)
    }
}
