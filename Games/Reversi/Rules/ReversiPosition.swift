import SearchKit
import SuiteCore

public enum ReversiColor: UInt8, CaseIterable, Codable, Hashable, Sendable {
    /// Começa.
    case black
    case white

    public var opposite: ReversiColor { self == .black ? .white : .black }
    public var name: String { self == .black ? "Pretas" : "Brancas" }
    public var seat: Seat { Seat(Int(rawValue)) }
}

/// O tabuleiro de 8 por 8 em dois mapas de bits, com a casa `linha * 8 + coluna` no bit de mesmo número. Tabuleiros
/// menores usam o canto de cima à esquerda, e `area` diz quais casas existem.
public struct ReversiPosition: Hashable, Sendable {
    public private(set) var black: UInt64
    public private(set) var white: UInt64
    public private(set) var colorToMove: ReversiColor
    /// Todas as casas do tabuleiro.
    let area: UInt64
    /// No reversi antigo cada lado põe as duas primeiras peças no centro, sem virar nenhuma.
    let freeStart: Bool
    /// Vence quem terminar com menos peças.
    let fewestWins: Bool

    public init(side: Int = 8, freeStart: Bool = false, fewestWins: Bool = false) {
        area = Self.area(side: side)
        self.freeStart = freeStart
        self.fewestWins = fewestWins
        colorToMove = .black
        (black, white) = (0, 0)
        guard !freeStart else { return }
        let half = side / 2
        black = Self.bit(half - 1, half) | Self.bit(half, half - 1)
        white = Self.bit(half - 1, half - 1) | Self.bit(half, half)
    }

    /// `nil` se a posição é impossível.
    init?(side: Int, black: UInt64, white: UInt64, colorToMove: ReversiColor, freeStart: Bool, fewestWins: Bool) {
        let area = Self.area(side: side)
        guard black & white == 0, (black | white) & ~area == 0 else { return nil }
        self.area = area
        self.black = black
        self.white = white
        self.colorToMove = colorToMove
        self.freeStart = freeStart
        self.fewestWins = fewestWins
    }

    static func bit(_ row: Int, _ column: Int) -> UInt64 { 1 << UInt64(row * 8 + column) }

    private static func area(side: Int) -> UInt64 {
        (0..<side).reduce(0) { rows, row in (0..<side).reduce(rows) { $0 | bit(row, $1) } }
    }

    public var side: Int { (area & 0xFF).nonzeroBitCount }
    public var size: GridSize { GridSize(rows: side, columns: side) }

    public func color(at point: GridPoint) -> ReversiColor? {
        guard size.contains(point) else { return nil }
        let bit = Self.bit(point.row, point.column)
        return black & bit != 0 ? .black : white & bit != 0 ? .white : nil
    }

    public func count(of color: ReversiColor) -> Int { discs(of: color).nonzeroBitCount }

    @inline(__always) func discs(of color: ReversiColor) -> UInt64 { color == .black ? black : white }
    @inline(__always) var own: UInt64 { discs(of: colorToMove) }
    @inline(__always) var enemy: UInt64 { discs(of: colorToMove.opposite) }
    @inline(__always) var empty: UInt64 { area & ~(black | white) }
    /// As quatro primeiras peças do reversi antigo.
    var isPlacingFree: Bool { freeStart && (black | white).nonzeroBitCount < 4 }
    private var center: UInt64 {
        let half = side / 2
        return Self.bit(half - 1, half - 1) | Self.bit(half - 1, half) | Self.bit(half, half - 1) | Self.bit(half, half)
    }

    // MARK: Jogadas

    private static let notLeft: UInt64 = 0xFEFE_FEFE_FEFE_FEFE
    private static let notRight: UInt64 = 0x7F7F_7F7F_7F7F_7F7F

    /// Anda todas as peças de `bits` uma casa, em uma de oito direções. As bordas não dão a volta.
    @inline(__always) static func step(_ bits: UInt64, _ direction: Int) -> UInt64 {
        switch direction {
        case 0: bits >> 8
        case 1: bits << 8
        case 2: (bits & notLeft) >> 1
        case 3: (bits & notRight) << 1
        case 4: (bits & notLeft) >> 9
        case 5: (bits & notRight) >> 7
        case 6: (bits & notLeft) << 7
        default: (bits & notRight) << 9
        }
    }

    /// Casas em que `own` prende ao menos uma peça.
    @inline(__always) static func moves(_ own: UInt64, _ enemy: UInt64, _ empty: UInt64) -> UInt64 {
        var result: UInt64 = 0
        for direction in 0..<8 {
            var run = step(own, direction) & enemy
            for _ in 0..<5 { run |= step(run, direction) & enemy }
            result |= step(run, direction) & empty
        }
        return result
    }

    /// As peças que viram ao jogar em `bit`.
    @inline(__always) static func flips(_ bit: UInt64, _ own: UInt64, _ enemy: UInt64) -> UInt64 {
        var result: UInt64 = 0
        for direction in 0..<8 {
            var run: UInt64 = 0
            var next = step(bit, direction)
            while next & enemy != 0 {
                run |= next
                next = step(next, direction)
            }
            if next & own != 0 { result |= run }
        }
        return result
    }

    /// Casas em que quem tem a vez pode jogar.
    var legalBits: UInt64 { isPlacingFree ? center & empty : Self.moves(own, enemy, empty) }

    public var legalPoints: [GridPoint] {
        size.points.filter { legalBits & Self.bit($0.row, $0.column) != 0 }
    }

    /// O outro lado ainda pode jogar, então quem não pode passa a vez.
    var opponentCanMove: Bool { Self.moves(enemy, own, empty) != 0 }
    public var isOver: Bool { legalBits == 0 && !opponentCanMove }

    /// Quem venceu uma partida encerrada, ou `nil` no empate.
    public var winner: ReversiColor? {
        let difference = black.nonzeroBitCount - white.nonzeroBitCount
        if difference == 0 { return nil }
        return (difference > 0) != fewestWins ? .black : .white
    }

    @inline(__always) func placing(_ bit: UInt64) -> ReversiPosition {
        let flipped = isPlacingFree ? 0 : Self.flips(bit, own, enemy)
        var next = self
        if colorToMove == .black {
            next.black |= bit | flipped
            next.white &= ~flipped
        } else {
            next.white |= bit | flipped
            next.black &= ~flipped
        }
        next.colorToMove = colorToMove.opposite
        return next
    }

    func passing() -> ReversiPosition {
        var next = self
        next.colorToMove = colorToMove.opposite
        return next
    }
}

// MARK: Busca

extension ReversiPosition: SearchPosition {
    /// Uma casa, ou zero para passar a vez.
    public typealias Move = UInt64

    public var key: UInt64 { mixKey(mixKey(UInt64(colorToMove.rawValue), black), white) }
    public var reversiblePlies: Int { 0 }
    public var isDrawnByCount: Bool { false }
    public var mustPlayNoisy: Bool { false }

    public func generateMoves(into moves: inout [UInt64], noisyOnly: Bool) {
        if noisyOnly { return }
        var bits = legalBits
        if bits == 0 {
            if opponentCanMove { moves.append(0) }
            return
        }
        // Os cantos primeiro e as casas perigosas ao lado deles por último.
        for group in [Self.corners(area), ~(Self.corners(area) | Self.besideCorners(area)), Self.besideCorners(area)] {
            var part = bits & group
            bits &= ~group
            while part != 0 {
                moves.append(part & (0 &- part))
                part &= part &- 1
            }
        }
    }

    public func applying(_ move: UInt64) -> ReversiPosition { move == 0 ? passing() : placing(move) }
    public func isQuiet(_ move: UInt64) -> Bool { move & Self.corners(area) == 0 }
    public static var historySize: Int { 2 * 65 }
    public func historyIndex(_ move: UInt64) -> Int { Int(colorToMove.rawValue) * 65 + move.trailingZeroBitCount }

    /// Cem pontos por peça de diferença, além do limite dos resultados certos.
    public var scoreWithoutMoves: Int {
        let difference = own.nonzeroBitCount - enemy.nonzeroBitCount
        if difference == 0 { return 0 }
        let signed = fewestWins ? -difference : difference
        return signed * 100 + (signed > 0 ? 20_000 : -20_000)
    }

    @inline(__always) static func corners(_ area: UInt64) -> UInt64 {
        area & ~step(area, 2) & ~step(area, 0) | area & ~step(area, 3) & ~step(area, 0)
            | area & ~step(area, 2) & ~step(area, 1) | area & ~step(area, 3) & ~step(area, 1)
    }

    /// As casas vizinhas aos cantos, que costumam entregá-los.
    @inline(__always) static func besideCorners(_ area: UInt64) -> UInt64 {
        let corners = corners(area)
        var result: UInt64 = 0
        for direction in 0..<8 { result |= step(corners, direction) }
        return result & area & ~corners
    }

    public var evaluation: Int {
        let (own, enemy, empty) = (own, enemy, empty)
        let vacant = empty.nonzeroBitCount
        var score = 0

        // Quem tem mais jogadas escolhe; quem tem poucas é forçado a entregar cantos.
        let mine = Self.moves(own, enemy, empty).nonzeroBitCount, theirs = Self.moves(enemy, own, empty).nonzeroBitCount
        score += 100 * (mine - theirs) / (mine + theirs + 2)
        // Peças encostadas em casas vazias dão jogadas ao adversário.
        var around: UInt64 = 0
        for direction in 0..<8 { around |= Self.step(empty, direction) }
        score -= 5 * ((own & around).nonzeroBitCount - (enemy & around).nonzeroBitCount)

        let corners = Self.corners(area)
        score += 90 * ((own & corners).nonzeroBitCount - (enemy & corners).nonzeroBitCount)
        // Só é ruim estar ao lado de um canto enquanto ele está vazio.
        var risky: UInt64 = 0, riskyDiagonal: UInt64 = 0
        let open = corners & empty
        for direction in 0..<4 { risky |= Self.step(open, direction) }
        for direction in 4..<8 { riskyDiagonal |= Self.step(open, direction) }
        score -= 14 * ((own & risky).nonzeroBitCount - (enemy & risky).nonzeroBitCount)
        score -= 32 * ((own & riskyDiagonal).nonzeroBitCount - (enemy & riskyDiagonal).nonzeroBitCount)
        score += 14 * (Self.stable(own, area).nonzeroBitCount - Self.stable(enemy, area).nonzeroBitCount)
        // O número de peças só conta perto do fim.
        if vacant < 14 { score += (own.nonzeroBitCount - enemy.nonzeroBitCount) * (14 - vacant) / 3 }
        return fewestWins ? -score : score
    }

    /// Peças nas bordas ligadas a um canto da mesma cor, que nunca mais viram. É uma estimativa por baixo.
    @inline(__always) private static func stable(_ discs: UInt64, _ area: UInt64) -> UInt64 {
        var result = discs & corners(area)
        guard result != 0 else { return 0 }
        let rows = area & ~step(area, 1) | area & ~step(area, 0)
        let columns = area & ~step(area, 3) | area & ~step(area, 2)
        for _ in 0..<7 {
            result |= (step(result, 2) | step(result, 3)) & discs & rows
            result |= (step(result, 0) | step(result, 1)) & discs & columns
        }
        return result
    }
}
