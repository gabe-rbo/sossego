import Darwin
import Dispatch
import SuiteCore

/// Gerador rápido, para sorteios dentro da busca.
public struct PlayoutDice: Sendable {
    @usableFromInline var state: UInt64

    @inlinable public init(seed: UInt64) { state = (seed ^ 0x9E37_79B9_7F4A_7C15) | 1 }

    @inlinable public mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }

    @inlinable public mutating func int(below bound: Int) -> Int {
        Int(truncatingIfNeeded: (UInt64(UInt32(truncatingIfNeeded: next() >> 16)) &* UInt64(bound)) >> 32)
    }

    /// De 0 até perto de 1.
    @inlinable public mutating func unit() -> Float { Float(next() >> 40) / Float(1 << 24) }
}

/// Um jogo para um a quatro lugares visto pela busca. Precisa ser barato de copiar.
public protocol PlayoutGame: SendableMetatype {
    associatedtype Move: Hashable
    typealias Values = InlineArray<4, Float>

    /// O lugar que decide agora, ou `nil` se acabou.
    var mover: Int? { get }
    /// Troca tudo o que o jogador não vê (monte, mãos alheias) por um sorteio que combine com o que ele vê.
    mutating func imagine(_ dice: inout PlayoutDice)
    /// As jogadas legais com um palpite de quão boa é cada uma. Os pesos são positivos e a soma não importa.
    func forEachMove(_ body: (Move, Float) -> Void)
    mutating func play(_ move: Move, _ dice: inout PlayoutDice)
    /// Joga depressa até onde der para avaliar e diz o quanto está bom para cada lugar, de 0 a 1.
    mutating func finish(_ dice: inout PlayoutDice) -> Values
}

/// Busca em árvore com partidas simuladas, para jogos com sorteio, informação escondida ou mais de dois lugares.
///
/// Cada simulação imagina de novo o que está escondido. A árvore é de sequências de jogadas, então a mesma jogada
/// junta a experiência de todos os sorteios em que foi legal.
public final class PlayoutSearch<Game: PlayoutGame> {
    public struct Settings: Sendable {
        /// Simulações em cada árvore.
        public var playouts: Int
        /// Peso do palpite na escolha do que examinar.
        public var trust: Float
        /// Quantas das jogadas com melhor palpite entram em cada nó.
        public var width: Int

        public init(playouts: Int, trust: Float = 0.8, width: Int = 40) {
            self.playouts = playouts
            self.trust = trust
            self.width = width
        }
    }

    public struct Result {
        public let move: Game.Move
        public let visits: Float
        /// Média do resultado para quem joga.
        public let value: Float

        @inlinable init(move: Game.Move, visits: Float, value: Float) {
            self.move = move
            self.visits = visits
            self.value = value
        }
    }

    @usableFromInline struct Node {
        @usableFromInline var children: [Game.Move: Int32] = [:]
        @usableFromInline var visits: Float = 0
        @usableFromInline var value: Float = 0
        /// Vezes em que a jogada era legal quando o pai escolheu.
        @usableFromInline var chances: Float = 0
        @inlinable init() {}
    }

    @usableFromInline let root: Game
    @usableFromInline let settings: Settings
    @usableFromInline var nodes: [Node] = [Node()]
    @usableFromInline var dice: PlayoutDice

    @inlinable public init(root: Game, settings: Settings, seed: UInt64) {
        self.root = root
        self.settings = settings
        dice = PlayoutDice(seed: seed)
    }

    /// As jogadas examinadas, sem ordem definida.
    @inlinable public var results: [Result] {
        nodes[0].children.map { move, index in
            let node = nodes[Int(index)]
            return Result(move: move, visits: node.visits, value: node.visits > 0 ? node.value / node.visits : 0)
        }
    }

    @inlinable public func run(until shouldStop: () -> Bool = { false }) {
        var list: [(move: Game.Move, weight: Float)] = []
        var path: [(node: Int, mover: Int)] = []
        for round in 0..<settings.playouts {
            if round & 15 == 0, round > 0, shouldStop() { return }
            var game = root
            game.imagine(&dice)
            var node = 0
            path.removeAll(keepingCapacity: true)
            while let mover = game.mover {
                list.removeAll(keepingCapacity: true)
                game.forEachMove { list.append(($0, $1)) }
                guard !list.isEmpty else { break }
                if list.count > settings.width {
                    list.sort { $0.weight > $1.weight }
                    list.removeLast(list.count - settings.width)
                }
                let pick = select(node, list)
                let isNew = nodes[pick.node].visits == 0
                game.play(pick.move, &dice)
                node = pick.node
                path.append((node, mover))
                if isNew { break }
            }
            let values = game.finish(&dice)
            nodes[0].visits += 1
            for step in path {
                nodes[step.node].visits += 1
                nodes[step.node].value += values[step.mover]
            }
        }
    }

    @inlinable func select(_ parent: Int, _ list: [(move: Game.Move, weight: Float)]) -> (move: Game.Move, node: Int) {
        var total: Float = 0, seen: Float = 0, sum: Float = 0
        for item in list {
            total += item.weight
            if let child = nodes[parent].children[item.move] {
                seen += nodes[Int(child)].visits
                sum += nodes[Int(child)].value
            }
        }
        // Uma jogada ainda não vista vale um pouco menos que a média das irmãs.
        let fresh = seen > 0 ? sum / seen - 0.03 : 0.5
        var best = 0, bestNode: Int32 = -1, bestScore = -Float.infinity
        for (index, item) in list.enumerated() {
            var visits: Float = 0, value = fresh, chances: Float = seen
            let child = nodes[parent].children[item.move]
            if let child {
                let node = nodes[Int(child)]
                visits = node.visits
                if visits > 0 { value = node.value / visits }
                chances = node.chances
                nodes[Int(child)].chances += 1
            }
            let score = value + settings.trust * item.weight / total * (chances + 1).squareRoot() / (1 + visits)
            if score > bestScore { (best, bestNode, bestScore) = (index, child ?? -1, score) }
        }
        let move = list[best].move
        if bestNode < 0 {
            bestNode = Int32(nodes.count)
            nodes.append(Node())
            nodes[Int(bestNode)].chances = seen + 1
            nodes[parent].children[move] = bestNode
        }
        return (move, Int(bestNode))
    }

    /// Roda várias árvores em paralelo e soma os votos de cada jogada, da mais votada para a menos.
    ///
    /// Os empates se resolvem por `order`, para a mesma semente dar sempre a mesma jogada. `limit` só corta a busca
    /// em um Mac ocupado demais.
    @inlinable public static func vote(
        root: Game, settings: Settings, trees count: Int, limit: Duration, random: inout SeededGenerator,
        order: (Game.Move, Game.Move) -> Bool
    ) throws -> [Result] {
        let trees = (0..<count).map { _ in PlayoutSearch(root: root, settings: settings, seed: random.next()) }
        let deadline = ContinuousClock.now + limit
        withUnsafeCurrentTask { task in
            nonisolated(unsafe) let (task, trees) = (task, trees)
            DispatchQueue.concurrentPerform(iterations: count) { index in
                trees[index].run { task?.isCancelled ?? false || .now > deadline }
            }
        }
        try Task.checkCancellation()
        var sums: [Game.Move: (visits: Float, value: Float)] = [:]
        for tree in trees {
            for result in tree.results {
                let old = sums[result.move] ?? (0, 0)
                sums[result.move] = (old.visits + result.visits, old.value + result.value * result.visits)
            }
        }
        return sums.map { Result(move: $0, visits: $1.visits, value: $1.visits > 0 ? $1.value / $1.visits : 0) }
            .sorted { $0.visits != $1.visits ? $0.visits > $1.visits : order($0.move, $1.move) }
    }
}
