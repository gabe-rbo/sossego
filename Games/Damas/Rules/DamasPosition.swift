import SearchKit
import SuiteCore

public enum DamasColor: UInt8, CaseIterable, Codable, Hashable, Sendable {
    /// Embaixo, andando para cima.
    case white
    /// Em cima, andando para baixo.
    case black

    public var opposite: DamasColor { self == .white ? .black : .white }
    public var name: String { self == .white ? "Brancas" : "Pretas" }
    public var seat: Seat { Seat(Int(rawValue)) }
}

/// Um lance inteiro. Duas sequências que saem da mesma casa, chegam à mesma casa e capturam as mesmas peças são o
/// mesmo lance.
public struct DamasMove: Codable, Hashable, Sendable {
    /// Um bit por casa.
    let captured: UInt64
    private let origin: UInt8
    private let target: UInt8
    /// A pedra termina o lance como dama.
    public let promotes: Bool

    init(from: Int, to: Int, captured: UInt64, promotes: Bool) {
        origin = UInt8(from)
        target = UInt8(to)
        self.captured = captured
        self.promotes = promotes
    }

    @inline(__always) public var from: Int { Int(origin) }
    @inline(__always) public var to: Int { Int(target) }
    @inline(__always) public var isCapture: Bool { captured != 0 }
    public var captureCount: Int { captured.nonzeroBitCount }
    public var capturedSquares: [Int] { (0..<64).filter { captured >> UInt64($0) & 1 != 0 } }
    /// Notação oficial, como `22-18` ou `22x15`.
    public var notation: String { "\(from + 1)\(isCapture ? "x" : "-")\(to + 1)" }
}

/// Peças, vez e contadores. Pequena e sem vetores, para a busca copiar à vontade.
public struct DamasPosition: Hashable, Sendable {
    public let rules: DamasRuleSet
    public private(set) var sideToMove: DamasColor
    var white: UInt64
    var black: UInt64
    var kings: UInt64
    /// Meios-lances seguidos só com damas e sem captura.
    private(set) var kingPlies: UInt8 = 0
    /// Meios-lances desde que um final contado começou.
    private(set) var endgamePlies: UInt8 = 0

    /// Um final com limite próprio de lances.
    enum Endgame { case short, loneKing }

    public init(rules: DamasRuleSet) {
        self.rules = rules
        let geometry = DamasGeometry.of(side: rules.side)
        let pieces = rules.startingRows * geometry.side / 2
        black = (1 << UInt64(pieces)) - 1
        white = black << UInt64(geometry.count - pieces)
        kings = 0
        sideToMove = rules.darkStarts ? .black : .white
    }

    /// `nil` se a posição é impossível.
    init?(rules: DamasRuleSet, white: UInt64, black: UInt64, kings: UInt64, sideToMove: DamasColor) {
        let geometry = DamasGeometry.of(side: rules.side)
        let board: UInt64 = (1 << UInt64(geometry.count)) - 1
        let limit = rules.startingRows * geometry.side / 2
        guard rules.isValid, white & black == 0, (white | black) & ~board == 0, kings & ~(white | black) == 0,
              white.nonzeroBitCount <= limit, black.nonzeroBitCount <= limit,
              white & ~kings & geometry.topRow == 0, black & ~kings & geometry.bottomRow == 0
        else { return nil }
        self.rules = rules
        self.white = white
        self.black = black
        self.kings = kings
        self.sideToMove = sideToMove
    }

    public var geometry: DamasGeometry { .of(side: rules.side) }

    public struct Piece: Hashable, Sendable {
        public let color: DamasColor
        public let isKing: Bool

        public init(color: DamasColor, isKing: Bool) {
            self.color = color
            self.isKing = isKing
        }
    }

    public func piece(at square: Int) -> Piece? {
        let bit: UInt64 = 1 << UInt64(square)
        guard (white | black) & bit != 0 else { return nil }
        return Piece(color: white & bit != 0 ? .white : .black, isKing: kings & bit != 0)
    }

    public func count(of color: DamasColor) -> Int { pieces(of: color).nonzeroBitCount }

    @inline(__always) func pieces(of color: DamasColor) -> UInt64 { color == .white ? white : black }

    // MARK: Lances

    public var legalMoves: [DamasMove] {
        var moves: [DamasMove] = []
        generateMoves(into: &moves, noisyOnly: false)
        return moves
    }

    public func generateMoves(into moves: inout [DamasMove], noisyOnly: Bool) {
        let geometry = geometry
        let own = pieces(of: sideToMove), enemy = pieces(of: sideToMove.opposite)
        let first = moves.count
        var capture = Capture(
            geometry: geometry, rules: rules, enemy: enemy, occupied: 0, isWhite: sideToMove == .white, first: first,
            crownRow: sideToMove == .white ? geometry.topRow : geometry.bottomRow)
        var rest = own
        while rest != 0 {
            let square = rest.trailingZeroBitCount
            rest &= rest &- 1
            // A casa de onde a peça saiu fica vazia durante a captura.
            capture.occupied = (own | enemy) & ~(1 << UInt64(square))
            capture.extend(from: square, at: square, captured: 0, isKing: kings >> UInt64(square) & 1 != 0,
                           promotes: false, into: &moves)
        }
        if noisyOnly || rules.mandatoryCapture && moves.count > first { return }

        let empty = ~(own | enemy)
        rest = own
        while rest != 0 {
            let square = rest.trailingZeroBitCount
            rest &= rest &- 1
            let isKing = kings >> UInt64(square) & 1 != 0
            for direction in isKing ? 0..<4 : sideToMove == .white ? 0..<2 : 2..<4 {
                var target = geometry.neighbor(square, direction)
                while target >= 0, empty >> UInt64(target) & 1 != 0 {
                    let promotes = !isKing && capture.crownRow >> UInt64(target) & 1 != 0
                    moves.append(DamasMove(from: square, to: target, captured: 0, promotes: promotes))
                    guard isKing, rules.flyingKings else { break }
                    target = geometry.neighbor(target, direction)
                }
            }
        }
    }

    /// Procura em profundidade todas as sequências completas de uma peça.
    private struct Capture {
        let geometry: DamasGeometry
        let rules: DamasRuleSet
        let enemy: UInt64
        /// Peças capturadas continuam no caminho até o lance acabar.
        var occupied: UInt64
        let isWhite: Bool
        /// Onde começam os lances desta posição na lista.
        let first: Int
        let crownRow: UInt64
        var most = 0

        mutating func extend(
            from origin: Int, at square: Int, captured: UInt64, isKing: Bool, promotes: Bool,
            into moves: inout [DamasMove]
        ) {
            var continues = false
            for direction in 0..<4 {
                if !isKing, !rules.menCaptureBackward, (direction < 2) != isWhite { continue }
                var target = geometry.neighbor(square, direction)
                if isKing, rules.flyingKings {
                    while target >= 0, occupied >> UInt64(target) & 1 == 0 { target = geometry.neighbor(target, direction) }
                }
                guard target >= 0, (enemy & ~captured) >> UInt64(target) & 1 != 0 else { continue }
                let taken = captured | 1 << UInt64(target)
                var landing = geometry.neighbor(target, direction)
                while landing >= 0, occupied >> UInt64(landing) & 1 == 0 {
                    continues = true
                    let crowns = !isKing && rules.crownsMidCapture && crownRow >> UInt64(landing) & 1 != 0
                    extend(from: origin, at: landing, captured: taken, isKing: isKing || crowns,
                           promotes: promotes || crowns, into: &moves)
                    guard isKing, rules.flyingKings else { break }
                    landing = geometry.neighbor(landing, direction)
                }
            }
            guard !continues, captured != 0 else { return }
            let count = captured.nonzeroBitCount
            if rules.majorityCapture {
                if count < most { return }
                if count > most {
                    moves.removeSubrange(first...)
                    most = count
                }
            }
            let move = DamasMove(
                from: origin, to: square, captured: captured,
                promotes: promotes || !isKing && crownRow >> UInt64(square) & 1 != 0)
            var index = moves.count - 1
            while index >= first {
                if moves[index] == move { return }
                index -= 1
            }
            moves.append(move)
        }
    }

    /// Sem conferir se o lance é legal.
    public func applying(_ move: DamasMove) -> DamasPosition {
        var next = self
        let from: UInt64 = 1 << UInt64(move.from), to: UInt64 = 1 << UInt64(move.to)
        let wasKing = kings & from != 0
        if sideToMove == .white {
            next.white = white & ~from | to
            next.black = black & ~move.captured
        } else {
            next.black = black & ~from | to
            next.white = white & ~move.captured
        }
        next.kings = kings & ~(from | move.captured) | (wasKing || move.promotes ? to : 0)
        next.sideToMove = sideToMove.opposite
        next.kingPlies = wasKing && !move.isCapture ? min(kingPlies, 250) + 1 : 0
        // O final só recomeça a contar quando uma captura o cria ou muda.
        next.endgamePlies = next.endgame == nil || move.isCapture || endgame != next.endgame
            ? 0 : min(endgamePlies, 250) + 1
        return next
    }

    /// As casas em que a peça para, em todas as ordens que dão o mesmo lance. Um passo simples tem só o destino.
    public func routes(of move: DamasMove) -> [[Int]] {
        guard move.isCapture else { return [[move.to]] }
        let geometry = geometry
        let enemy = pieces(of: sideToMove.opposite)
        let occupied = (white | black) & ~(1 << UInt64(move.from))
        let crownRow = sideToMove == .white ? geometry.topRow : geometry.bottomRow
        var routes: [[Int]] = []

        func follow(_ path: [Int], _ taken: UInt64, _ isKing: Bool) {
            let square = path.last ?? move.from
            if taken == move.captured {
                if square == move.to { routes.append(path) }
                return
            }
            for direction in DamasGeometry.directions {
                if !isKing, !rules.menCaptureBackward, (direction < 2) != (sideToMove == .white) { continue }
                var target = geometry.neighbor(square, direction)
                if isKing, rules.flyingKings {
                    while target >= 0, occupied >> UInt64(target) & 1 == 0 { target = geometry.neighbor(target, direction) }
                }
                guard target >= 0, (enemy & move.captured & ~taken) >> UInt64(target) & 1 != 0 else { continue }
                var landing = geometry.neighbor(target, direction)
                while landing >= 0, occupied >> UInt64(landing) & 1 == 0 {
                    let crowns = rules.crownsMidCapture && crownRow >> UInt64(landing) & 1 != 0
                    follow(path + [landing], taken | 1 << UInt64(target), isKing || crowns)
                    guard isKing, rules.flyingKings else { break }
                    landing = geometry.neighbor(landing, direction)
                }
            }
        }
        follow([], 0, kings >> UInt64(move.from) & 1 != 0)
        return routes
    }

    // MARK: Empates por contagem

    var endgame: Endgame? {
        let (ours, theirs) = (white.nonzeroBitCount, black.nonzeroBitCount)
        guard ours + theirs <= 4, white & kings != 0, black & kings != 0 else { return nil }
        if ours <= 2, theirs <= 2 {
            return rules.shortEndgames && ours + theirs - kings.nonzeroBitCount <= 1 ? .short : nil
        }
        return rules.loneKingLimit > 0 ? .loneKing : nil
    }

    var isKingMoveDraw: Bool { Int(kingPlies) >= 2 * Int(rules.kingMoveLimit) }

    var isEndgameDraw: Bool {
        switch endgame {
        case nil: false
        case .short: endgamePlies >= 10
        case .loneKing: Int(endgamePlies) >= 2 * Int(rules.loneKingLimit)
        }
    }
}

// MARK: Busca

extension DamasPosition: SearchPosition {
    public var key: UInt64 {
        mixKey(mixKey(mixKey(UInt64(sideToMove.rawValue), white), black), kings)
    }

    public var reversiblePlies: Int { Int(kingPlies) }
    public var isDrawnByCount: Bool { isKingMoveDraw || isEndgameDraw }
    public var mustPlayNoisy: Bool { rules.mandatoryCapture }
    public var scoreWithoutMoves: Int { rules.fewestWins ? SearchScore.win : -SearchScore.win }
    public func isQuiet(_ move: DamasMove) -> Bool { !move.isCapture && !move.promotes }
    public static var historySize: Int { 2 * 64 * 64 }
    public func historyIndex(_ move: DamasMove) -> Int {
        (Int(sideToMove.rawValue) * 64 + move.from) * 64 + move.to
    }

    public var evaluation: Int { rules.fewestWins ? giveawayEvaluation : usualEvaluation }

    /// No perde-ganha cada pedra pesa contra quem a tem. A dama ajuda: escolhe onde se entregar. Os pesos vêm de partidas
    /// do computador contra ele mesmo.
    private var giveawayEvaluation: Int {
        func cost(_ pieces: UInt64) -> Int {
            100 * ((pieces & ~kings).nonzeroBitCount - (pieces & kings).nonzeroBitCount)
        }
        let balance = cost(black) - cost(white)
        return sideToMove == .white ? balance : -balance
    }

    private var usualEvaluation: Int {
        let geometry = geometry
        func value(_ pieces: UInt64, flipped: Bool) -> Int {
            var total = 0
            var rest = pieces
            while rest != 0 {
                let square = rest.trailingZeroBitCount
                rest &= rest &- 1
                let index = flipped ? geometry.count - 1 - square : square
                if kings >> UInt64(square) & 1 != 0 {
                    total += (rules.flyingKings ? 300 : 145) + Int(geometry.kingValues[index])
                } else {
                    total += 100 + Int(geometry.menValues[index])
                }
            }
            return total
        }
        let (ours, theirs) = (value(white, flipped: false), value(black, flipped: true))
        var balance = ours - theirs
        // Com vantagem, trocar peças aproxima da vitória.
        balance += balance * 40 / max(1, ours + theirs) * 4
        if rules.flyingKings, geometry.side == 8 || white.nonzeroBitCount + black.nonzeroBitCount <= 5 {
            // Uma dama sozinha na diagonal maior quase nunca é presa.
            let weak = balance > 0 ? black : white
            if weak.nonzeroBitCount == 1, weak & kings & geometry.mainDiagonal != 0,
               (white | black).nonzeroBitCount <= 4 { balance /= 8 }
        }
        return sideToMove == .white ? balance : -balance
    }
}

// MARK: Notação e arquivo

extension DamasPosition: Codable {
    /// Notação das damas, como `W:W21,K30:B5,K7`: a vez, as brancas e as pretas, com `K` antes das damas.
    public init?(_ text: String, rules: DamasRuleSet) {
        let parts = text.filter { $0 != " " && $0 != "." }.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == "W" || parts[0] == "B" else { return nil }
        var sides: [Character: UInt64] = [:]
        var kings: UInt64 = 0
        for part in parts[1...] {
            guard let color = part.first, color == "W" || color == "B", sides[color] == nil else { return nil }
            sides[color] = 0
            for item in part.dropFirst().split(separator: ",") {
                let isKing = item.hasPrefix("K")
                guard let number = Int(isKing ? item.dropFirst() : item), (1...50).contains(number) else { return nil }
                sides[color]! |= 1 << UInt64(number - 1)
                if isKing { kings |= 1 << UInt64(number - 1) }
            }
        }
        self.init(rules: rules, white: sides["W"] ?? 0, black: sides["B"] ?? 0, kings: kings,
                  sideToMove: parts[0] == "W" ? .white : .black)
    }

    public var notation: String {
        func list(_ color: DamasColor) -> String {
            (0..<geometry.count).filter { piece(at: $0)?.color == color }
                .map { (piece(at: $0)!.isKing ? "K" : "") + "\($0 + 1)" }.joined(separator: ",")
        }
        return "\(sideToMove == .white ? "W" : "B"):W\(list(.white)):B\(list(.black))"
    }

    private enum CodingKeys: CodingKey { case rules, pieces, kingPlies, endgamePlies }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rules = try container.decode(DamasRuleSet.self, forKey: .rules)
        guard rules.isValid, let position = DamasPosition(
            try container.decode(String.self, forKey: .pieces), rules: rules)
        else {
            throw DecodingError.dataCorruptedError(forKey: .pieces, in: container, debugDescription: "Posição impossível")
        }
        self = position
        kingPlies = try container.decode(UInt8.self, forKey: .kingPlies)
        endgamePlies = try container.decode(UInt8.self, forKey: .endgamePlies)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rules, forKey: .rules)
        try container.encode(notation, forKey: .pieces)
        try container.encode(kingPlies, forKey: .kingPlies)
        try container.encode(endgamePlies, forKey: .endgamePlies)
    }
}
