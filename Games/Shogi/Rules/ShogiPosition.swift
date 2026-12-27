import SearchKit

typealias SquareSet = UInt128

/// Tabelas prontas de alcance, em memória fixa para a busca não contar referências.
struct ShogiTables: @unchecked Sendable {
    static let shared = ShogiTables()

    /// Casas a um passo: por cor e peça (`código * 81 + casa`).
    let steps: UnsafePointer<SquareSet>
    /// Direções em que a peça desliza, um bit por direção.
    let slides: UnsafePointer<UInt8>
    /// Casas de uma direção até a borda (`direção * 81 + casa`).
    let rays: UnsafePointer<SquareSet>
    /// De uma casa a outra na mesma reta, a direção; 8 se não há reta.
    let directions: UnsafePointer<UInt8>
    /// As casas de onde algo a um passo, cavalos incluídos, alcança esta.
    let near: UnsafePointer<SquareSet>
    let keys: UnsafePointer<UInt64>
    let handKeys: UnsafePointer<UInt64>

    /// Para cima, para a esquerda, e as opostas quatro posições depois.
    static let moves = [(-1, 0), (0, -1), (-1, -1), (-1, 1), (1, 0), (0, 1), (1, 1), (1, -1)]
    static let files = (0..<9).map { file in (0..<9).reduce(SquareSet(0)) { $0 | 1 << SquareSet($1 * 9 + file) } }
    static let ranks = (0..<9).map { rank in SquareSet(0x1FF) << SquareSet(rank * 9) }

    private init() {
        func make<T>(_ values: [T]) -> UnsafePointer<T> {
            let memory = UnsafeMutablePointer<T>.allocate(capacity: values.count)
            memory.initialize(from: values, count: values.count)
            return UnsafePointer(memory)
        }
        func bit(_ row: Int, _ column: Int) -> SquareSet {
            (0..<9).contains(row) && (0..<9).contains(column) ? 1 << SquareSet(row * 9 + column) : 0
        }
        let gold = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, 0)]
        let straight = [(-1, 0), (0, -1), (0, 1), (1, 0)], diagonal = [(-1, -1), (-1, 1), (1, -1), (1, 1)]
        var steps = Array(repeating: SquareSet(0), count: 32 * 81)
        var slides = Array(repeating: UInt8(0), count: 32)
        for kind in ShogiKind.allCases {
            let pattern: [(Int, Int)] = switch kind {
            case .pawn: [(-1, 0)]
            case .knight: [(-2, -1), (-2, 1)]
            case .silver: diagonal + [(-1, 0)]
            case .gold, .tokin, .promotedLance, .promotedKnight, .promotedSilver: gold
            case .king: straight + diagonal
            case .horse: straight
            case .dragon: diagonal
            case .lance, .bishop, .rook: []
            }
            for color in 0..<2 {
                let sign = color == 0 ? 1 : -1, code = kind.rawValue | color << 4
                for square in 0..<81 {
                    for (row, column) in pattern { steps[code * 81 + square] |= bit(square / 9 + sign * row, square % 9 + column) }
                }
                slides[code] = switch kind {
                case .lance: color == 0 ? 1 : 1 << 4
                case .bishop, .horse: 0b1100_1100
                case .rook, .dragon: 0b0011_0011
                default: 0
                }
            }
        }
        var rays = Array(repeating: SquareSet(0), count: 8 * 81)
        var directions = Array(repeating: UInt8(8), count: 81 * 81)
        for (direction, move) in Self.moves.enumerated() {
            for square in 0..<81 {
                var (row, column) = (square / 9 + move.0, square % 9 + move.1)
                while (0..<9).contains(row), (0..<9).contains(column) {
                    rays[direction * 81 + square] |= bit(row, column)
                    directions[square * 81 + row * 9 + column] = UInt8(direction)
                    (row, column) = (row + move.0, column + move.1)
                }
            }
        }
        let king = ShogiKind.king.rawValue, knight = ShogiKind.knight.rawValue
        near = make((0..<81).map { steps[king * 81 + $0] | steps[knight * 81 + $0] | steps[(knight | 16) * 81 + $0] })
        self.steps = make(steps)
        self.slides = make(slides)
        self.rays = make(rays)
        self.directions = make(directions)
        keys = make((0..<32 * 81).map { mixKey(0x5406_1001, UInt64($0)) })
        handKeys = make((0..<16 * 32).map { mixKey(0x5406_1002, UInt64($0)) })
    }
}

extension SquareSet {
    @inline(__always) init(square: Int) { self = 1 << SquareSet(truncatingIfNeeded: square) }
    @inline(__always) var first: Int { trailingZeroBitCount }
    @inline(__always) func has(_ square: Int) -> Bool { self >> SquareSet(truncatingIfNeeded: square) & 1 == 1 }
    @inline(__always) mutating func popFirst() -> Int {
        let square = trailingZeroBitCount
        self &= self &- 1
        return square
    }
}

/// O tabuleiro, as mãos e a vez. Pequena e sem vetores: a busca copia uma por lance.
public struct ShogiPosition: Sendable {
    static let empty: UInt8 = 15

    private(set) var board: InlineArray<81, UInt8> = .init(repeating: empty)
    private(set) var pieces: InlineArray<2, SquareSet> = .init(repeating: 0)
    /// Peças na mão: `cor * 8 + tipo`.
    private(set) var hands: InlineArray<16, UInt8> = .init(repeating: 0)
    /// Colunas com peão não promovido, um bit por coluna.
    private(set) var pawnFiles: InlineArray<2, UInt16> = .init(repeating: 0)
    /// 81 quando não há rei, o que só acontece durante a montagem.
    private(set) var kings: InlineArray<2, UInt8> = .init(repeating: 81)
    public private(set) var side: ShogiColor = .black
    private(set) var key: UInt64 = 0
    /// Quem dá xeque ao rei de quem joga, e quem não pode sair da frente dele.
    private(set) var checkers: SquareSet = 0
    private(set) var pinned: SquareSet = 0

    private init() {}

    @inline(__always) var occupied: SquareSet { pieces[0] | pieces[1] }
    public var isInCheck: Bool { checkers != 0 }

    public func piece(at square: ShogiSquare) -> ShogiPiece? { ShogiPiece(code: board[square.index]) }
    public func hand(_ color: ShogiColor, _ kind: ShogiKind) -> Int { Int(hands[color.rawValue * 8 + kind.rawValue]) }
    public func kingSquare(_ color: ShogiColor) -> ShogiSquare { ShogiSquare(index: Int(kings[color.rawValue])) }
    /// As peças do tabuleiro, por casa.
    public var placed: [(square: ShogiSquare, piece: ShogiPiece)] {
        ShogiSquare.all.compactMap { square in piece(at: square).map { (square, $0) } }
    }

    // MARK: Montar

    @inline(__always) private mutating func place(_ code: Int, at square: Int) {
        let color = code >> 4
        board[square] = UInt8(truncatingIfNeeded: code)
        pieces[color] |= SquareSet(square: square)
        key ^= ShogiTables.shared.keys[code * 81 + square]
        if code & 15 == 0 { pawnFiles[color] |= 1 << UInt16(truncatingIfNeeded: square % 9) }
        if code & 15 == 7 { kings[color] = UInt8(truncatingIfNeeded: square) }
    }

    @inline(__always) private mutating func lift(_ square: Int) -> Int {
        let code = Int(board[square]), color = code >> 4
        board[square] = Self.empty
        pieces[color] &= ~SquareSet(square: square)
        key ^= ShogiTables.shared.keys[code * 81 + square]
        if code & 15 == 0 { pawnFiles[color] &= ~(1 << UInt16(truncatingIfNeeded: square % 9)) }
        return code
    }

    @inline(__always) private mutating func changeHand(_ color: Int, _ kind: Int, by amount: Int) {
        let slot = color * 8 + kind
        key ^= ShogiTables.shared.handKeys[slot * 32 + Int(hands[slot])]
        hands[slot] = UInt8(truncatingIfNeeded: Int(hands[slot]) + amount)
        key ^= ShogiTables.shared.handKeys[slot * 32 + Int(hands[slot])]
    }

    @inline(__always) private mutating func passTurn() {
        side = side.opposite
        key ^= 0x9E37_79B9_7F4A_7C15
        findChecks()
    }

    // MARK: Ataques

    /// A primeira peça a partir de `square` em uma direção, ou 81.
    @inline(__always) private static func blocker(_ direction: Int, _ square: Int, _ occupied: SquareSet) -> Int {
        let line = ShogiTables.shared.rays[direction * 81 + square] & occupied
        if line == 0 { return 81 }
        return direction < 4 ? 127 - line.leadingZeroBitCount : line.trailingZeroBitCount
    }

    @inline(__always) func reach(_ code: Int, from square: Int, _ occupied: SquareSet) -> SquareSet {
        let tables = ShogiTables.shared
        var result = tables.steps[code * 81 + square]
        var slides = tables.slides[code]
        while slides != 0 {
            let direction = slides.trailingZeroBitCount
            slides &= slides &- 1
            let stop = Self.blocker(direction, square, occupied)
            let ray = tables.rays[direction * 81 + square]
            result |= stop == 81 ? ray : ray & ~tables.rays[direction * 81 + stop]
        }
        return result
    }

    @inline(__always) func isAttacked(_ square: Int, by color: Int, _ occupied: SquareSet) -> Bool {
        let tables = ShogiTables.shared
        var near = tables.near[square] & pieces[color] & occupied
        while near != 0 {
            let from = near.popFirst()
            if tables.steps[Int(board[from]) * 81 + from].has(square) { return true }
        }
        for direction in 0..<8 {
            let stop = Self.blocker(direction, square, occupied)
            // Olhando de lá para cá, a direção é a oposta.
            if stop < 81, pieces[color].has(stop), tables.slides[Int(board[stop])] >> UInt8((direction + 4) & 7) & 1 == 1 { return true }
        }
        return false
    }

    private mutating func findChecks() {
        let tables = ShogiTables.shared
        checkers = 0
        pinned = 0
        let own = side.rawValue, enemy = 1 - own, king = Int(kings[own])
        guard king < 81 else { return }
        var near = tables.near[king] & pieces[enemy]
        while near != 0 {
            let from = near.popFirst()
            if tables.steps[Int(board[from]) * 81 + from].has(king) { checkers |= SquareSet(square: from) }
        }
        let occupied = occupied
        for direction in 0..<8 {
            var stop = Self.blocker(direction, king, occupied)
            guard stop < 81 else { continue }
            var shield = 81
            if pieces[own].has(stop) {
                shield = stop
                stop = Self.blocker(direction, stop, occupied)
                guard stop < 81, pieces[enemy].has(stop) else { continue }
            }
            guard tables.slides[Int(board[stop])] >> UInt8((direction + 4) & 7) & 1 == 1 else { continue }
            if shield == 81 { checkers |= SquareSet(square: stop) } else { pinned |= SquareSet(square: shield) }
        }
    }

    // MARK: Lances

    static func isZone(_ square: Int, _ color: Int) -> Bool { color == 0 ? square < 27 : square >= 54 }

    /// A peça não teria mais para onde ir.
    @inline(__always) static func isDeadEnd(_ kind: Int, _ square: Int, _ color: Int) -> Bool {
        guard kind <= 2 else { return false }
        let row = color == 0 ? square / 9 : 8 - square / 9
        return row == 0 || kind == 2 && row == 1
    }

    /// Todos os lances legais, ou só as capturas e promoções que mudam a conta. Em xeque, sempre todos.
    func generate(into moves: inout [ShogiMove], noisyOnly: Bool) {
        let tables = ShogiTables.shared
        let own = side.rawValue, enemy = 1 - own, king = Int(kings[own])
        let occupied = occupied, mine = pieces[own], theirs = pieces[enemy]
        let isNoisyOnly = noisyOnly && checkers == 0
        let start = moves.count

        // Onde uma peça que não é o rei pode parar: com um xeque, só capturando ou tapando.
        var allowed = ~SquareSet(0) >> 47
        if checkers != 0 {
            allowed = checkers
            let from = checkers.first
            if checkers & (checkers &- 1) != 0 {
                allowed = 0
            } else {
                let direction = Int(tables.directions[king * 81 + from])
                if direction < 8 { allowed |= tables.rays[direction * 81 + king] & ~tables.rays[direction * 81 + from] }
            }
        }

        var quiets: [ShogiMove] = []
        if !isNoisyOnly { quiets.reserveCapacity(160) }
        var movers = mine
        while movers != 0 {
            let from = movers.popFirst(), code = Int(board[from]), kind = code & 15
            var targets = reach(code, from: from, occupied) & ~mine
            if kind == 7 {
                let without = occupied & ~SquareSet(square: king)
                while targets != 0 {
                    let to = targets.popFirst()
                    if isNoisyOnly, !theirs.has(to) { continue }
                    guard !isAttacked(to, by: enemy, without | SquareSet(square: to)) else { continue }
                    if theirs.has(to) { moves.append(ShogiMove(source: from, target: to)) } else { quiets.append(ShogiMove(source: from, target: to)) }
                }
                continue
            }
            targets &= allowed
            if pinned.has(from) {
                let direction = Int(tables.directions[king * 81 + from])
                targets &= tables.rays[direction * 81 + king]
            }
            let canPromote = kind < 7 && kind != 4
            while targets != 0 {
                let to = targets.popFirst()
                let isCapture = theirs.has(to)
                if canPromote, Self.isZone(to, own) || Self.isZone(from, own) {
                    let move = ShogiMove(source: from, target: to, promotes: true)
                    if isCapture || kind == 0 || kind >= 5 { moves.append(move) } else if !isNoisyOnly { quiets.append(move) }
                    if Self.isDeadEnd(kind, to, own) { continue }
                    // Peão, bispo e torre sem promover quase nunca servem, mas são legais.
                    if !isNoisyOnly { quiets.append(ShogiMove(source: from, target: to)) }
                } else if isCapture {
                    // Trocar uma peça maior por uma menor defendida só interessa fora da busca de capturas.
                    if isNoisyOnly, Self.worth[kind] > Self.worth[Int(board[to]) & 15] + 100,
                       isAttacked(to, by: enemy, occupied & ~SquareSet(square: from)) { continue }
                    moves.append(ShogiMove(source: from, target: to))
                } else if !isNoisyOnly {
                    quiets.append(ShogiMove(source: from, target: to))
                }
            }
        }
        sortCaptures(&moves, from: start)
        if isNoisyOnly { return }

        let free = allowed & ~occupied
        for kind in stride(from: 6, through: 0, by: -1) where hands[own * 8 + kind] > 0 {
            var targets = free
            if kind <= 1 { targets &= ~ShogiTables.ranks[own == 0 ? 0 : 8] }
            if kind == 2 { targets &= ~(ShogiTables.ranks[own == 0 ? 0 : 8] | ShogiTables.ranks[own == 0 ? 1 : 7]) }
            if kind == 0 { for file in 0..<9 where pawnFiles[own] >> UInt16(file) & 1 == 1 { targets &= ~ShogiTables.files[file] } }
            while targets != 0 {
                let move = ShogiMove(source: 81 + kind, target: targets.popFirst())
                if kind == 0, isPawnMate(move) { continue }
                quiets.append(move)
            }
        }
        moves.append(contentsOf: quiets)
    }

    /// O peão posto da mão não pode dar o mate.
    @inline(__always) private func isPawnMate(_ move: ShogiMove) -> Bool {
        let own = side.rawValue
        guard Int(kings[1 - own]) == Int(move.target) + (own == 0 ? -9 : 9) else { return false }
        return !applying(move).hasMoves
    }

    /// Valor para trocas, por tipo.
    static let worth: InlineArray<16, Int> = [90, 315, 405, 495, 540, 855, 990, 15_000, 540, 540, 540, 540, 0, 945, 1395, 0]

    /// As maiores presas primeiro e, entre iguais, o menor caçador.
    @inline(__always) private func sortCaptures(_ moves: inout [ShogiMove], from start: Int) {
        func rank(_ move: ShogiMove) -> Int {
            let victim = board[Int(move.target)]
            return (victim == Self.empty ? 0 : Self.worth[Int(victim) & 15] * 8) + (move.promotes ? 1500 : 0) - Self.worth[Int(board[Int(move.source)]) & 15] / 4
        }
        guard moves.count > start + 1 else { return }
        for index in start + 1..<moves.count {
            let move = moves[index], value = rank(move)
            var slot = index
            while slot > start, rank(moves[slot - 1]) < value {
                moves[slot] = moves[slot - 1]
                slot -= 1
            }
            moves[slot] = move
        }
    }

    /// Há algum lance legal, contando que só interessa saber em xeque ou no fim.
    var hasMoves: Bool {
        var moves: [ShogiMove] = []
        generate(into: &moves, noisyOnly: false)
        return !moves.isEmpty
    }

    public var legalMoves: [ShogiMove] {
        var moves: [ShogiMove] = []
        generate(into: &moves, noisyOnly: false)
        return moves
    }

    @inline(__always) func applying(_ move: ShogiMove) -> ShogiPosition {
        var next = self
        let own = side.rawValue, to = Int(move.target)
        if move.isDrop {
            let kind = Int(move.source) - 81
            next.changeHand(own, kind, by: -1)
            next.place(kind | own << 4, at: to)
        } else {
            if next.board[to] != Self.empty { next.changeHand(own, next.lift(to) & 7, by: 1) }
            let code = next.lift(Int(move.source))
            next.place(move.promotes ? code + 8 : code, at: to)
        }
        next.passTurn()
        return next
    }

    /// As casas que a peça alcança, com as próprias peças no caminho, sem olhar xeques nem de quem é a vez.
    public func reach(from square: ShogiSquare) -> [ShogiSquare] {
        guard let piece = piece(at: square) else { return [] }
        let targets = reach(Int(piece.code), from: square.index, occupied) & ~pieces[piece.color.rawValue]
        return ShogiSquare.all.filter { targets.has($0.index) }
    }

    /// Se a peça pode ser promovida neste movimento, e se são obrigadas a isso.
    public func promotion(from: ShogiSquare, to: ShogiSquare) -> (isPossible: Bool, isForced: Bool) {
        guard let piece = piece(at: from), piece.kind.promoted != nil else { return (false, false) }
        let own = piece.color.rawValue
        return (Self.isZone(from.index, own) || Self.isZone(to.index, own), Self.isDeadEnd(piece.kind.rawValue, to.index, own))
    }

    // MARK: Impasse

    /// A contagem do rei que entrou: pontos e peças no campo adversário, com a mão.
    public func entering(_ color: ShogiColor) -> (isInside: Bool, points: Int, pieces: Int) {
        let own = color.rawValue
        var points = 0, count = 0
        var camp = pieces[own] & (own == 0 ? SquareSet(1 << 27 - 1) : SquareSet(1 << 27 - 1) << 54)
        while camp != 0 {
            let kind = Int(board[camp.popFirst()]) & 7
            guard kind != 7 else { continue }
            count += 1
            points += kind == 5 || kind == 6 ? 5 : 1
        }
        for kind in 0..<7 { points += Int(hands[own * 8 + kind]) * (kind >= 5 ? 5 : 1) }
        return (Self.isZone(Int(kings[own]), own), points, count)
    }

    /// Quem tem a vez pode encerrar a partida e vencer: rei no campo adversário, fora de xeque, com dez peças lá dentro
    /// e pontos bastantes.
    public var canClaimEntry: Bool {
        guard !isInCheck else { return false }
        let count = entering(side)
        return count.isInside && count.pieces >= 10 && count.points >= (side == .black ? 28 : 27)
    }
}

extension ShogiPosition: Equatable {
    public static func == (a: ShogiPosition, b: ShogiPosition) -> Bool { a.key == b.key && a.sfen == b.sfen }
}

// MARK: Notação

extension ShogiPosition: Codable {
    /// Tabuleiro, vez e mãos na notação dos programas (SFEN), sem o número do lance.
    public var sfen: String {
        var rows: [String] = []
        for row in 0..<9 {
            var text = "", gap = 0
            for column in 0..<9 {
                guard let piece = piece(at: ShogiSquare(row: row, column: column)) else {
                    gap += 1
                    continue
                }
                if gap > 0 { text += "\(gap)" }
                gap = 0
                let letter = String(piece.kind.letter)
                text += (piece.kind.isPromoted ? "+" : "") + (piece.color == .black ? letter : letter.lowercased())
            }
            rows.append(text + (gap > 0 ? "\(gap)" : ""))
        }
        var held = ""
        for color in ShogiColor.allCases {
            for kind in ShogiKind.droppable.reversed() where hand(color, kind) > 0 {
                let count = hand(color, kind), letter = String(kind.letter)
                held += (count > 1 ? "\(count)" : "") + (color == .black ? letter : letter.lowercased())
            }
        }
        return rows.joined(separator: "/") + (side == .black ? " b " : " w ") + (held.isEmpty ? "-" : held)
    }

    /// `nil` se a posição é impossível.
    public init?(sfen: String) {
        self.init()
        let fields = sfen.split(separator: " "), rows = fields.first?.split(separator: "/", omittingEmptySubsequences: false) ?? []
        guard fields.count >= 3, rows.count == 9, fields[1] == "b" || fields[1] == "w" else { return nil }
        for kind in 0..<16 { key ^= ShogiTables.shared.handKeys[kind * 32] }
        for (row, text) in rows.enumerated() {
            var column = 0, isPromoted = false
            for character in text {
                if let gap = character.wholeNumberValue {
                    guard !isPromoted, gap > 0 else { return nil }
                    column += gap
                } else if character == "+" {
                    guard !isPromoted else { return nil }
                    isPromoted = true
                } else {
                    let color: ShogiColor = character.isUppercase ? .black : .white
                    guard column < 9, let base = ShogiKind(letter: Character(character.uppercased())),
                          let kind = isPromoted ? base.promoted : base,
                          !Self.isDeadEnd(kind.rawValue, row * 9 + column, color.rawValue) else { return nil }
                    if kind == .king, kings[color.rawValue] != 81 { return nil }
                    if kind == .pawn, pawnFiles[color.rawValue] >> UInt16(column) & 1 == 1 { return nil }
                    place(kind.rawValue | color.rawValue << 4, at: row * 9 + column)
                    isPromoted = false
                    column += 1
                }
            }
            guard column == 9, !isPromoted else { return nil }
        }
        if fields[2] != "-" {
            var count = 0
            for character in fields[2] {
                if let digit = character.wholeNumberValue {
                    count = count * 10 + digit
                } else {
                    guard let kind = ShogiKind(letter: Character(character.uppercased())), kind != .king, count <= 18 else { return nil }
                    changeHand(character.isUppercase ? 0 : 1, kind.rawValue, by: max(1, count))
                    count = 0
                }
            }
            guard count == 0 else { return nil }
        }
        // Um jogo inteiro de peças, no máximo.
        for (kind, limit) in zip(0..<7, [18, 4, 4, 4, 4, 2, 2]) {
            let onBoard = (0..<81).count { board[$0] != Self.empty && Int(board[$0]) & 7 == kind && Int(board[$0]) & 15 != 7 }
            guard onBoard + Int(hands[kind]) + Int(hands[8 + kind]) <= limit else { return nil }
        }
        guard kings[0] < 81, kings[1] < 81 else { return nil }
        if fields[1] == "w" { passTurn() } else { findChecks() }
        // Quem acabou de jogar não pode ter deixado o próprio rei em xeque.
        guard !isAttacked(Int(kings[1 - side.rawValue]), by: side.rawValue, occupied) else { return nil }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let position = ShogiPosition(sfen: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Posição impossível")
        }
        self = position
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(sfen)
    }
}
