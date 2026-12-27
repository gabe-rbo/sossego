import SuiteCore

/// Paciência de tirar pares de peças livres iguais até limpar a mesa.
///
/// Toda distribuição tem solução por construção: as figuras são postas nos pares de uma ordem de retirada
/// que as próprias regras aceitam. Essa ordem fica guardada em `State.solution`.
public enum MahjongRules: GameRules {
    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    /// Figuras diferentes. Cada uma em jogo aparece quatro vezes.
    public static let faceCount = 36
    /// Tentativas de desmontar a disposição antes de desistir.
    static let attempts = 1_000

    public struct Options: Codable, Hashable, Sendable {
        public var layout: MahjongLayout

        public init(layout: MahjongLayout = .tortoise) {
            self.layout = layout
        }
    }

    public enum Move: Codable, Equatable, Sendable {
        /// Tira duas peças livres com a mesma figura, pelos índices em `MahjongLayout.spots`.
        case remove(Int, Int)
    }

    public struct State: Codable, Equatable, Sendable {
        public let options: Options
        /// A figura em cada posição da disposição, ou `nil` se a peça já saiu.
        public internal(set) var faces: [Int?]
        /// Uma ordem que limpa a mesa do começo ao fim, em pares seguidos.
        public let solution: [Int]

        /// Posição montada à mão, para testes. Recusa figuras em número ímpar.
        public init?(options: Options, faces: [Int?], solution: [Int] = []) {
            guard faces.count == options.layout.tileCount else { return nil }
            let groups = Dictionary(grouping: faces.compactMap { $0 }) { $0 }
            guard groups.allSatisfy({ (0..<MahjongRules.faceCount).contains($0.key) && $0.value.count % 2 == 0 }),
                  solution.allSatisfy(faces.indices.contains), solution.count % 2 == 0
            else { return nil }
            (self.options, self.faces, self.solution) = (options, faces, solution)
        }

        public var remaining: Int { faces.reduce(0) { $0 + ($1 == nil ? 0 : 1) } }

        public func isFree(_ index: Int) -> Bool {
            options.layout.geometry.isFree(index) { faces[$0] != nil }
        }

        /// As peças livres, na ordem da disposição.
        public var freeTiles: [Int] { faces.indices.filter(isFree) }
    }

    public static func newGame(options: Options, seed: UInt64) throws -> State {
        var random = SeededGenerator(seed: seed)
        let geometry = options.layout.geometry
        let count = geometry.spots.count
        for _ in 0..<attempts {
            try Task.checkCancellation()
            guard let order = removalOrder(geometry, random: &random) else { continue }
            // Cada figura vai em dois pares: quatro peças iguais.
            let chosen = random.shuffled(0..<faceCount).prefix(count / 4)
            let pairs = random.shuffled(chosen.flatMap { [$0, $0] })
            var faces = [Int?](repeating: nil, count: count)
            for (pair, face) in pairs.enumerated() {
                faces[order[2 * pair]] = face
                faces[order[2 * pair + 1]] = face
            }
            return State(options: options, faces: faces, solution: order)!
        }
        // Não acontece com as disposições do jogo, o que os testes conferem.
        throw NoLayout()
    }

    struct NoLayout: Error {}

    /// Desmonta a disposição tirando duas peças livres ao acaso de cada vez, ou `nil` se sobrar uma sozinha.
    static func removalOrder(_ geometry: MahjongGeometry, random: inout SeededGenerator) -> [Int]? {
        var present = [Bool](repeating: true, count: geometry.spots.count)
        var order: [Int] = []
        order.reserveCapacity(present.count)
        while order.count < present.count {
            var free = present.indices.filter { index in geometry.isFree(index) { present[$0] } }
            guard free.count >= 2 else { return nil }
            for _ in 0..<2 {
                let index = free.remove(at: random.int(below: free.count))
                present[index] = false
                order.append(index)
            }
        }
        return order
    }

    public static func applying(_ move: Move, to state: State) -> State? {
        switch move {
        case .remove(let a, let b):
            guard a != b, state.faces.indices.contains(a), state.faces.indices.contains(b),
                  state.isFree(a), state.isFree(b), state.faces[a] == state.faces[b]
            else { return nil }
            var next = state
            next.faces[a] = nil
            next.faces[b] = nil
            return next
        }
    }

    public static func status(of state: State) -> GameStatus {
        state.faces.allSatisfy { $0 == nil } ? .finished(.solved) : .playing
    }

    /// Todos os pares que dá para tirar agora.
    public static func legalMoves(in state: State) -> [Move] {
        let free = state.freeTiles
        return free.indices.flatMap { i in
            free[(i + 1)...].compactMap { state.faces[free[i]] == state.faces[$0] ? .remove(free[i], $0) : nil }
        }
    }
}

// MARK: Cursor do teclado

extension MahjongRules {
    /// As peças livres na ordem de leitura, por onde passam as setas para os lados.
    static func readingOrder(_ state: State) -> [Int] {
        let spots = state.options.layout.spots
        return state.freeTiles.sorted { (spots[$0].y, spots[$0].x, -spots[$0].z) < (spots[$1].y, spots[$1].x, -spots[$1].z) }
    }

    /// Para onde o cursor vai. Para os lados, percorre todas as peças livres em voltas; para cima e para baixo,
    /// pula para a fileira mais próxima. Sem destino, fica onde está.
    public static func freeTile(from index: Int, toward direction: GridDirection, in state: State) -> Int {
        let spots = state.options.layout.spots
        let order = readingOrder(state)
        guard let position = order.firstIndex(of: index) else { return order.first ?? index }
        let here = spots[index]
        func nearest(_ isAhead: (MahjongSpot) -> Bool) -> Int {
            order.filter { isAhead(spots[$0]) }.min {
                (abs(spots[$0].y - here.y), abs(spots[$0].x - here.x)) < (abs(spots[$1].y - here.y), abs(spots[$1].x - here.x))
            } ?? index
        }
        switch direction {
        case .left: return order[(position + order.count - 1) % order.count]
        case .right: return order[(position + 1) % order.count]
        case .up: return nearest { $0.y < here.y }
        case .down: return nearest { $0.y > here.y }
        }
    }

    /// A peça livre mais perto de uma posição, para quando a do cursor sai da mesa.
    public static func nearestFreeTile(to index: Int, in state: State) -> Int? {
        let spots = state.options.layout.spots
        let here = spots[index]
        func distance(_ other: Int) -> Int {
            abs(spots[other].x - here.x) + abs(spots[other].y - here.y)
        }
        return state.freeTiles.min { distance($0) < distance($1) }
    }
}
