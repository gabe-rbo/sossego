import Foundation
import SuiteCore

/// Busca em árvore de Monte Carlo com RAVE, escrita a partir das ideias publicadas para o Hex.
///
/// - Cada simulação enche o tabuleiro e olha quem ligou as bordas. Como não há empate, basta conferir no fim.
/// - Uma casa que apareceu na cor de quem joga conta também para as jogadas irmãs (RAVE), o que dá uma boa
///   ordem com poucas simulações.
/// - Nas simulações, quem tem uma ponte invadida responde na outra casa dela.
/// - Uma posição com as bordas já ligadas por pontes que não se cruzam é vitória provada, e a prova sobe
///   pela árvore.
///
/// Usa uma thread só e solta toda a memória ao terminar.
final class HexSearch {
    struct Settings {
        var playouts: Int
        /// Defende pontes nas simulações e dá preferência a jogadas com boa forma.
        var usesPatterns = true
        /// Reconhece ligações por pontes sem precisar jogá-las.
        var provesConnections = true
        /// Zero porque o RAVE já explora bastante; em partidas de teste qualquer valor maior jogou pior.
        var exploration: Float = 0
        /// Quanto maior, mais cedo a média real substitui a do RAVE.
        var raveBias: Float = 0.0005
        /// Visitas antes de criar os filhos de uma posição.
        var expansion: Int32 = 4
        /// Limita a memória a 12 MB.
        var maxNodes = 500_000
        /// Peso da experiência inicial de cada jogada e quanto cada boa forma soma à chance dela.
        var priorVisits: Int32 = 20
        var priorBridge: Float = 0.1 // liga por ponte
        var priorBlock: Float = 0.05 // atrapalha uma ponte alheia
        var priorSave: Float = 0.4 // salva uma ponte invadida
        var priorNear: Float = 0.2 // responde ao lado da última pedra
    }

    struct Candidate {
        let cell: Int
        let visits: Int
        /// Fração de vitórias de quem joga, entre 0 e 1.
        let value: Double
        /// `true` ganha à força, `false` perde à força, `nil` não se sabe.
        let proof: Bool?
    }

    /// 24 bytes. As contas são do ponto de vista de quem jogou `cell`.
    private struct Node {
        var visits: Int32 = 0
        var wins: Int32 = 0
        var raveVisits: Int32
        var raveWins: Int32
        var firstChild: Int32 = 0
        var cell: UInt8
        /// Zero enquanto não foi expandido. O tabuleiro de 13 tem 169 casas.
        var childCount: UInt8 = 0
        /// 1: quem jogou aqui ganha à força. -1: perde à força.
        var proof: Int8 = 0
    }

    private let settings: Settings
    private let grid: HexGrid
    private let color: HexGrid.Cell
    private let cellCount: Int
    private let ring: UnsafeMutablePointer<Int>
    /// Casas do tabuleiro, sem a moldura.
    private let playable: UnsafeMutablePointer<Int>
    private let playableCount: Int
    private let cells: UnsafeMutablePointer<HexGrid.Cell>
    private let empties: UnsafeMutablePointer<UInt8>
    private let places: UnsafeMutablePointer<UInt8>
    private let marks: UnsafeMutablePointer<UInt32>
    private let stack: UnsafeMutablePointer<UInt8>
    private let dead: UnsafeMutablePointer<Bool>
    private var stamp: UInt32 = 0
    private var connection: HexConnection
    private let nodes: UnsafeMutablePointer<Node>
    private let capacity: Int
    private var nodeCount = 1
    private var path: [Int32] = []
    private var noise: UInt64

    /// Simulações feitas.
    private(set) var playouts = 0
    var memoryUsed: Int { nodeCount * MemoryLayout<Node>.stride }

    init(_ board: HexBoard, color: HexColor, settings: Settings, random: inout SeededGenerator) {
        self.settings = settings
        self.color = color.rawValue
        grid = HexGrid(board)
        cellCount = grid.cells.count
        ring = .allocate(capacity: 8)
        // Duas a mais para andar em volta sem calcular resto.
        for i in 0..<8 { ring[i] = grid.ring[i % 6] }
        playableCount = grid.playable.count
        playable = .allocate(capacity: playableCount)
        for (i, cell) in grid.playable.enumerated() { playable[i] = cell }
        cells = .allocate(capacity: cellCount)
        empties = .allocate(capacity: cellCount)
        places = .allocate(capacity: cellCount)
        connection = HexConnection(grid, cells: cells)
        marks = .allocate(capacity: cellCount)
        marks.initialize(repeating: 0, count: cellCount)
        stack = .allocate(capacity: cellCount)
        dead = .allocate(capacity: 4096)
        for (i, value) in HexDeadCells.table.enumerated() { dead[i] = value }
        // Expandir no mínimo a raiz sempre cabe.
        capacity = max(cellCount + 1, min(settings.maxNodes, settings.playouts * cellCount + cellCount + 1))
        nodes = .allocate(capacity: capacity)
        nodes[0] = Node(raveVisits: 0, raveWins: 0, cell: 0)
        noise = random.next() | 1
        path.reserveCapacity(cellCount)
    }

    deinit {
        ring.deallocate()
        connection.deallocate()
        playable.deallocate()
        cells.deallocate()
        empties.deallocate()
        places.deallocate()
        marks.deallocate()
        stack.deallocate()
        dead.deallocate()
        nodes.deallocate()
    }

    /// Jogadas ordenadas da mais visitada para a menos. Uma vitória provada vem sempre na frente.
    func run(deadline: ContinuousClock.Instant?) throws -> [Candidate] {
        reset()
        // Mesmo perdida, a raiz precisa de filhos: é preciso jogar.
        createChildren(of: 0, color: color, last: 0)
        while playouts < settings.playouts, nodes[0].proof == 0 {
            if playouts & 63 == 0 {
                try Task.checkCancellation()
                if let deadline, ContinuousClock.now >= deadline { break }
                if playouts & 1023 == 0, isDecided { break }
            }
            simulate()
            playouts += 1
        }
        try Task.checkCancellation()
        return children(of: 0).map { index in
            let node = nodes[index]
            let value = node.proof != 0 ? (node.proof > 0 ? 1 : 0)
                : node.visits > 0 ? Double(node.wins) / Double(node.visits)
                : Double(node.raveWins) / Double(max(1, node.raveVisits))
            return Candidate(cell: Int(node.cell), visits: Int(node.visits), value: value,
                             proof: node.proof == 0 ? nil : node.proof > 0)
        }
        .sorted { a, b in
            let (x, y) = (a.proof.map { $0 ? 1 : -1 } ?? 0, b.proof.map { $0 ? 1 : -1 } ?? 0)
            return (x, a.visits, a.value, b.cell) > (y, b.visits, b.value, a.cell)
        }
    }

    func point(of candidate: Candidate) -> GridPoint { grid.point(candidate.cell) }

    // MARK: Árvore

    private func children(of index: Int) -> Range<Int> {
        let first = Int(nodes[index].firstChild)
        return first..<(first + Int(nodes[index].childCount))
    }

    private func reset() { grid.cells.withUnsafeBufferPointer { cells.update(from: $0.baseAddress!, count: cellCount) } }

    /// A mais visitada já não pode ser alcançada com as simulações que faltam.
    private var isDecided: Bool {
        var (first, second) = (0, 0)
        for child in children(of: 0) {
            let visits = Int(nodes[child].visits)
            if visits > first { (first, second) = (visits, first) } else if visits > second { second = visits }
        }
        return first - second > settings.playouts - playouts
    }

    private func simulate() {
        reset()
        path.removeAll(keepingCapacity: true)
        path.append(0)
        var (node, turn, last) = (0, color, 0)
        var winner: HexGrid.Cell = 0
        while true {
            // Quem chegou aqui é o adversário de quem joga agora.
            let proof = nodes[node].proof
            if proof != 0 {
                winner = proof > 0 ? 3 - turn : turn
                break
            }
            if nodes[node].childCount == 0 {
                guard nodes[node].visits >= settings.expansion, expand(node, color: turn, last: last) else { break }
                if nodes[node].proof != 0 { continue }
                // Tabuleiro cheio.
                if nodes[node].childCount == 0 { break }
            }
            node = select(node)
            last = Int(nodes[node].cell)
            cells[last] = turn
            turn = 3 - turn
            path.append(Int32(node))
        }
        if winner == 0 { winner = playout(turn: turn, last: last) }
        update(winner: winner)
        if nodes[node].proof != 0 { spreadProof() }
    }

    /// O melhor filho que ainda não é derrota provada. A prova garante que existe um.
    private func select(_ index: Int) -> Int {
        let range = children(of: index)
        let logVisits = log(Float(max(1, nodes[index].visits)))
        var (best, bestScore) = (range.lowerBound, -Float.infinity)
        for child in range {
            let node = nodes[child]
            if node.proof < 0 { continue }
            let (visits, raveVisits) = (Float(node.visits), Float(node.raveVisits))
            let rave = raveVisits > 0 ? Float(node.raveWins) / raveVisits : 0.5
            var score = rave
            if node.visits > 0 {
                let weight = raveVisits / (visits + raveVisits + 4 * settings.raveBias * visits * raveVisits)
                score = weight * rave + (1 - weight) * Float(node.wins) / visits
            }
            score += settings.exploration * (logVisits / (visits + 1)).squareRoot()
            if score > bestScore { (best, bestScore) = (child, score) }
        }
        return best
    }

    /// Cria os filhos de uma posição. Devolve `false` se a memória reservada acabou.
    private func expand(_ index: Int, color turn: HexGrid.Cell, last: Int) -> Bool {
        if settings.provesConnections, connection.isGuaranteed(3 - turn) {
            nodes[index].proof = 1
            return true
        }
        guard nodeCount + playableCount <= capacity else { return false }
        createChildren(of: index, color: turn, last: last)
        return true
    }

    private func createChildren(of index: Int, color turn: HexGrid.Cell, last: Int) {
        let first = nodeCount
        // Com todas as casas mortas o resultado já está decidido, mas ainda é preciso jogar em alguma.
        for skipsDead in [true, false] where nodeCount == first {
            for i in 0..<playableCount where cells[playable[i]] == HexGrid.empty {
                let cell = playable[i]
                if skipsDead, dead[neighborhood(cell)] { continue }
                let (visits, wins) = settings.usesPatterns ? prior(cell, turn, last: last) : (0, 0)
                nodes[nodeCount] = Node(raveVisits: visits, raveWins: wins, cell: UInt8(cell))
                nodeCount += 1
            }
        }
        nodes[index].firstChild = Int32(first)
        nodes[index].childCount = UInt8(nodeCount - first)
    }

    private func neighborhood(_ cell: Int) -> Int {
        var code = 0
        for i in 0..<6 { code |= Int(cells[cell + ring[i]]) << (2 * i) }
        return code
    }

    /// Experiência inicial de uma jogada, contada como simulações de RAVE.
    private func prior(_ cell: Int, _ turn: HexGrid.Cell, last: Int) -> (visits: Int32, wins: Int32) {
        var share: Float = 0.5
        for i in 0..<6 {
            let (a, b) = (cells[cell + ring[i]], cells[cell + ring[i + 1]])
            // Ponte até uma pedra ou borda da mesma cor, ou a que atrapalha uma ponte alheia.
            if a == 0, b == 0 {
                let target = cells[cell + ring[i] + ring[i + 1]]
                if target & turn != 0 { share += settings.priorBridge }
                else if target & (3 - turn) != 0 { share += settings.priorBlock }
            }
            guard last != 0 else { continue }
            if cell + ring[i] == last { share += settings.priorNear }
            // Salvar a ponte que acabou de ser invadida.
            if cell + ring[i + 1] == last, a & turn != 0, cells[cell + ring[i + 2]] & turn != 0 {
                share += settings.priorSave
            }
        }
        return (settings.priorVisits, Int32((Float(settings.priorVisits) * min(share, 0.95)).rounded()))
    }

    private func update(winner: HexGrid.Cell) {
        var turn = color
        for step in path {
            let index = Int(step)
            nodes[index].visits += 1
            // `turn` joga a partir daqui; quem chegou foi o outro.
            if winner != turn { nodes[index].wins += 1 }
            let won: Int32 = winner == turn ? 1 : 0
            let first = Int(nodes[index].firstChild)
            for child in first..<(first + Int(nodes[index].childCount)) {
                let played: Int32 = cells[Int(nodes[child].cell)] == turn ? 1 : 0
                nodes[child].raveVisits += played
                nodes[child].raveWins += played & won
            }
            turn = 3 - turn
        }
    }

    /// Leva uma prova do fim do caminho até onde ela decidir.
    private func spreadProof() {
        for step in path.indices.dropLast().reversed() {
            let (parent, child) = (Int(path[step]), Int(path[step + 1]))
            if nodes[child].proof > 0 {
                nodes[parent].proof = -1
            } else if children(of: parent).allSatisfy({ nodes[$0].proof < 0 }) {
                nodes[parent].proof = 1
            } else {
                return
            }
        }
    }

    // MARK: Simulação

    private func nextNoise() -> UInt64 {
        noise ^= noise << 13
        noise ^= noise >> 7
        noise ^= noise << 17
        return noise
    }

    private func randomBelow(_ bound: Int) -> Int { Int(truncatingIfNeeded: (nextNoise() >> 32 &* UInt64(bound)) >> 32) }

    /// Enche o tabuleiro a partir da posição atual e devolve quem ganhou.
    private func playout(turn first: HexGrid.Cell, last: Int) -> HexGrid.Cell {
        var count = 0
        for i in 0..<playableCount where cells[playable[i]] == HexGrid.empty {
            let cell = playable[i]
            empties[count] = UInt8(cell)
            places[cell] = UInt8(count)
            count += 1
        }
        var (turn, last) = (first, last)
        while count > 0 {
            var cell = settings.usesPatterns && last != 0 ? bridgeReply(to: last, turn) : 0
            if cell == 0 { cell = Int(empties[randomBelow(count)]) }
            count -= 1
            let hole = Int(places[cell])
            let moved = empties[count]
            empties[hole] = moved
            places[Int(moved)] = UInt8(hole)
            cells[cell] = turn
            last = cell
            turn = 3 - turn
        }
        return fullBoardWinner()
    }

    /// A outra casa de uma ponte de `turn` que `last` acabou de invadir, ou 0.
    private func bridgeReply(to last: Int, _ turn: HexGrid.Cell) -> Int {
        let start = randomBelow(6)
        for step in 0..<6 {
            let i = (start + step) % 6
            let middle = last + ring[i + 1]
            if cells[middle] == HexGrid.empty, cells[last + ring[i]] & turn != 0, cells[last + ring[i + 2]] & turn != 0 {
                return middle
            }
        }
        return 0
    }

    private func fullBoardWinner() -> HexGrid.Cell {
        stamp += 1
        let width = grid.width
        var count = 0
        for cell in (width + 1)...(width + grid.side) where cells[cell] == HexGrid.red {
            marks[cell] = stamp
            stack[count] = UInt8(cell)
            count += 1
        }
        let goal = width * grid.side
        while count > 0 {
            count -= 1
            let cell = Int(stack[count])
            if cell >= goal { return HexGrid.red }
            for i in 0..<6 {
                let next = cell + ring[i]
                // A moldura vermelha de cima também liga, mas não acrescenta nada.
                if cells[next] == HexGrid.red, marks[next] != stamp, next > width {
                    marks[next] = stamp
                    stack[count] = UInt8(next)
                    count += 1
                }
            }
        }
        return HexGrid.blue
    }
}
