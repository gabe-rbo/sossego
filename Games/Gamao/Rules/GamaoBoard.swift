import SuiteCore

public enum GamaoPlayer: UInt8, CaseIterable, Codable, Hashable, Sendable {
    /// Peças claras.
    case light
    /// Peças escuras.
    case dark

    public var opposite: GamaoPlayer { self == .light ? .dark : .light }
    public var name: String { self == .light ? "Claras" : "Escuras" }
    public var seat: Seat { Seat(Int(rawValue)) }

    public init?(seat: Seat) {
        guard let player = GamaoPlayer(rawValue: UInt8(clamping: seat.index)) else { return nil }
        self = player
    }
}

/// Andar com uma peça o número de casas de um dado.
///
/// Cada lado conta as casas do seu ponto de vista: sai da 24, anda até a 1 e retira a peça na 0. A barra é a 25. A
/// casa `p` de um lado é a `25 - p` do outro.
public struct GamaoStep: Codable, Hashable, Sendable {
    public let from: Int
    public let die: Int

    public init(from: Int, die: Int) {
        self.from = from
        self.die = die
    }

    /// Zero quando a peça sai do tabuleiro.
    public var to: Int { max(0, from - die) }
    public static let bar = 25
}

/// As peças vistas por um dos lados. Pequena, para o computador copiar à vontade.
struct GamaoDuel: Hashable, Sendable {
    /// Quantas peças há em cada casa: 0 são as retiradas, 25 é a barra. O resto não é usado.
    typealias Side = SIMD32<Int8>

    var mine: Side
    var theirs: Side

    static let checkers = 15

    static let start: Side = {
        var side = Side(repeating: 0)
        (side[24], side[13], side[8], side[6]) = (2, 5, 3, 5)
        return side
    }()

    var flipped: GamaoDuel { GamaoDuel(mine: theirs, theirs: mine) }

    /// Casa mais atrasada com peça minha, ou 0.
    @inline(__always) var rearmost: Int {
        var point = 25
        while point > 0, mine[point] == 0 { point -= 1 }
        return point
    }

    @inline(__always) func isLegal(_ from: Int, _ die: Int, rearmost: Int) -> Bool {
        guard mine[from] > 0, rearmost < 25 || from == 25 else { return false }
        let to = from - die
        if to > 0 { return theirs[25 - to] <= 1 }
        // Só retira com todas em casa; um dado maior que o preciso serve apenas para a peça mais atrasada.
        return rearmost <= 6 && (to == 0 || from == rearmost)
    }

    @inline(__always) func after(_ from: Int, _ die: Int) -> GamaoDuel {
        var next = self
        next.mine[from] -= 1
        let to = max(0, from - die)
        next.mine[to] += 1
        if to > 0, next.theirs[25 - to] == 1 {
            next.theirs[25 - to] = 0
            next.theirs[25] += 1
        }
        return next
    }

    /// Quantos dos dados dá para usar, no máximo.
    func usable(_ dice: [Int]) -> Int {
        guard !dice.isEmpty else { return 0 }
        let rear = rearmost
        var best = 0
        for (index, die) in dice.enumerated() where index == 0 || die != dice[index - 1] {
            var rest = dice
            rest.remove(at: index)
            for from in stride(from: rear, to: 0, by: -1) where isLegal(from, die, rearmost: rear) {
                best = max(best, 1 + after(from, die).usable(rest))
                if best == dice.count { return best }
            }
        }
        return best
    }

    /// Os passos que ainda permitem usar o maior número possível de dados. Se só um dos dois puder ser usado, vale o
    /// maior que tiver jogada.
    func legalSteps(_ dice: [Int]) -> [GamaoStep] {
        let most = usable(dice)
        guard most > 0 else { return [] }
        let rear = rearmost
        var steps: [GamaoStep] = []
        for (index, die) in dice.enumerated() where index == 0 || die != dice[index - 1] {
            var rest = dice
            rest.remove(at: index)
            for from in stride(from: rear, to: 0, by: -1) where isLegal(from, die, rearmost: rear) {
                if 1 + after(from, die).usable(rest) == most { steps.append(GamaoStep(from: from, die: die)) }
            }
        }
        if most == 1, dice.count == 2, dice[0] != dice[1], let highest = steps.map(\.die).max() {
            steps.removeAll { $0.die != highest }
        }
        return steps
    }

    /// Cada posição a que os dados podem levar, uma vez só, com o primeiro passo de um caminho até ela. Vazio se
    /// não há jogada.
    func plays(_ dice: [Int]) -> [(result: GamaoDuel, first: GamaoStep)] {
        var results: [(result: GamaoDuel, first: GamaoStep)] = []
        var keys: [Int] = []
        var most = 1

        func add(_ duel: GamaoDuel, _ first: GamaoStep, used: Int) {
            guard used >= most else { return }
            if used > most {
                most = used
                results.removeAll(keepingCapacity: true)
                keys.removeAll(keepingCapacity: true)
            }
            let key = duel.hashValue
            for (index, other) in keys.enumerated() where other == key && results[index].result == duel { return }
            keys.append(key)
            results.append((duel, first))
        }

        if dice.count >= 2, dice[0] == dice[1] {
            // Com dados iguais a ordem não importa, então basta andar sempre da casa mais atrasada para a frente.
            func follow(_ duel: GamaoDuel, _ highest: Int, _ used: Int, _ first: GamaoStep?) {
                if used < dice.count {
                    let rear = duel.rearmost
                    for from in stride(from: min(highest, rear), to: 0, by: -1)
                    where duel.isLegal(from, dice[0], rearmost: rear) {
                        follow(duel.after(from, dice[0]), from, used + 1, first ?? GamaoStep(from: from, die: dice[0]))
                    }
                }
                if let first { add(duel, first, used: used) }
            }
            follow(self, 25, 0, nil)
            return results
        }

        let rear = rearmost
        for (index, die) in dice.enumerated() {
            for from in stride(from: rear, to: 0, by: -1) where isLegal(from, die, rearmost: rear) {
                let step = GamaoStep(from: from, die: die), next = after(from, die)
                add(next, step, used: 1)
                guard dice.count == 2 else { continue }
                let other = dice[1 - index], nextRear = next.rearmost
                for second in stride(from: nextRear, to: 0, by: -1) where next.isLegal(second, other, rearmost: nextRear) {
                    add(next.after(second, other), step, used: 2)
                }
            }
        }
        if most == 1, dice.count == 2, let highest = results.map(\.first.die).max() {
            results.removeAll { $0.first.die != highest }
        }
        return results
    }

    /// Casas que faltam andar para retirar tudo.
    var pips: Int { (1...25).reduce(0) { $0 + $1 * Int(mine[$1]) } }

    /// 1 vitória simples, 2 gammon, 3 backgammon, se eu já retirei tudo; 0 se não.
    var winPoints: Int {
        guard mine[0] == Self.checkers else { return 0 }
        if theirs[0] > 0 { return 1 }
        return (19...25).contains { theirs[$0] > 0 } ? 3 : 2
    }
}

/// O tabuleiro dos dois lados.
public struct GamaoBoard: Hashable, Sendable {
    private var light: GamaoDuel.Side
    private var dark: GamaoDuel.Side

    public static let start = GamaoBoard(light: GamaoDuel.start, dark: GamaoDuel.start)

    private init(light: GamaoDuel.Side, dark: GamaoDuel.Side) {
        self.light = light
        self.dark = dark
    }

    /// `points[p]` peças na casa `p` de cada lado; as que faltam para 15 já foram retiradas. `nil` se impossível.
    public init?(light: [Int: Int], dark: [Int: Int]) {
        func side(_ points: [Int: Int]) -> GamaoDuel.Side? {
            var side = GamaoDuel.Side(repeating: 0)
            for (point, count) in points {
                guard (1...25).contains(point), (0...GamaoDuel.checkers).contains(count) else { return nil }
                side[point] = Int8(count)
            }
            let total = points.values.reduce(0, +)
            guard total <= GamaoDuel.checkers else { return nil }
            side[0] = Int8(GamaoDuel.checkers - total)
            return side
        }
        guard let light = side(light), let dark = side(dark),
              (1...24).allSatisfy({ light[$0] == 0 || dark[25 - $0] == 0 }) else { return nil }
        self.init(light: light, dark: dark)
    }

    /// Peças de um lado em uma casa dele. 0 são as retiradas, 25 é a barra.
    public func count(_ player: GamaoPlayer, at point: Int) -> Int {
        Int(player == .light ? light[point] : dark[point])
    }

    public func pips(_ player: GamaoPlayer) -> Int { duel(for: player).pips }

    func duel(for player: GamaoPlayer) -> GamaoDuel {
        player == .light ? GamaoDuel(mine: light, theirs: dark) : GamaoDuel(mine: dark, theirs: light)
    }

    init(_ duel: GamaoDuel, for player: GamaoPlayer) {
        self = player == .light
            ? GamaoBoard(light: duel.mine, dark: duel.theirs) : GamaoBoard(light: duel.theirs, dark: duel.mine)
    }

    /// Se a peça na casa de chegada seria mandada para a barra.
    public func hits(_ step: GamaoStep, by player: GamaoPlayer) -> Bool {
        step.to > 0 && count(player.opposite, at: 25 - step.to) == 1
    }
}

extension GamaoBoard: Codable {
    private enum CodingKeys: CodingKey { case light, dark }

    /// As 26 contagens de cada lado, das retiradas até a barra.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func side(_ key: CodingKeys) throws -> [Int: Int] {
            let list = try container.decode([Int].self, forKey: key)
            guard list.count == 26, list.reduce(0, +) == GamaoDuel.checkers else {
                throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "Peças demais ou de menos")
            }
            return Dictionary(uniqueKeysWithValues: (1...25).map { ($0, list[$0]) })
        }
        guard let board = GamaoBoard(light: try side(.light), dark: try side(.dark)) else {
            throw DecodingError.dataCorruptedError(forKey: .light, in: container, debugDescription: "Posição impossível")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode((0...25).map { Int(light[$0]) }, forKey: .light)
        try container.encode((0...25).map { Int(dark[$0]) }, forKey: .dark)
    }
}
