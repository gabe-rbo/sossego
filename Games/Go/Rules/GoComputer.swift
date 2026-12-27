import Dispatch
import SuiteCore

/// O que cada nível faz no go.
struct GoSkill {
    /// Partidas simuladas em cada árvore, no tabuleiro 9x9. Nos maiores são um pouco menos, porque demoram mais.
    var playouts: Int
    /// Árvores independentes, em paralelo, que votam na jogada.
    var trees = 1
    /// Usa o palpite aprendido para escolher o que examinar.
    var usesGuess = true
    /// Segue `GoOpening` nas primeiras jogadas dos tabuleiros grandes.
    var playsOpening = true
    /// Em cada cem jogadas, quantas saem sem pensar, só do que parece natural.
    var slips = 0

    static func of(_ level: ComputerLevel) -> GoSkill {
        switch level {
        case .iniciante: GoSkill(playouts: 40, usesGuess: false, slips: 35)
        case .casual: GoSkill(playouts: 30, slips: 30)
        case .intermediario: GoSkill(playouts: 150, slips: 8)
        case .forte: GoSkill(playouts: 1500)
        case .mestre: GoSkill(playouts: 8000, trees: 4)
        }
    }

    func playouts(side: Int) -> Int { side == 9 ? playouts : side == 13 ? playouts * 3 / 4 : playouts / 2 }
}

/// Adversário do go.
public struct GoComputer: ComputerPlayer {
    public typealias Rules = GoRules

    public let level: ComputerLevel
    var skill: GoSkill
    let policy: GoPolicy

    public init(level: ComputerLevel) { self.init(level: level, policy: .trained) }

    init(level: ComputerLevel, policy: GoPolicy) {
        self.level = level
        self.policy = policy
        skill = .of(level)
    }

    public func chooseMove(from state: GoState, seat: Seat, random: inout SeededGenerator) throws -> GoRules.Move {
        try Task.checkCancellation()
        guard state.phase == .playing else { return .accept }
        // Se o outro passou e nada mais está em disputa, basta passar também quando a contagem me dá a vitória.
        if state.passed == state.turn.opposite, wins(state) { return .pass }

        if random.int(below: 100) < skill.slips, let slip = slip(state, &random) { return .play(slip) }

        if skill.usesGuess, skill.playsOpening, let point = GoOpening.move(state, &random) { return .play(point) }

        let sum = try search(state, turn: state.turn, playouts: skill.playouts(side: state.board.side), &random)
        guard let best = sum.moves.max(by: { $0.visits < $1.visits }), best.move != nil else { return .pass }
        // Tudo decidido e nada a perder se o outro jogar primeiro: não adianta encher o próprio território.
        if sum.isSettled {
            let ifPassed = try search(state, turn: state.turn.opposite, playouts: max(200, skill.playouts / 4), &random)
            if ifPassed.isSettled, ifPassed.keepsOwners(of: sum) { return .pass }
        }
        if best.value < 0.05, best.visits > 200, state.moveCount > state.board.side * state.board.side / 4 { return .resign }
        // No começo, qualquer uma das jogadas quase tão boas serve, para as partidas não se repetirem.
        if state.moveCount < 6 {
            let close = sum.moves.filter { $0.visits * 10 >= best.visits * 7 && $0.move != nil }
            if let choice = random.element(of: close) { return .play(choice.move!) }
        }
        return .play(best.move!)
    }

    /// A partida já está resolvida, e a contagem dá a vitória a quem joga agora.
    private func wins(_ state: GoState) -> Bool {
        let ownership = GoJudge.ownership(of: state.board)
        guard ownership.count(where: { abs($0) > 0.6 }) * 10 > ownership.count * 9 else { return false }
        let owners = state.board.removing(GoJudge.deadStones(on: state.board, ownership)).owners()
        let mine = owners.count { $0 == state.turn } * 2 + (state.turn == .white ? state.komi : 0)
        let theirs = owners.count { $0 == state.turn.opposite } * 2 + (state.turn == .black ? state.komi : 0)
        return mine > theirs
    }

    private func start(_ state: GoState, turn: GoColor) -> GoSim {
        let sim = GoSim(side: state.board.side)
        sim.load(state.board, turn: turn)
        if turn == state.turn { sim.setLast(state.lastMove) }
        return sim
    }

    /// Uma jogada que parece natural, sem olhar as consequências.
    private func slip(_ state: GoState, _ random: inout SeededGenerator) -> GridPoint? {
        let sim = start(state, turn: state.turn)
        var pick = Float(random.int(below: 1 << 20)) / Float(1 << 20)
        for (move, chance) in policy.candidates(sim) {
            pick -= chance
            if pick <= 0 { return state.canPlay(at: sim.point(move)) ? sim.point(move) : nil }
        }
        return nil
    }

    private struct Summary {
        /// Sem casa é passar.
        var moves: [(move: GridPoint?, visits: Float, value: Float)] = []
        var ownership: [Float] = []

        /// Todo ponto acaba quase sempre com o mesmo dono.
        var isSettled: Bool { ownership.allSatisfy { abs($0) > 0.7 } }
        func keepsOwners(of other: Summary) -> Bool { zip(ownership, other.ownership).allSatisfy { $0 * $1 > 0 } }
    }

    private func search(_ state: GoState, turn: GoColor, playouts: Int, _ random: inout SeededGenerator) throws -> Summary {
        let guess = skill.usesGuess ? policy : GoPolicy.blank
        let trees = (0..<skill.trees).map { _ in
            let search = GoSearch(
                root: start(state, turn: turn), komi: state.komi, settings: .init(playouts: playouts), policy: guess,
                seed: random.next())
            // A repetição de posições só existe na história da partida, que a busca não vê.
            if turn == state.turn { search.restrictRoot { state.canPlay(at: search.root.point($0)) } }
            return search
        }
        // Num Mac ocupado, joga com o que já simulou em vez de deixar a pessoa esperando.
        let deadline = ContinuousClock.now + .seconds(3)
        withUnsafeCurrentTask { task in
            nonisolated(unsafe) let (task, trees) = (task, trees)
            DispatchQueue.concurrentPerform(iterations: trees.count) { index in
                trees[index].run { task?.isCancelled ?? false || .now > deadline }
            }
        }
        try Task.checkCancellation()
        var summary = Summary()
        var totals: [Int: (visits: Float, value: Float)] = [:]
        for tree in trees {
            for (move, visits, value) in tree.results {
                let old = totals[move] ?? (0, 0)
                totals[move] = (old.visits + visits, old.value + visits * value)
            }
        }
        let sim = trees[0].root
        summary.moves = totals.sorted { $0.key < $1.key }.map { move, sum in
            (move == 0 ? nil : sim.point(move), sum.visits, sum.visits > 0 ? sum.value / sum.visits : 0)
        }
        let rounds = Float(max(1, trees.reduce(0) { $0 + $1.rounds }))
        summary.ownership = state.board.size.points.map { point in
            trees.reduce(0) { $0 + $1.ownership[sim.index(point)] } / rounds
        }
        return summary
    }
}
