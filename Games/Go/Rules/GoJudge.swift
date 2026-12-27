import SuiteCore

/// Diz o que está vivo quando os dois passam.
enum GoJudge {
    /// De quem cada ponto acaba sendo, de -1 (brancas) a 1 (pretas), se os dois jogarem bem dali em diante. Procura
    /// uma vez com cada cor começando e tira a média.
    static func ownership(of board: GoBoard) -> [Float] {
        let playouts = board.side == 9 ? 1200 : 600
        var total = [Float](repeating: 0, count: board.side * board.side)
        // Primeiro só para saber o placar provável; depois com ele de komi, para cada ponto importar aos dois lados.
        var komi = 0
        for (round, share) in [(0, 4), (1, 1)] {
            var owners = total.map { _ in Float(0) }
            for turn in GoColor.allCases {
                let sim = GoSim(side: board.side)
                sim.load(board, turn: turn)
                let search = GoSearch(root: sim, komi: komi, settings: .init(playouts: playouts / share),
                                      policy: .trained, seed: board.key &+ UInt64(round))
                search.run()
                for (index, point) in board.size.points.enumerated() {
                    owners[index] += search.ownership[sim.index(point)] / Float(2 * search.rounds)
                }
            }
            komi = Int((owners.reduce(0, +) * 2).rounded())
            total = owners
        }
        return total
    }

    /// Os grupos que quase sempre acabam capturados. A posição decide o sorteio, então a resposta é sempre a mesma.
    static func deadStones(on board: GoBoard) -> Set<GridPoint> { deadStones(on: board, ownership(of: board)) }

    static func deadStones(on board: GoBoard, _ ownership: [Float]) -> Set<GridPoint> {
        var dead: Set<GridPoint> = [], seen: Set<GridPoint> = []
        for point in board.size.points {
            guard let color = board.color(at: point), !seen.contains(point) else { continue }
            let group = board.group(at: point)
            seen.formUnion(group)
            let average = group.reduce(0) { $0 + ownership[board.size.index($1)] } / Float(group.count)
            if (color == .black ? average : -average) < -0.3 { dead.formUnion(group) }
        }
        return dead
    }
}
