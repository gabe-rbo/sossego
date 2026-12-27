import SearchKit
import SuiteCore

public enum TrilhaColor: UInt8, CaseIterable, Codable, Hashable, Sendable {
    /// Começa.
    case white
    case black

    public var opposite: TrilhaColor { self == .white ? .black : .white }
    public var name: String { self == .white ? "Brancas" : "Pretas" }
    public var seat: Seat { Seat(Int(rawValue)) }
}

/// Um dos 24 pontos: `anel * 8 + volta`, com o anel de fora no zero e a volta em sentido horário a partir do canto de
/// cima à esquerda. Os cantos são pares e os meios dos lados são ímpares.
public struct TrilhaPoint: Codable, Hashable, Sendable {
    public let index: Int

    public init(_ index: Int) { self.index = index }

    public static let all = (0..<24).map(TrilhaPoint.init)

    /// O lugar em uma grade de 7 por 7.
    public var grid: GridPoint {
        let ring = index / 8, reach = 3 - ring
        let (row, column) = [(-1, -1), (-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0), (1, -1), (0, -1)][index % 8]
        return GridPoint(3 + row * reach, 3 + column * reach)
    }

    public init?(_ grid: GridPoint) {
        guard let found = Self.all.first(where: { $0.grid == grid }) else { return nil }
        self = found
    }

    /// Letra da coluna e número da linha contado de baixo, como em "d2".
    public var name: String { "\(Self.columnName(grid.column))\(7 - grid.row)" }
    public static func columnName(_ column: Int) -> Character { Character(UnicodeScalar(UInt8(97 + column))) }

    var bit: UInt32 { 1 << UInt32(index) }
}

/// Pôr ou mover uma peça e, se ela fechou trilha, as peças tiradas do adversário.
public struct TrilhaMove: Codable, Hashable, Sendable {
    /// -1 quando a peça vem da mão.
    private let origin: Int8
    private let target: Int8
    /// Um bit por ponto.
    let taken: UInt32

    init(origin: Int8, target: Int8, taken: UInt32) {
        self.origin = origin
        self.target = target
        self.taken = taken
    }

    public init(from: TrilhaPoint?, to: TrilhaPoint, taking: Set<TrilhaPoint> = []) {
        self.init(origin: Int8(from?.index ?? -1), target: Int8(to.index), taken: taking.reduce(0) { $0 | $1.bit })
    }

    public var from: TrilhaPoint? { origin < 0 ? nil : TrilhaPoint(Int(origin)) }
    public var to: TrilhaPoint { TrilhaPoint(Int(target)) }
    public var captures: Set<TrilhaPoint> { Set(TrilhaPoint.all.filter { taken & $0.bit != 0 }) }

    @inline(__always) var fromBit: UInt32 { origin < 0 ? 0 : 1 << UInt32(origin) }
    @inline(__always) var toBit: UInt32 { 1 << UInt32(target) }
    /// Para o histórico da busca: 25 origens por 24 destinos.
    @inline(__always) var slot: Int { (Int(origin) + 1) * 24 + Int(target) }
}

/// Como se joga. Cada regra é independente das outras.
public struct TrilhaRuleSet: Codable, Hashable, Sendable {
    /// Doze peças de cada lado e linhas também nas diagonais dos cantos.
    public var hasDiagonals: Bool
    /// Com três peças, pode ir a qualquer ponto vazio.
    public var allowsFlying: Bool
    /// Fechar duas trilhas de uma vez tira duas peças.
    public var doubleTakesTwo: Bool
    /// Peças em trilha só podem ser tiradas se não houver outras.
    public var protectsMills: Bool

    public init(hasDiagonals: Bool = false, allowsFlying: Bool = true, doubleTakesTwo: Bool = false,
                protectsMills: Bool = true) {
        self.hasDiagonals = hasDiagonals
        self.allowsFlying = allowsFlying
        self.doubleTakesTwo = doubleTakesTwo
        self.protectsMills = protectsMills
    }

    public var pieces: Int { hasDiagonals ? 12 : 9 }
}

/// O tabuleiro em dois mapas de 24 bits e as peças que cada lado ainda tem na mão.
public struct TrilhaPosition: Hashable, Sendable {
    public let rules: TrilhaRuleSet
    private(set) var white: UInt32 = 0
    private(set) var black: UInt32 = 0
    private(set) var whiteHand: Int8
    private(set) var blackHand: Int8
    public private(set) var colorToMove: TrilhaColor = .white
    /// Meios-lances seguidos sem pôr nem tirar peça.
    public private(set) var quietPlies = 0

    /// Lances de cada lado sem pôr nem tirar peça que terminam em empate.
    public static let quietMoves = 50

    public init(rules: TrilhaRuleSet = TrilhaRuleSet()) {
        self.rules = rules
        whiteHand = Int8(rules.pieces)
        blackHand = Int8(rules.pieces)
    }

    init(rules: TrilhaRuleSet, white: UInt32, black: UInt32, whiteHand: Int, blackHand: Int, colorToMove: TrilhaColor,
         quietPlies: Int) {
        self.rules = rules
        self.white = white
        self.black = black
        self.whiteHand = Int8(whiteHand)
        self.blackHand = Int8(blackHand)
        self.colorToMove = colorToMove
        self.quietPlies = quietPlies
    }

    // MARK: Consulta

    public func color(at point: TrilhaPoint) -> TrilhaColor? {
        white & point.bit != 0 ? .white : black & point.bit != 0 ? .black : nil
    }

    public func hand(of color: TrilhaColor) -> Int { Int(color == .white ? whiteHand : blackHand) }
    public func onBoard(_ color: TrilhaColor) -> Int { stones(color).nonzeroBitCount }
    public func total(_ color: TrilhaColor) -> Int { hand(of: color) + onBoard(color) }
    public func canFly(_ color: TrilhaColor) -> Bool { rules.allowsFlying && hand(of: color) == 0 && onBoard(color) == 3 }
    public var isPlacing: Bool { hand(of: colorToMove) > 0 }

    /// Pontos que fazem parte de alguma trilha fechada de `color`.
    public func millPoints(_ color: TrilhaColor) -> Set<TrilhaPoint> {
        let bits = inMills(stones(color))
        return Set(TrilhaPoint.all.filter { bits & $0.bit != 0 })
    }

    /// Todas as linhas de três pontos.
    public static func lines(hasDiagonals: Bool) -> [[TrilhaPoint]] {
        let sides = (0..<3).flatMap { ring in
            [0, 2, 4, 6].map { start in (0..<3).map { TrilhaPoint(ring * 8 + (start + $0) % 8) } }
        }
        return sides + (0..<8).filter { hasDiagonals || $0 % 2 == 1 }.map { spoke in
            (0..<3).map { TrilhaPoint($0 * 8 + spoke) }
        }
    }

    /// Os pontos ligados a `point` por uma linha.
    public func neighbors(of point: TrilhaPoint) -> Set<TrilhaPoint> {
        let bits = around(point.bit)
        return Set(TrilhaPoint.all.filter { bits & $0.bit != 0 })
    }

    // MARK: Bits

    static let area: UInt32 = 0xFF_FFFF
    @inline(__always) private static var corners: UInt32 { 0x55_5555 }
    @inline(__always) private static var middles: UInt32 { 0xAA_AAAA }

    @inline(__always) func stones(_ color: TrilhaColor) -> UInt32 { color == .white ? white : black }
    @inline(__always) private var own: UInt32 { stones(colorToMove) }
    @inline(__always) private var enemy: UInt32 { stones(colorToMove.opposite) }
    @inline(__always) var empty: UInt32 { Self.area & ~(white | black) }

    /// O bit de cada ponto passa a ser o do seguinte na volta do anel.
    @inline(__always) private static func ahead(_ bits: UInt32) -> UInt32 { (bits >> 1) & 0x7F_7F7F | (bits << 7) & 0x80_8080 }
    @inline(__always) private static func behind(_ bits: UInt32) -> UInt32 { (bits << 1) & 0xFE_FEFE | (bits >> 7) & 0x01_0101 }
    /// Pontos por onde passam linhas entre os anéis.
    @inline(__always) private var crossing: UInt32 { rules.hasDiagonals ? Self.area : Self.middles }

    @inline(__always) private func around(_ bits: UInt32) -> UInt32 {
        let across = bits & crossing
        return (Self.ahead(bits) | Self.behind(bits) | across << 8 | across >> 8) & Self.area
    }

    /// Ligações entre uma peça de `bits` e um ponto vazio.
    @inline(__always) private func freedom(_ bits: UInt32) -> Int {
        let empty = empty, across = bits & crossing
        return (Self.ahead(bits) & empty).nonzeroBitCount + (Self.behind(bits) & empty).nonzeroBitCount
            + ((across << 8) & empty).nonzeroBitCount + ((across >> 8) & empty).nonzeroBitCount
    }

    /// Começos das trilhas dos lados com um padrão em cada um dos três pontos, e o mesmo para as que cruzam os anéis.
    @inline(__always) private func lines(_ a: UInt32, _ b: UInt32, _ c: UInt32) -> (side: UInt32, cross: UInt32) {
        let next = Self.ahead(b), last = Self.ahead(Self.ahead(c))
        return (a & next & last & Self.corners, a & (b >> 8) & (c >> 16) & crossing & 0xFF)
    }

    @inline(__always) private func inMills(_ bits: UInt32) -> UInt32 {
        let mills = lines(bits, bits, bits)
        let middle = Self.behind(mills.side)
        return mills.side | middle | Self.behind(middle) | mills.cross | mills.cross << 8 | mills.cross << 16
    }

    @inline(__always) private func millCount(_ bits: UInt32) -> Int {
        let mills = lines(bits, bits, bits)
        return mills.side.nonzeroBitCount + mills.cross.nonzeroBitCount
    }

    /// Pontos vazios que completariam uma trilha de `bits`.
    @inline(__always) private func openings(_ bits: UInt32) -> UInt32 {
        let empty = empty
        let first = lines(empty, bits, bits), middle = lines(bits, empty, bits), last = lines(bits, bits, empty)
        return first.side | first.cross | Self.behind(middle.side) | middle.cross << 8
            | Self.behind(Self.behind(last.side)) | last.cross << 16
    }

    /// Quantas trilhas passam por `bit`.
    @inline(__always) private func mills(through bit: UInt32, in bits: UInt32) -> Int { millCount(bits) - millCount(bits & ~bit) }

    /// As peças que podem ser tiradas de `bits`.
    @inline(__always) private func removable(_ bits: UInt32) -> UInt32 {
        guard rules.protectsMills else { return bits }
        let loose = bits & ~inMills(bits)
        return loose == 0 ? bits : loose
    }

    // MARK: Jogadas

    /// Quem tem a vez já perdeu por ter menos de três peças.
    @inline(__always) private var isReduced: Bool { total(colorToMove) < 3 }

    /// - Parameter onlyCaptures: só as que fecham trilha.
    @inline(__always) func forEachMove(onlyCaptures: Bool, _ body: (TrilhaMove) -> Void) {
        guard !isReduced else { return }
        let (own, enemy, empty) = (own, enemy, empty)
        let targets = onlyCaptures ? openings(own) : empty
        guard targets != 0 else { return }
        if isPlacing {
            addMoves(origin: -1, rest: own, targets: targets, enemy: enemy, onlyCaptures, body)
        } else {
            let flies = canFly(colorToMove)
            var origins = own
            while origins != 0 {
                let index = origins.trailingZeroBitCount
                let bit: UInt32 = 1 << UInt32(index)
                origins &= origins - 1
                addMoves(origin: Int8(index), rest: own & ~bit, targets: flies ? targets : targets & around(bit),
                         enemy: enemy, onlyCaptures, body)
            }
        }
    }

    @inline(__always) private func addMoves(
        origin: Int8, rest: UInt32, targets: UInt32, enemy: UInt32, _ onlyCaptures: Bool, _ body: (TrilhaMove) -> Void
    ) {
        var targets = targets
        while targets != 0 {
            let target = targets.trailingZeroBitCount
            let bit: UInt32 = 1 << UInt32(target)
            targets &= targets - 1
            let closed = mills(through: bit, in: rest | bit)
            if closed == 0 || enemy == 0 {
                if !onlyCaptures { body(TrilhaMove(origin: origin, target: Int8(target), taken: 0)) }
                continue
            }
            let takesTwo = rules.doubleTakesTwo && closed > 1 && enemy.nonzeroBitCount > 1
            var first = removable(enemy)
            var seen: [UInt32] = []
            while first != 0 {
                let one = first & (0 &- first)
                first &= first - 1
                guard takesTwo else {
                    body(TrilhaMove(origin: origin, target: Int8(target), taken: one))
                    continue
                }
                // A segunda peça é escolhida depois de a primeira sair, e isso pode soltar uma trilha.
                var second = removable(enemy & ~one)
                while second != 0 {
                    let pair = one | second & (0 &- second)
                    second &= second - 1
                    if !seen.contains(pair) {
                        seen.append(pair)
                        body(TrilhaMove(origin: origin, target: Int8(target), taken: pair))
                    }
                }
            }
        }
    }

    public var legalMoves: [TrilhaMove] {
        var moves: [TrilhaMove] = []
        forEachMove(onlyCaptures: false) { moves.append($0) }
        return moves
    }

    /// Joga sem conferir se é legal.
    @inline(__always) func playing(_ move: TrilhaMove) -> TrilhaPosition {
        var next = self
        if colorToMove == .white {
            next.white = white & ~move.fromBit | move.toBit
            next.black = black & ~move.taken
            if move.fromBit == 0 { next.whiteHand -= 1 }
        } else {
            next.black = black & ~move.fromBit | move.toBit
            next.white = white & ~move.taken
            if move.fromBit == 0 { next.blackHand -= 1 }
        }
        next.quietPlies = move.fromBit == 0 || move.taken != 0 ? 0 : quietPlies + 1
        next.colorToMove = colorToMove.opposite
        return next
    }

    // MARK: Fim

    public enum Loss: String, Codable, Hashable, Sendable {
        /// Sobraram duas peças.
        case reduced
        /// Todas as peças estão presas.
        case blocked
    }

    /// Por que quem tem a vez perdeu, se perdeu.
    @inline(__always) var loss: Loss? {
        if isReduced { return .reduced }
        // Com o tabuleiro cheio é empate.
        if isPlacing || empty == 0 || canFly(colorToMove) { return nil }
        return freedom(own) == 0 ? .blocked : nil
    }

    var isFull: Bool { empty == 0 }
}

// MARK: Busca

extension TrilhaPosition: SearchPosition {
    public typealias Move = TrilhaMove

    public var key: UInt64 {
        let hands = UInt64(whiteHand) << 48 | UInt64(blackHand) << 52 | UInt64(colorToMove.rawValue) << 56
        return mixKey(UInt64(white) | UInt64(black) << 24 | hands, 0)
    }
    public var reversiblePlies: Int { quietPlies }
    public var isDrawnByCount: Bool { quietPlies >= 2 * Self.quietMoves }
    public var mustPlayNoisy: Bool { false }

    public func generateMoves(into moves: inout [TrilhaMove], noisyOnly: Bool) {
        forEachMove(onlyCaptures: noisyOnly) { moves.append($0) }
    }

    public func applying(_ move: TrilhaMove) -> TrilhaPosition { playing(move) }
    public func isQuiet(_ move: TrilhaMove) -> Bool { move.taken == 0 }
    public static var historySize: Int { 2 * 600 }
    public func historyIndex(_ move: TrilhaMove) -> Int { Int(colorToMove.rawValue) * 600 + move.slot }

    public var scoreWithoutMoves: Int { loss == nil ? 0 : -SearchScore.win }

    public var evaluation: Int {
        if loss != nil { return -(SearchScore.decisive - 1) }
        if isFull { return 0 }
        return value(of: colorToMove) - value(of: colorToMove.opposite) + 4
    }

    @inline(__always) private func value(of color: TrilhaColor) -> Int {
        let mine = stones(color), total = total(color)
        let openings = openings(mine)
        // Um ponto que completa uma trilha só serve se alguma peça chega nele.
        let ready = canFly(color) || hand(of: color) > 0 ? openings : openings & around(mine)
        var score = total * 100 + millCount(mine) * 14 + openings.nonzeroBitCount * 10 + ready.nonzeroBitCount * 14
            + freedom(mine) * 4
        // Os cruzamentos têm mais saídas.
        score += (mine & Self.middles & 0x00_FF00).nonzeroBitCount * 5
        if ready.nonzeroBitCount > 1 { score += 30 }
        // Quem chega a três peças está por um fio, mesmo voando.
        if total == 3 { score -= 60 }
        return score
    }
}
