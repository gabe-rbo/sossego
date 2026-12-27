import Darwin
import SuiteCore

/// Gerador rápido para a busca, que roda dentro deste módulo.
struct CanteiroDice {
    private var state: UInt64
    init(seed: UInt64) { state = seed | 1 }

    @inline(__always) mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }

    @inline(__always) mutating func int(below bound: Int) -> Int {
        Int(truncatingIfNeeded: (UInt64(UInt32(truncatingIfNeeded: next() >> 16)) &* UInt64(bound)) >> 32)
    }
}

/// O que torna uma jogada boa à primeira vista: uma nota somada de poucas medidas, com pesos aprendidos do zero em
/// partidas da busca contra ela mesma.
struct CanteiroTaste: Sendable {
    enum Trait {
        /// Quadrados da peça.
        static let size = 0
        /// Saídas novas e saídas próprias que a jogada tapa.
        static let opened = 1
        static let closed = 2
        /// Saídas do próximo adversário e dos outros que ela ocupa.
        static let blockedNext = 3
        static let blockedOther = 4
        /// Quanto se aproxima do centro, no começo.
        static let center = 5
        /// Casas livres em volta das saídas novas.
        static let room = 6
        /// Saídas novas a que um adversário também chega.
        static let contested = 7
        static let count = 8
    }

    /// Três fases: até a quinta peça, até a décima segunda, e o fim.
    static let phases = 3
    static let pieceBase = Trait.count * phases
    static let count = pieceBase + 21 * phases
    var weights: [Float]

    static func phase(_ garden: CanteiroGarden, _ color: Int) -> Int {
        let used = 21 - garden.left[color].nonzeroBitCount
        return used < 5 ? 0 : used < 12 ? 1 : 2
    }

    @inline(__always) static func traits(_ garden: CanteiroGarden, _ spot: CanteiroGarden.Spot, _ color: Int) -> InlineArray<8, Float> {
        let stencil = CanteiroStencil.all[Int(spot.stencil)], shift = UInt32(spot.column), row = Int(spot.row)
        var opened = 0, closed = 0, blockedNext = 0, blockedOther = 0, room = 0, contested = 0
        let ally = garden.colors == 4 ? (color + 2) % 4 : color, next = (color + 1) % garden.colors
        for line in 0..<stencil.height + 2 {
            let r = row + line
            let body = line > 0 && line <= stencil.height ? stencil.rows[line - 1] << (shift + 1) : 0
            let beside = stencil.sides[line] << shift
            let before = garden.open(color, r)
            closed += (before & (body | beside)).nonzeroBitCount
            var fresh = stencil.corners[line] << shift & ~garden.taken[r] & ~garden.beside[color][r] & ~before
            opened += fresh.nonzeroBitCount
            for other in 0..<garden.colors where other != color {
                let theirs = garden.open(other, r)
                contested += (fresh & theirs).nonzeroBitCount
                if body != 0 {
                    if other == next { blockedNext += (body & theirs).nonzeroBitCount
                    } else if other != ally { blockedOther += (body & theirs).nonzeroBitCount }
                }
            }
            while fresh != 0 {
                let bit = UInt32(fresh.trailingZeroBitCount)
                fresh &= fresh - 1
                let window: UInt32 = (bit == 0 ? 0b11 : 0b111 << (bit - 1))
                for near in max(0, r - 1)...r + 1 {
                    room += (window & ~garden.taken[near] & ~garden.beside[color][near]).nonzeroBitCount
                }
            }
        }
        let middle = Float(garden.side - 1) / 2
        let rows = Float(row) + Float(stencil.height - 1) / 2 - middle
        let columns = Float(spot.column) + Float(stencil.width - 1) / 2 - middle
        return [Float(stencil.cells.count), Float(opened), Float(closed), Float(blockedNext), Float(blockedOther),
                -(rows * rows + columns * columns).squareRoot() / middle, Float(room) / 9, Float(contested)]
    }

    @inline(__always) func score(_ garden: CanteiroGarden, _ spot: CanteiroGarden.Spot, _ color: Int, _ phase: Int) -> Float {
        let traits = Self.traits(garden, spot, color)
        var score = weights[Self.pieceBase + phase * 21 + CanteiroStencil.all[Int(spot.stencil)].piece]
        for index in 0..<Trait.count { score += traits[index] * weights[phase * Trait.count + index] }
        return score
    }

    /// Todas as jogadas da cor, com a chance de cada uma; a soma é 1.
    func candidates(_ garden: CanteiroGarden, _ color: Int) -> [(spot: CanteiroGarden.Spot, chance: Float)] {
        var list: [(spot: CanteiroGarden.Spot, chance: Float)] = []
        let phase = Self.phase(garden, color)
        // Enquanto há peças grandes que cabem, as pequenas só custam tempo.
        var pieces = CanteiroGarden.everything
        if phase == 0 { pieces = Self.big }
        for _ in 0..<2 {
            garden.forEachSpot(color, pieces: pieces) { spot in
                list.append((spot, score(garden, spot, color, phase)))
                return true
            }
            if !list.isEmpty || pieces == CanteiroGarden.everything { break }
            pieces = CanteiroGarden.everything
        }
        guard let best = list.map(\.chance).max() else { return [] }
        var total: Float = 0
        for index in list.indices {
            list[index].chance = exp(list[index].chance - best)
            total += list[index].chance
        }
        for index in list.indices { list[index].chance /= total }
        return list
    }

    /// As peças de cinco quadrados.
    private static let big: UInt32 = CanteiroPiece.all.reduce(0) { $1.size == 5 ? $0 | 1 << UInt32($1.id) : $0 }
}

/// Busca em árvore com partidas simuladas, para duas a quatro cores. Cada cor maximiza o resultado do próprio lado.
final class CanteiroSearch {
    struct Settings {
        var playouts: Int
        var width = 24
        var trust: Float = 1.2
        /// Jogadas sorteadas entre as quais cada simulação escolhe.
        var samples = 6
    }

    private struct Node {
        var spot: CanteiroGarden.Spot
        var color: Int8
        var chance: Float
        var firstChild: Int32 = -1
        var childCount: Int32 = 0
        var visits: Float = 0
        var value: Float = 0
    }

    private let root: CanteiroGarden
    private let turn: Int
    private let table: CanteiroRules.Table
    private let countsBonus: Bool
    private let settings: Settings
    private let taste: CanteiroTaste
    private var nodes: [Node] = []
    private var dice: CanteiroDice

    init(root: CanteiroGarden, turn: Int, options: CanteiroRules.Options, settings: Settings, taste: CanteiroTaste, seed: UInt64) {
        self.root = root
        self.turn = turn
        table = options.table
        countsBonus = options.countsBonus
        self.settings = settings
        self.taste = taste
        dice = CanteiroDice(seed: seed)
        nodes.append(Node(spot: .init(stencil: 0, row: 0, column: 0), color: -1, chance: 1))
        expand(0, root, turn)
    }

    var results: [(spot: CanteiroGarden.Spot, visits: Float, value: Float)] {
        children(0).map { (nodes[$0].spot, nodes[$0].visits, nodes[$0].visits > 0 ? nodes[$0].value / nodes[$0].visits : 0) }
    }

    private func children(_ node: Int) -> Range<Int> {
        let first = Int(nodes[node].firstChild)
        return first < 0 ? 0..<0 : first..<first + Int(nodes[node].childCount)
    }

    /// Põe os filhos da cor da vez, ou da próxima que ainda puder jogar.
    private func expand(_ node: Int, _ garden: CanteiroGarden, _ turn: Int) {
        nodes[node].firstChild = Int32(nodes.count)
        for offset in 0..<garden.colors {
            let color = (turn + offset) % garden.colors
            var list = taste.candidates(garden, color)
            guard !list.isEmpty else { continue }
            if list.count > settings.width {
                list.sort { $0.chance > $1.chance }
                list.removeLast(list.count - settings.width)
            }
            nodes[node].childCount = Int32(list.count)
            for (spot, chance) in list { nodes.append(Node(spot: spot, color: Int8(color), chance: chance)) }
            return
        }
    }

    private func select(_ node: Int) -> Int {
        let parent = nodes[node], first = Int(parent.firstChild)
        let explore = settings.trust * (parent.visits + 1).squareRoot()
        var best = first, bestScore = -Float.infinity
        // Uma jogada não vista vale um pouco menos que a média das irmãs.
        var seen: Float = 0, sum: Float = 0
        for index in first..<first + Int(parent.childCount) {
            seen += nodes[index].visits
            sum += nodes[index].value
        }
        let fresh = seen > 0 ? sum / seen - 0.05 : 0.5
        for index in first..<first + Int(parent.childCount) {
            let child = nodes[index]
            let value = child.visits > 0 ? child.value / child.visits : fresh
            let score = value + explore * child.chance / (1 + child.visits)
            if score > bestScore { (best, bestScore) = (index, score) }
        }
        return best
    }

    func run(_ shouldStop: () -> Bool = { false }) {
        var path: [Int] = []
        for round in 0..<settings.playouts {
            if round & 31 == 0, shouldStop() { return }
            var garden = root, node = 0, turn = turn
            var last = InlineArray<4, Int8>(repeating: -1)
            path.removeAll(keepingCapacity: true)
            path.append(0)
            while nodes[node].childCount > 0 {
                node = select(node)
                path.append(node)
                let (spot, color) = (nodes[node].spot, Int(nodes[node].color))
                garden.place(spot, color)
                last[color] = Int8(CanteiroStencil.all[Int(spot.stencil)].piece)
                turn = (color + 1) % garden.colors
                if nodes[node].visits < 2 {
                    if nodes[node].visits == 1 { expand(node, garden, turn) }
                    break
                }
            }
            playOut(&garden, turn, &last)
            let values = values(garden, last)
            for node in path where nodes[node].color >= 0 {
                nodes[node].visits += 1
                nodes[node].value += values[Int(nodes[node].color)]
            }
            nodes[0].visits += 1
        }
    }

    /// Cada cor joga a melhor de algumas jogadas sorteadas, até ninguém ter onde plantar.
    private func playOut(_ garden: inout CanteiroGarden, _ turn: Int, _ last: inout InlineArray<4, Int8>) {
        var color = turn, stuck = 0
        while stuck < garden.colors {
            if let spot = sample(garden, color) {
                garden.place(spot, color)
                last[color] = Int8(CanteiroStencil.all[Int(spot.stencil)].piece)
                stuck = 0
            } else {
                stuck += 1
            }
            color = (color + 1) % garden.colors
        }
    }

    private func sample(_ garden: CanteiroGarden, _ color: Int) -> CanteiroGarden.Spot? {
        // As saídas, em lista.
        var anchors = InlineArray<64, Int16>(repeating: 0), count = 0
        for row in 1...garden.side {
            var open = garden.open(color, row)
            while open != 0, count < 64 {
                anchors[count] = Int16((row - 1) * 32 + open.trailingZeroBitCount - 1)
                count += 1
                open &= open - 1
            }
        }
        guard count > 0, garden.left[color] != 0 else { return nil }
        let phase = CanteiroTaste.phase(garden, color)
        var best: CanteiroGarden.Spot?, bestScore = -Float.infinity, found = 0
        CanteiroStencil.all.withUnsafeBufferPointer { stencils in
            for attempt in 0..<settings.samples * 12 {
                // As peças grandes têm a preferência; as pequenas entram quando elas não couberem.
                var hand = garden.left[color]
                if attempt < settings.samples * 6 {
                    let big = hand & Self.bySize[attempt < settings.samples * 3 ? 0 : 1]
                    if big != 0 { hand = big }
                }
                let piece = Self.pick(hand, dice.int(below: hand.nonzeroBitCount))
                let first = CanteiroStencil.first[piece]
                let index = first + dice.int(below: (piece == 20 ? stencils.count : CanteiroStencil.first[piece + 1]) - first)
                let cell = stencils[index].cells[dice.int(below: stencils[index].cells.count)]
                let anchor = Int(anchors[dice.int(below: count)])
                let (row, column) = (anchor / 32 - cell.row, anchor % 32 - cell.column)
                guard row >= 0, column >= 0, row + stencils[index].height <= garden.side,
                      column + stencils[index].width <= garden.side,
                      garden.fits(stencils[index], row, column, color) else { continue }
                let spot = CanteiroGarden.Spot(stencil: Int16(index), row: Int8(row), column: Int8(column))
                let score = taste.score(garden, spot, color, phase)
                if score > bestScore { (best, bestScore) = (spot, score) }
                found += 1
                if found == settings.samples { return }
            }
        }
        if best != nil { return best }
        // O sorteio não achou nada: procura em ordem, para não desistir com lugar sobrando.
        garden.forEachSpot(color) { spot in
            best = spot
            return false
        }
        return best
    }

    /// Peças de cinco quadrados, e de quatro ou mais.
    private static let bySize: [UInt32] = [5, 4].map { least in
        CanteiroPiece.all.reduce(0) { $1.size >= least ? $0 | 1 << UInt32($1.id) : $0 }
    }

    @inline(__always) private static func pick(_ mask: UInt32, _ index: Int) -> Int {
        var rest = mask
        for _ in 0..<index { rest &= rest - 1 }
        return rest.trailingZeroBitCount
    }

    /// O resultado para o lado de cada cor: vencer conta quase tudo, e a diferença de quadrados o resto.
    private func values(_ garden: CanteiroGarden, _ last: InlineArray<4, Int8>) -> InlineArray<4, Float> {
        var scores = InlineArray<4, Float>(repeating: 0)
        for color in 0..<garden.colors {
            var score = -Float(garden.squaresLeft(color))
            // Se a última peça foi antes desta busca, o bônus já estava decidido e não muda a escolha.
            if countsBonus, garden.left[color] == 0 { score = last[color] == 0 ? 20 : 15 }
            scores[table.team(of: table.seat(of: color))] += score
        }
        let teams = table == .four ? 4 : 2
        var best = -Float.infinity, winners: Float = 0
        for team in 0..<teams {
            if scores[team] > best { (best, winners) = (scores[team], 1) } else if scores[team] == best { winners += 1 }
        }
        var values = InlineArray<4, Float>(repeating: 0)
        for color in 0..<garden.colors {
            let team = table.team(of: table.seat(of: color))
            var rival = -Float.infinity
            for other in 0..<teams where other != team { rival = max(rival, scores[other]) }
            let margin = min(1, max(0, 0.5 + (scores[team] - rival) / 60))
            values[color] = 0.6 * (scores[team] == best ? 1 / winners : 0) + 0.4 * margin
        }
        return values
    }
}
