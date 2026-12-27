import SuiteCore

/// Busca em árvore com partidas simuladas. Cada casa vale pela média das partidas que passam por ela, pela média das
/// partidas em que foi jogada em qualquer momento, e pelo palpite de `GoPolicy`.
final class GoSearch {
    struct Settings {
        var playouts: Int
        /// Peso do palpite na escolha do que examinar.
        var trust: Float = 0.5
        /// Quantas das melhores casas do palpite entram em cada posição.
        var width: Int = 60
        /// Partidas pela média geral que equivalem à média própria.
        var sharing: Float = 300
    }

    private struct Node {
        var move: Int32
        var firstChild: Int32 = -1
        var childCount: Int32 = 0
        var chance: Float
        var visits: Float = 0
        /// Soma dos resultados para quem fez esta jogada.
        var value: Float = 0
        var sharedVisits: Float = 0
        var sharedValue: Float = 0
    }

    let settings: Settings
    private let policy: GoPolicy
    let root: GoSim
    private let sim: GoSim
    private var nodes: [Node] = []
    private var dice: GoDice
    private let komi: Int
    /// Quem jogou primeiro em cada casa nesta simulação, e quando.
    private var firstColor: [UInt8]
    private var firstTurn: [Int32]
    /// Partidas já simuladas.
    private(set) var rounds = 0
    /// Pontos das pretas menos os das brancas, casa a casa, somados em todas as partidas.
    private(set) var ownership: [Float]

    /// `komi` em meios pontos.
    init(root: GoSim, komi: Int, settings: Settings, policy: GoPolicy, seed: UInt64) {
        self.root = root
        self.komi = komi
        self.settings = settings
        self.policy = policy
        sim = GoSim(side: root.side)
        dice = GoDice(seed: seed)
        firstColor = Array(repeating: 0, count: root.total)
        firstTurn = Array(repeating: 0, count: root.total)
        ownership = Array(repeating: 0, count: root.total)
        nodes.reserveCapacity(min(400_000, settings.playouts * settings.width / 4 + 400))
        nodes.append(Node(move: 0, chance: 1))
        expand(0, root)
    }

    /// Quantas vezes cada jogada da raiz foi escolhida, e a chance de vitória dela.
    var results: [(move: Int, visits: Float, value: Float)] {
        children(0).map { (Int(nodes[$0].move), nodes[$0].visits, nodes[$0].visits > 0 ? nodes[$0].value / nodes[$0].visits : 0) }
    }

    /// Tira da raiz as jogadas que repetiriam uma posição.
    func restrictRoot(_ isAllowed: (Int) -> Bool) {
        let kept = children(0).map { nodes[$0] }.filter { $0.move == 0 || isAllowed(Int($0.move)) }
        let first = Int(nodes[0].firstChild)
        for (offset, node) in kept.enumerated() { nodes[first + offset] = node }
        nodes[0].childCount = Int32(kept.count)
    }

    private func children(_ node: Int) -> Range<Int> {
        let first = Int(nodes[node].firstChild)
        return first < 0 ? 0..<0 : first..<first + Int(nodes[node].childCount)
    }

    private func expand(_ node: Int, _ sim: GoSim) {
        var list = policy.candidates(sim)
        if list.count > settings.width {
            list.sort { $0.chance > $1.chance }
            list.removeLast(list.count - settings.width)
        }
        nodes[node].firstChild = Int32(nodes.count)
        // Passar entra quando o tabuleiro já está cheio o bastante para isso fazer sentido.
        if list.isEmpty || sim.emptyCount * 5 < sim.side * sim.side * 2 { list.append((0, 0.01)) }
        nodes[node].childCount = Int32(list.count)
        for (move, chance) in list { nodes.append(Node(move: Int32(move), chance: chance)) }
    }

    private func select(_ node: Int) -> Int {
        let parent = nodes[node]
        let explore = settings.trust * (parent.visits + 1).squareRoot()
        // Uma casa ainda não vista vale um pouco menos que a posição em que se está.
        let fresh = parent.visits > 0 ? max(0, 1 - parent.value / parent.visits - 0.08) : 0.5
        let first = Int(parent.firstChild), sharing = settings.sharing
        return nodes.withUnsafeBufferPointer { nodes in
            var best = first, bestScore = -Float.infinity
            for index in first..<first + Int(parent.childCount) {
                let child = nodes[index]
                var value = fresh
                if child.sharedVisits + child.visits > 0 {
                    let own = child.visits > 0 ? child.value / child.visits : 0
                    let shared = child.sharedVisits > 0 ? child.sharedValue / child.sharedVisits : own
                    let part = child.visits == 0 ? 1 : child.sharedVisits
                        / (child.sharedVisits + child.visits + child.sharedVisits * child.visits / sharing)
                    value = part * shared + (1 - part) * own
                    // Poucas amostras compartilhadas ainda pesam pouco.
                    let trust = (child.sharedVisits + child.visits * 4) / (child.sharedVisits + child.visits * 4 + 6)
                    value = trust * value + (1 - trust) * fresh
                }
                let score = value + explore * child.chance / (1 + child.visits)
                if score > bestScore { (best, bestScore) = (index, score) }
            }
            return best
        }
    }

    /// Para no meio se `shouldStop` disser que sim.
    func run(_ shouldStop: () -> Bool = { false }) {
        var path: [Int] = []
        for round in 0..<settings.playouts {
            if round & 63 == 0, shouldStop() { return }
            simulate(&path)
            rounds += 1
        }
    }

    private func simulate(_ path: inout [Int]) {
        sim.copy(from: root)
        path.removeAll(keepingCapacity: true)
        path.append(0)
        for p in firstColor.indices { firstColor[p] = 0 }
        var time: Int32 = 0
        func note(_ move: Int, _ color: UInt8) {
            if move != 0, firstColor[move] == 0 { (firstColor[move], firstTurn[move]) = (color, time) }
            time += 1
        }
        var node = 0
        while nodes[node].childCount > 0 {
            node = select(node)
            path.append(node)
            note(Int(nodes[node].move), sim.turn)
            sim.play(Int(nodes[node].move))
            if nodes[node].childCount == 0, nodes[node].visits >= 1, nodes.count < 1_500_000 { expand(node, sim) }
            // Desce uma casa nova por simulação.
            if nodes[node].visits < 2 { break }
        }
        GoPlayout.shared.run(sim, &dice) { note($0, $1) }

        var difference = 0
        for row in 0..<sim.side {
            for column in 0..<sim.side {
                let p = sim.index(row, column), owner = sim.owner(p)
                let sign = owner == 1 ? 1 : owner == 2 ? -1 : 0
                difference += sign
                ownership[p] += Float(sign)
            }
        }
        let margin = Float(difference * 2 - komi) / 2
        // Quase tudo é vencer; a sobra faz preferir vencer por mais.
        let area = Float(sim.side * sim.side)
        let blackValue = 0.95 * (margin > 0 ? 1 : margin < 0 ? 0 : 0.5) + 0.05 * min(1, max(0, 0.5 + margin / area))
        update(path, blackValue)
    }

    private func update(_ path: [Int], _ blackValue: Float) {
        nodes.withUnsafeMutableBufferPointer { nodes in
            var mover = 3 - root.turn
            for (depth, node) in path.enumerated() {
                nodes[node].visits += 1
                nodes[node].value += mover == 1 ? blackValue : 1 - blackValue
                mover = 3 - mover
                // Agora `mover` é quem escolhe entre os filhos deste nó.
                let first = Int(nodes[node].firstChild)
                guard first >= 0 else { continue }
                let value = mover == 1 ? blackValue : 1 - blackValue
                for child in first..<first + Int(nodes[node].childCount) {
                    let move = Int(nodes[child].move)
                    if firstColor[move] == mover, firstTurn[move] >= Int32(depth) {
                        nodes[child].sharedVisits += 1
                        nodes[child].sharedValue += value
                    }
                }
            }
        }
    }
}
