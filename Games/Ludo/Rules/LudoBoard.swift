/// As peças e tudo o que se pergunta sobre elas, em um valor pequeno que as simulações copiam à vontade.
///
/// O caminho de cada peça é contado a partir da base da sua cor: 0 é a base, 1 a casa de saída, 51 a última da pista
/// comum, 52 a 56 a reta colorida e 57 a chegada.
public struct LudoBoard: Equatable, Sendable {
    public static let track = 52
    /// A última casa da pista antes da reta final.
    public static let turnOff = 51
    public static let goal = 57

    /// Quatro casas por lugar.
    private var steps = SIMD16<Int8>()
    public let options: LudoOptions
    /// Quantos lugares e peças, sem passar pelas opções nas contas repetidas.
    @usableFromInline let players: Int
    @usableFromInline let pieces: Int

    public init(options: LudoOptions) {
        self.options = options
        players = options.players
        pieces = options.pieces
        if options.startsOutside { for seat in 0..<players { self[seat, 0] = 1 } }
    }

    /// Uma posição qualquer, com as casas de cada lugar. `nil` se for impossível.
    public init?(options: LudoOptions, steps: [[Int]]) {
        self.init(options: options)
        guard options == options.valid, steps.count == players,
              steps.allSatisfy({ $0.count == pieces && $0.allSatisfy((0...Self.goal).contains) }) else { return nil }
        for seat in 0..<players { for piece in 0..<pieces { self[seat, piece] = steps[seat][piece] } }
        // Em uma casa comum só cabe uma cor, ou uma dupla quando os parceiros não se capturam.
        for square in 0..<Self.track where !isShelter(square) {
            let owners = (0..<players).filter { count(of: $0, on: square) > 0 }
            guard owners.allSatisfy({ areAllies($0, owners[0]) }) else { return nil }
        }
    }

    public subscript(seat: Int, piece: Int) -> Int {
        @inline(__always) get { Int(steps[seat * 4 + piece]) }
        @inline(__always) set { steps[seat * 4 + piece] = Int8(truncatingIfNeeded: newValue) }
    }

    public var list: [[Int]] { (0..<players).map { seat in (0..<pieces).map { self[seat, $0] } } }

    // MARK: Lugares

    /// O braço do tabuleiro de cada lugar, no sentido do relógio. A dois, joga-se frente a frente.
    @inline(__always) public static func arm(of seat: Int, players: Int) -> Int { players == 2 ? seat * 2 : seat }

    /// A casa da pista comum, de 0 a 51, ou `nil` na base, na reta final e na chegada.
    @inline(__always) public func square(_ seat: Int, _ step: Int) -> Int? {
        guard step >= 1, step <= Self.turnOff else { return nil }
        return (Self.arm(of: seat, players: players) * 13 + step - 1) % Self.track
    }

    /// Casas de saída e, se valer, as com estrela, oito casas depois de cada uma.
    @inline(__always) public func isShelter(_ square: Int) -> Bool {
        let local = square % 13
        return local == 0 || local == 8 && options.shelter == .startsAndStars
    }

    @inline(__always) public func areAllies(_ a: Int, _ b: Int) -> Bool { a == b || options.hasTeams && (a + b) % 2 == 0 }

    public func count(of seat: Int, on square: Int) -> Int {
        var count = 0
        for piece in 0..<pieces where self.square(seat, self[seat, piece]) == square { count += 1 }
        return count
    }

    /// Uma torre de alguém que não é do lado de `seat` em uma casa comum.
    @inline(__always) private func isTower(against seat: Int, on square: Int) -> Bool {
        guard options.tower != .weak, !isShelter(square) else { return false }
        for other in 0..<players where !areAllies(seat, other) && count(of: other, on: square) >= 2 { return true }
        return false
    }

    // MARK: Jogadas

    /// Aonde vai a peça que está em `step`, ou `nil` se ela não pode andar `die`.
    public func landing(_ seat: Int, from step: Int, die: Int) -> Int? {
        if step == Self.goal { return nil }
        if step == 0 { return die == 6 || die == 1 && options.exit == .oneOrSix ? 1 : nil }
        var target = step + die
        if target > Self.goal {
            guard options.finish == .bounce else { return nil }
            target = 2 * Self.goal - target
        }
        if options.tower != .weak, step < Self.turnOff {
            if options.tower == .wall {
                for passed in (step + 1)...min(step + die, Self.turnOff) where isTower(against: seat, on: square(seat, passed)!) { return nil }
            } else if let square = square(seat, target), isTower(against: seat, on: square) {
                return nil
            }
        }
        return target
    }

    /// As peças que podem andar, uma só de cada casa.
    @inline(__always) public func movable(_ seat: Int, die: Int) -> UInt8 {
        var mask: UInt8 = 0
        for piece in 0..<pieces {
            let step = self[seat, piece]
            var isRepeated = false
            for earlier in 0..<piece where self[seat, earlier] == step { isRepeated = true }
            if !isRepeated, landing(seat, from: step, die: die) != nil { mask |= 1 << UInt8(piece) }
        }
        return mask
    }

    /// Anda com uma peça e devolve à base quem for capturado. Devolve quantas foram.
    @discardableResult
    @inline(__always) public mutating func advance(_ seat: Int, _ piece: Int, to target: Int) -> Int {
        self[seat, piece] = target
        guard let square = square(seat, target), !isShelter(square) else { return 0 }
        var captured = 0
        for other in 0..<players where !areAllies(seat, other) {
            for victim in 0..<pieces where self.square(other, self[other, victim]) == square {
                self[other, victim] = 0
                captured += 1
            }
        }
        return captured
    }

    public func arrived(_ seat: Int) -> Int {
        var count = 0
        for piece in 0..<pieces where self[seat, piece] == Self.goal { count += 1 }
        return count
    }

    /// Todas as peças na chegada.
    @inline(__always) public func isDone(_ seat: Int) -> Bool {
        for piece in 0..<pieces where self[seat, piece] != Self.goal { return false }
        return true
    }

    /// Ninguém na pista: tudo na base ou na chegada.
    @inline(__always) public func isIdle(_ seat: Int) -> Bool {
        for piece in 0..<pieces where self[seat, piece] != Self.goal && self[seat, piece] != 0 { return false }
        return true
    }

    /// De quem são as peças que `seat` move: quem já chegou ajuda o parceiro.
    @inline(__always) public func mover(for seat: Int) -> Int {
        options.hasTeams && isDone(seat) ? (seat + 2) % 4 : seat
    }

    /// O lado de `seat` completou a chegada.
    @inline(__always) public func hasWon(_ seat: Int) -> Bool {
        isDone(seat) && (!options.hasTeams || isDone((seat + 2) % 4))
    }
}

/// De quem é a vez e o que o dado permite, separado do tabuleiro para as simulações usarem as mesmas regras.
public struct LudoTurn: Codable, Equatable, Sendable {
    public internal(set) var seat: Int
    /// Seis seguidos nesta vez.
    public internal(set) var sixes = 0
    /// Tentativas sem conseguir sair.
    public internal(set) var tries = 0

    init(seat: Int) { self.seat = seat }

    /// O dado saiu. Verdadeiro se há peça para mover; se não, a vez já passou ou fica para outro lançamento.
    @inline(__always) mutating func rolled(_ die: Int, on board: LudoBoard) -> UInt8 {
        sixes = die == 6 ? sixes + 1 : 0
        if sixes == 3, board.options.threeSixesPass {
            pass(on: board)
            return 0
        }
        let mover = board.mover(for: seat)
        let mask = board.movable(mover, die: die)
        if mask == 0, die != 6 {
            tries += 1
            if !board.options.hasThreeTries || tries >= 3 || !board.isIdle(mover) { pass(on: board) }
        }
        return mask
    }

    /// Uma peça andou.
    @inline(__always) mutating func moved(die: Int, captured: Bool, arrived: Bool, on board: LudoBoard) {
        tries = 0
        if die == 6 || captured && board.options.captureRollsAgain || arrived && board.options.arrivalRollsAgain { return }
        pass(on: board)
    }

    @inline(__always) private mutating func pass(on board: LudoBoard) {
        self = LudoTurn(seat: (seat + 1) % board.players)
    }
}
