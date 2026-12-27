import LatinKit
import SuiteCore

enum KeenGenerator {
    /// Tenta até conseguir um enunciado que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: KeenOptions, seed: UInt64) throws -> KeenBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var draft = Draft(options: options, random: SeededGenerator(seed: seeds.next()))
            if let board = try draft.finish() { return board }
        }
    }

    private struct Draft {
        let options: KeenOptions
        let side: Int
        var random: SeededGenerator
        let solution: [Int]
        var cages: [KeenCage] = []

        init(options: KeenOptions, random: SeededGenerator) {
            self.options = options
            self.random = random
            side = options.size.rawValue
            solution = randomLatinSquare(side: side, &self.random)
            cages = partition().map { cage($0) }
        }

        // MARK: Cercados

        /// Cercados de duas a quatro casas, com poucas casas sozinhas.
        private mutating func partition() -> [[Int]] {
            var owner = Array(repeating: -1, count: side * side)
            var groups: [[Int]] = []
            for start in random.shuffled(owner.indices) where owner[start] == -1 {
                let size = random.element(of: [2, 2, 2, 3, 3, 4])!
                var group = [start]
                owner[start] = groups.count
                while group.count < size {
                    let around = group.flatMap { neighbors(of: $0, side: side) }.filter { owner[$0] == -1 }
                    guard let next = random.element(of: around) else { break }
                    owner[next] = groups.count
                    group.append(next)
                }
                groups.append(group)
            }
            // A casa que sobrou sozinha entra no menor cercado vizinho que tenha lugar.
            for index in groups.indices where groups[index].count == 1 {
                let cell = groups[index][0]
                let hosts = neighbors(of: cell, side: side).map { owner[$0] }.filter { groups[$0].count < 4 }
                guard let host = hosts.min(by: { groups[$0].count < groups[$1].count }) else { continue }
                groups[host].append(cell)
                owner[cell] = host
                groups[index] = []
            }
            return groups.filter { !$0.isEmpty }
        }

        /// As contas que o cercado admite. Diferença e quociente só existem para duas casas.
        private func clues(_ cells: [Int]) -> [KeenCage] {
            let cells = cells.sorted(), digits = cells.map { solution[$0] }
            guard cells.count > 1 else { return [KeenCage(cells: cells, operation: nil, result: digits[0])] }
            return options.arithmetic.operations.compactMap { operation in
                operation.result(digits).map { KeenCage(cells: cells, operation: operation, result: $0) }
            }
        }

        private mutating func cage(_ cells: [Int]) -> KeenCage {
            let clues = clues(cells)
            // Diferença e quociente são raros, porque pedem duas casas: ganham preferência quando existem.
            let rare = clues.filter { $0.operation == .subtract || $0.operation == .divide }
            return random.element(of: !rare.isEmpty && random.chance(3, in: 4) ? rare : clues)!
        }

        /// Todas as formas de partir o cercado em dois pedaços ligados.
        private func splits(_ cells: [Int]) -> [([Int], [Int])] {
            (1..<1 << (cells.count - 1)).compactMap { choice in
                let a = cells.indices.filter { choice >> $0 & 1 == 1 }.map { cells[$0] }
                let b = cells.filter { !a.contains($0) }
                return isConnected(a, side: side) && isConnected(b, side: side) ? (a, b) : nil
            }
        }

        // MARK: Ajuste

        private func undecided(_ cages: [KeenCage], _ difficulty: LatinDifficulty) -> [Int] {
            LatinSolver.undecided(KeenBoard(side: side, cages: cages)!.puzzle, upTo: difficulty)!
        }

        /// Enquanto o nível não resolve o tabuleiro, troca a conta de um cercado em aberto ou o parte em dois.
        mutating func finish() throws -> KeenBoard? {
            var open = undecided(cages, options.difficulty)
            while let cell = random.element(of: open) {
                try Task.checkCancellation()
                let index = cages.firstIndex { $0.cells.contains(cell) }!
                let current = cages[index]
                var changes = clues(current.cells).filter { $0 != current }.map { [$0] }
                let isStuck = random.chance(1, in: 3)
                if isStuck, let (a, b) = random.element(of: splits(current.cells)) { changes.append([cage(a), cage(b)]) }
                var best: (cages: [KeenCage], open: [Int])?
                for change in changes {
                    var next = cages
                    next.remove(at: index)
                    next += change
                    let rest = undecided(next, options.difficulty)
                    if rest.count < best?.open.count ?? .max { best = (next, rest) }
                }
                // Partir sempre ajuda no fim, porque casas sozinhas já dizem o número: a busca termina.
                if let best, best.open.count < open.count || isStuck { (cages, open) = best }
            }

            // Casas sozinhas demais entregam o jogo.
            guard cages.count(where: { $0.operation == nil }) <= max(2, side - 2) else { return nil }
            // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
            if let easier = LatinDifficulty(rawValue: options.difficulty.rawValue - 1),
               undecided(cages, easier).count * 6 < side * side { return nil }
            // Conferência final: a busca completa, que não usa grupos de casas nem suposições.
            guard let board = KeenBoard(side: side, cages: cages),
                  LatinSolver.solutions(of: board.puzzle) == .unique(solution)
            else { return nil }
            return board
        }
    }
}
