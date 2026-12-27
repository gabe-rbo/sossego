import SuiteCore

/// Quatro cores disputam um jardim. Cada canteiro novo encosta em outro da mesma cor só pela quina, nunca pelo lado.
public enum CanteiroRules: MultiplayerRules {
    public typealias State = CanteiroState

    public enum Table: String, CaseIterable, Codable, Hashable, Sendable {
        /// Quatro lugares, cada um por si.
        case four
        /// Quatro lugares em duplas: as cores opostas somam juntas.
        case pairs
        /// Dois lugares, com duas cores cada um.
        case twoColors
        /// Dois lugares, uma cor cada, num jardim menor.
        case small

        public var name: String {
            switch self {
            case .four: "Cada um por si"
            case .pairs: "Em duplas"
            case .twoColors: "Um contra um, duas cores"
            case .small: "Um contra um, jardim pequeno"
            }
        }

        public var seatCount: Int { self == .four || self == .pairs ? 4 : 2 }
        public var colorCount: Int { self == .small ? 2 : 4 }
        public var side: Int { self == .small ? 14 : 20 }

        /// O lugar que joga com esta cor.
        public func seat(of color: Int) -> Int { color % seatCount }
        /// Quem soma pontos junto.
        public func team(of seat: Int) -> Int { self == .four ? seat : seat % 2 }

        /// A casa que a primeira peça de cada cor precisa cobrir.
        public var starts: [GridPoint] {
            if self == .small { return [GridPoint(4, 4), GridPoint(9, 9)] }
            let far = side - 1
            return [GridPoint(far, 0), GridPoint(0, 0), GridPoint(0, far), GridPoint(far, far)]
        }
    }

    public struct Options: Codable, Hashable, Sendable {
        public var table: Table
        /// Quem planta tudo ganha 15 pontos, e mais 5 se a última peça foi a de um quadrado.
        public var countsBonus: Bool
        /// Com `.person`, todos os lugares são de pessoas neste Mac.
        public var opponent: Opponent

        public init(table: Table = .four, countsBonus: Bool = true, opponent: Opponent = .computer(.casual)) {
            self.table = table
            self.countsBonus = countsBonus
            self.opponent = opponent
        }
    }

    /// Uma peça, uma orientação e onde fica o canto de cima à esquerda dela.
    public struct Move: Codable, Hashable, Sendable {
        public var piece: CanteiroPiece
        public var orientation: Int
        public var origin: GridPoint

        public init(piece: CanteiroPiece, orientation: Int, origin: GridPoint) {
            self.piece = piece
            self.orientation = orientation
            self.origin = origin
        }

        public var cells: [GridPoint] {
            piece.cells(orientation).map { GridPoint($0.row + origin.row, $0.column + origin.column) }
        }

        init(_ spot: CanteiroGarden.Spot) {
            let stencil = CanteiroStencil.all[Int(spot.stencil)]
            self.init(piece: CanteiroPiece.all[stencil.piece], orientation: stencil.orientation,
                      origin: GridPoint(Int(spot.row), Int(spot.column)))
        }

        var spot: CanteiroGarden.Spot? {
            guard CanteiroPiece.all.indices.contains(piece.id), (0..<piece.orientationCount).contains(orientation),
                  (0..<20).contains(origin.row), (0..<20).contains(origin.column) else { return nil }
            return .init(stencil: Int16(CanteiroStencil.first[piece.id] + orientation), row: Int8(origin.row),
                         column: Int8(origin.column))
        }
    }

    public static let rulesVersion = 1
    public static let defaultOptions = Options()

    public static func newGame(options: Options, seed: UInt64) throws -> CanteiroState { CanteiroState(options: options) }
    public static func applying(_ move: Move, to state: CanteiroState) -> CanteiroState? { state.applying(move) }

    public static func status(of state: CanteiroState) -> GameStatus {
        guard let turn = state.winners else { return .playing }
        return .finished(turn.count == state.options.table.seatCount ? .draw : .won(by: turn.map { Seat($0) }))
    }

    public static func seatToMove(in state: CanteiroState) -> Seat? {
        state.isOver ? nil : Seat(state.options.table.seat(of: state.turn))
    }

    /// Nada é escondido.
    public static func observation(of state: CanteiroState, for seat: Seat) -> CanteiroState { state }
}

public struct CanteiroState: Codable, Equatable, Sendable {
    public struct Planted: Codable, Hashable, Sendable {
        public let color: Int
        public let move: CanteiroRules.Move
    }

    public let options: CanteiroRules.Options
    /// Tudo o que já foi plantado, na ordem.
    public private(set) var planted: [Planted] = []
    /// A cor da vez.
    public private(set) var turn = 0
    /// Cores que não têm mais onde plantar.
    public private(set) var stuck: Set<Int> = []
    /// Em uma sala, o lugar de quem olha. `nil` fora dela, quando a pessoa é o lugar 0.
    var viewer: Int?

    init(options: CanteiroRules.Options) { self.options = options }

    public var side: Int { options.table.side }
    public var colorCount: Int { options.table.colorCount }
    public var isOver: Bool { stuck.count == colorCount }
    /// O lugar de quem está neste Mac, contra o computador ou em uma sala.
    public var personSeat: Int { viewer ?? 0 }
    /// Os lugares que não são de quem está neste Mac. Vazio em uma partida só de pessoas no mesmo Mac.
    public var computerSeats: [Int] {
        options.opponent.level == nil ? [] : (0..<options.table.seatCount).filter { $0 != personSeat }
    }

    /// A cor de cada casa, por linhas.
    public var cells: [Int?] {
        var cells = [Int?](repeating: nil, count: side * side)
        for item in planted { for cell in item.move.cells { cells[cell.row * side + cell.column] = item.color } }
        return cells
    }

    public func hand(of color: Int) -> [CanteiroPiece] {
        let used = Set(planted.filter { $0.color == color }.map(\.move.piece))
        return CanteiroPiece.all.filter { !used.contains($0) }
    }

    /// Casas livres por onde a cor da vez pode continuar.
    public var openCorners: Set<GridPoint> {
        let garden = garden
        return Set((0..<side).flatMap { row in
            (0..<side).filter { garden.open(turn, row + 1) >> UInt32($0 + 1) & 1 == 1 }.map { GridPoint(row, $0) }
        })
    }

    public func canPlant(_ move: CanteiroRules.Move) -> Bool {
        guard !isOver, let spot = move.spot else { return false }
        return garden.isLegal(spot, turn)
    }

    /// As peças que a cor da vez ainda consegue plantar em algum lugar.
    public var plantable: Set<CanteiroPiece> {
        var ids: Set<Int> = []
        garden.forEachSpot(turn) { spot in
            ids.insert(CanteiroStencil.all[Int(spot.stencil)].piece)
            return true
        }
        return Set(ids.map { CanteiroPiece.all[$0] })
    }

    var garden: CanteiroGarden {
        var garden = CanteiroGarden(side: side, colors: colorCount, starts: options.table.starts)
        for item in planted { garden.place(item.move.spot!, item.color) }
        return garden
    }

    /// Pontos de uma cor: menos um por quadrado que ficou na mão, mais os bônus.
    public func score(ofColor color: Int) -> Int {
        let mine = planted.filter { $0.color == color }, hand = hand(of: color)
        guard hand.isEmpty else { return -hand.reduce(0) { $0 + $1.size } }
        return options.countsBonus ? (mine.last!.move.piece.size == 1 ? 20 : 15) : 0
    }

    /// Pontos do lado de um lugar, somando as cores e, em duplas, o parceiro.
    public func score(ofSeat seat: Int) -> Int {
        let table = options.table
        return (0..<colorCount).filter { table.team(of: table.seat(of: $0)) == table.team(of: seat) }
            .reduce(0) { $0 + score(ofColor: $1) }
    }

    /// Os lugares com mais pontos no fim. `nil` enquanto alguém puder plantar.
    public var winners: [Int]? {
        guard isOver else { return nil }
        let scores = (0..<options.table.seatCount).map(score(ofSeat:)), best = scores.max()!
        return scores.indices.filter { scores[$0] == best }
    }

    func applying(_ move: CanteiroRules.Move) -> CanteiroState? {
        guard !isOver, let spot = move.spot else { return nil }
        var garden = garden
        guard garden.isLegal(spot, turn) else { return nil }
        garden.place(spot, turn)
        var next = self
        next.planted.append(Planted(color: turn, move: move))
        // A vez pula quem não tem mais onde plantar; quem parou não volta, porque o espaço só diminui.
        for _ in 0..<colorCount {
            next.turn = (next.turn + 1) % colorCount
            if next.stuck.contains(next.turn) { continue }
            if garden.hasSpot(next.turn) { break }
            next.stuck.insert(next.turn)
        }
        return next
    }
}
