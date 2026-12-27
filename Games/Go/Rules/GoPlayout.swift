import SuiteCore

/// Formas 3x3 em volta de uma casa vazia, em dezesseis bits, como `GoSim.surroundings`.
enum GoShapes {
    /// Se jogar ali costuma valer a pena logo depois de uma jogada vizinha: hane, corte e formas da borda.
    ///
    /// `X` e `O` são as duas cores, `.` vazio, `#` borda, `?` qualquer coisa, `x` e `o` tudo menos aquela cor.
    static let isUrgent: [Bool] = {
        let shapes: [(shape: String, except: [String])] = [
            // Hane: dobrar em volta de uma pedra.
            ("XOX...???", []), ("XO....?.?", []), ("XO?X..x.?", []), ("XOO....?.", []),
            // Corte entre duas pedras.
            ("XO?O.????"  , ["XO?O.O?.?", "XO?O..?O?"]), ("?X?O.Oxxx", []),
            // Na borda.
            ("X.?O.?###", []), ("OX?X.O###", []), ("?X?x.O###", []), ("?XOx.x###", []), ("?OXX.O###", []),
        ]
        var table = [Bool](repeating: false, count: 1 << 16)
        for code in table.indices {
            table[code] = shapes.contains { matches(code, $0.shape) && !$0.except.contains { matches(code, $0) } }
        }
        // Qualquer rotação, reflexo ou troca de cores.
        return table.indices.map { code in symmetries(code).contains { table[$0] || table[swapped($0)] } }
    }()

    private static func matches(_ code: Int, _ shape: String) -> Bool {
        let cells = Array(shape)
        for (place, position) in [0, 1, 2, 3, 5, 6, 7, 8].enumerated() {
            let stone = code >> (place * 2) & 3
            let fits = switch cells[position] {
            case "X": stone == 1
            case "O": stone == 2
            case ".": stone == 0
            case "#": stone == 3
            case "x": stone != 1 && stone != 3
            case "o": stone != 2 && stone != 3
            default: true
            }
            if !fits { return false }
        }
        return true
    }

    /// Troca pretas e brancas.
    static func swapped(_ code: Int) -> Int {
        let isStone = (code ^ code >> 1) & 0x5555
        return code ^ (isStone | isStone << 1)
    }

    static func symmetries(_ code: Int) -> [Int] {
        func turned(_ code: Int) -> Int {
            // As casas em ordem: NO, N, NE, O, L, SO, S, SE. Girar leva cada uma para a seguinte no sentido horário.
            let from = [5, 3, 0, 6, 1, 7, 4, 2]
            return from.enumerated().reduce(0) { $0 | (code >> ($1.element * 2) & 3) << ($1.offset * 2) }
        }
        func mirrored(_ code: Int) -> Int {
            let from = [2, 1, 0, 4, 3, 7, 6, 5]
            return from.enumerated().reduce(0) { $0 | (code >> ($1.element * 2) & 3) << ($1.offset * 2) }
        }
        var all: [Int] = [], current = code
        for _ in 0..<4 {
            all += [current, mirrored(current)]
            current = turned(current)
        }
        return all
    }

    /// Um número pequeno por forma, igual para todas as simetrias. Quem joga é a cor 1.
    static let ids: (table: [UInt16], count: Int) = {
        var numbers: [Int: UInt16] = [:]
        let table = (0..<1 << 16).map { code -> UInt16 in
            let canonical = symmetries(code).min()!
            // Bordas em lugares impossíveis não aparecem no tabuleiro.
            guard isPossible(code) else { return 0 }
            if let number = numbers[canonical] { return number }
            numbers[canonical] = UInt16(numbers.count + 1)
            return UInt16(numbers.count)
        }
        return (table, numbers.count + 1)
    }()

    private static func isPossible(_ code: Int) -> Bool {
        let walls = (0..<8).filter { code >> ($0 * 2) & 3 == 3 }
        let edges = [[0, 1, 2], [2, 4, 7], [5, 6, 7], [0, 3, 5]]
        if walls.isEmpty { return true }
        for a in edges {
            if walls == a { return true }
            for b in edges where Array(Set(a + b)).sorted() == walls && Set(a + b).count == 5 { return true }
        }
        return false
    }
}

/// Joga partidas rápidas até o fim, com bom senso perto da última jogada e ao acaso no resto.
struct GoPlayout: @unchecked Sendable {
    private let urgent: UnsafeMutablePointer<Bool>

    /// Uma tabela só para o programa inteiro.
    static let shared = GoPlayout()

    private init() {
        urgent = .allocate(capacity: 1 << 16)
        urgent.initialize(from: GoShapes.isUrgent, count: 1 << 16)
    }

    /// Joga até os dois passarem. `onPlay` recebe cada jogada e quem a fez.
    func run(_ sim: GoSim, _ dice: inout GoDice, onPlay: (Int, UInt8) -> Void) {
        var passes = 0, left = sim.side * sim.side * 3
        while passes < 2, left > 0 {
            left -= 1
            let move = pick(sim, &dice)
            passes = move == 0 ? passes + 1 : 0
            if move != 0 { onPlay(move, sim.turn) }
            sim.play(move)
        }
    }

    /// Uma jogada razoável, ou zero para passar.
    func pick(_ sim: GoSim, _ dice: inout GoDice) -> Int {
        let me = sim.turn, last = sim.last
        if last != 0, sim.isStone(last) {
            // Capturar a pedra que acabou de se pôr em perigo.
            let chain = sim.chain(last)
            if sim.inAtari(chain), dice.int(below: 16) != 0 {
                let p = sim.lastLiberty(chain)
                if sim.isLegal(p, me) { return p }
            }
            // Salvar um grupo que ela deixou com uma liberdade.
            var rescue = 0
            sim.forNeighbors(last) { near in
                guard rescue == 0, sim.color[near] == me, sim.inAtari(sim.chain(near)) else { return }
                rescue = rescueMove(sim, sim.chain(near), me)
            }
            if rescue != 0, dice.int(below: 16) != 0 { return rescue }
            // Uma forma conhecida ao lado.
            if dice.int(below: 16) != 0 {
                var best = 0, count = 0
                for q in [-sim.stride - 1, -sim.stride, -sim.stride + 1, -1, 1, sim.stride - 1, sim.stride, sim.stride + 1] {
                    let p = last + q
                    guard sim.color[p] == GoSim.empty, urgent[sim.surroundings(p)], sim.isLegal(p, me),
                          !sim.isSelfAtari(p, me) else { continue }
                    count += 1
                    if dice.int(below: count) == 0 { best = p }
                }
                if best != 0 { return best }
            }
        }
        return anyMove(sim, me, &dice)
    }

    /// Capturar quem ameaça ou fugir para onde haja pelo menos duas liberdades.
    private func rescueMove(_ sim: GoSim, _ chain: Int, _ me: UInt8) -> Int {
        var capture = 0
        sim.forStones(chain) { stone in
            guard capture == 0 else { return }
            sim.forNeighbors(stone) { near in
                if capture == 0, sim.color[near] == 3 - me, sim.inAtari(sim.chain(near)) {
                    let p = sim.lastLiberty(sim.chain(near))
                    if sim.isLegal(p, me) { capture = p }
                }
            }
        }
        if capture != 0 { return capture }
        let p = sim.lastLiberty(chain)
        return sim.isLegal(p, me) && !sim.isSelfAtari(p, me) ? p : 0
    }

    private func anyMove(_ sim: GoSim, _ me: UInt8, _ dice: inout GoDice) -> Int {
        let count = sim.emptyCount
        guard count > 0 else { return 0 }
        let start = dice.int(below: count)
        var reserve = 0
        for offset in 0..<count {
            let slot = start + offset, p = Int(sim.empties[slot < count ? slot : slot - count])
            guard sim.isLegal(p, me), !sim.isEye(p, me) else { continue }
            // Pôr o próprio grupo em perigo só se não houver outra coisa, e nunca um grupo grande.
            if sim.isSelfAtari(p, me) {
                if reserve == 0, !losesMany(sim, p, me) { reserve = p }
                continue
            }
            return p
        }
        return reserve
    }

    private func losesMany(_ sim: GoSim, _ p: Int, _ me: UInt8) -> Bool {
        var stones = 0
        sim.forNeighbors(p) { near in if sim.color[near] == me { stones += sim.size(sim.chain(near)) } }
        return stones >= 6
    }
}
