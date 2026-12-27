import SuiteCore

/// O que cada nível muda no Hex.
struct HexSkill {
    /// Partidas simuladas por jogada, no máximo.
    var playouts: Int
    /// Pontes e boa forma. Sem isto o computador se deixa cortar, como quem está aprendendo.
    var knowsPatterns: Bool
    /// Quanto uma jogada pode ter sido menos visitada que a melhor e ainda ser sorteada, de 0 a 1.
    var variety: Double

    static func of(_ level: ComputerLevel) -> HexSkill {
        switch level {
        case .iniciante: HexSkill(playouts: 60, knowsPatterns: false, variety: 0.6)
        case .casual: HexSkill(playouts: 130, knowsPatterns: false, variety: 0.4)
        case .intermediario: HexSkill(playouts: 200, knowsPatterns: true, variety: 0.25)
        case .forte: HexSkill(playouts: 2_000, knowsPatterns: true, variety: 0)
        case .mestre: HexSkill(playouts: 100_000, knowsPatterns: true, variety: 0)
        }
    }
}

/// Adversário do Hex: simulações numa thread só, sem guardar nada entre as jogadas.
public struct HexComputer: ComputerPlayer {
    public typealias Rules = HexRules

    /// Trava de segurança para um Mac ocupado. O que define o nível é o número de simulações.
    static let timeLimit: Duration = .milliseconds(1800)

    /// Não há jogada: o tabuleiro está cheio.
    public struct NoLegalMove: Error {}

    public let level: ComputerLevel
    var skill: HexSkill
    /// `nil` deixa a busca reproduzível: a mesma entrada dá sempre a mesma jogada.
    let timeLimit: Duration?

    public init(level: ComputerLevel) { self.init(level: level, timeLimit: Self.timeLimit) }

    init(level: ComputerLevel, timeLimit: Duration?) {
        self.level = level
        self.timeLimit = timeLimit
        skill = .of(level)
    }

    public func chooseMove(
        from observation: HexObservation, seat: Seat, random: inout SeededGenerator
    ) throws -> HexMove {
        try Task.checkCancellation()
        let grid = HexGrid(observation.board)
        let color = observation.color.rawValue

        // Todo nível fecha uma ligação e impede que o adversário feche a dele.
        if let cell = random.element(of: HexDistance(grid, color).winningCells) { return .place(grid.point(cell)) }
        let threats = HexDistance(grid, 3 - color).winningCells
        if !observation.canSwap, let cell = random.element(of: threats) { return .place(grid.point(cell)) }

        if observation.board.stoneCount == 0 {
            return .place(Self.opening(side: observation.board.side, isFair: observation.opponentMaySwap, random: &random))
        }
        if skill.knowsPatterns, let cell = Self.finishingCell(grid, color) { return .place(grid.point(cell)) }

        let deadline = timeLimit.map { ContinuousClock.now + $0 }
        var settings = HexSearch.Settings(
            playouts: skill.playouts, usesPatterns: skill.knowsPatterns, provesConnections: skill.knowsPatterns)
        // Decidir a troca acontece uma vez por partida e pede uma estimativa mais fina.
        if observation.canSwap, skill.knowsPatterns { settings.playouts = max(settings.playouts, 20_000) }
        let search = HexSearch(observation.board, color: observation.color, settings: settings, random: &random)
        let candidates = try search.run(deadline: deadline)
        guard let best = candidates.first else { throw NoLegalMove() }
        // Pela simetria, trocar vale exatamente o que o adversário teria sem a troca.
        if observation.canSwap, best.value < 0.5 { return .swap }
        // Derrota provada: em vez de jogar a esmo, atrapalha o caminho mais curto do adversário.
        if best.proof == false { return .place(grid.point(Self.stubbornCell(grid, color))) }
        let floor = Double(best.visits) * (1 - skill.variety)
        let choices = candidates.filter { $0.proof == best.proof && Double($0.visits) >= floor }
        let chosen = best.proof == true || skill.variety == 0 ? best : random.element(of: choices) ?? best
        return .place(search.point(of: chosen))
    }

    // MARK: Casos sem busca

    /// Com a troca, uma primeira pedra que não favorece ninguém. Vieram de partidas do computador contra ele
    /// mesmo, com 2 a 3 mil simulações, em que o Vermelho ganhou entre um terço e dois terços.
    private static func opening(side: Int, isFair: Bool, random: inout SeededGenerator) -> GridPoint {
        let center = GridPoint(side / 2, side / 2)
        guard isFair else { return center }
        let fair: [(row: Int, column: Int)] = switch side {
        case 5: [(1, 0)]
        case 7: [(1, 0), (5, 0), (6, 0), (1, 3)]
        case 9: [(7, 0), (8, 0), (1, 2), (1, 3)]
        case 11: [(9, 0), (3, 1)]
        case 13: [(11, 0), (3, 1), (4, 1), (1, 2)]
        default: []
        }
        guard let cell = random.element(of: fair) else { return center }
        // Meia volta no tabuleiro não muda nada.
        return random.chance(1, in: 2)
            ? GridPoint(cell.row, cell.column) : GridPoint(side - 1 - cell.row, side - 1 - cell.column)
    }

    /// Com a vitória garantida por pontes, a jogada que mantém a garantia e mais encurta o caminho. Assim a
    /// partida acaba logo e sem gastar uma busca.
    private static func finishingCell(_ grid: HexGrid, _ color: HexGrid.Cell) -> Int? {
        var best: (cell: Int, missing: Int)?
        var next = grid
        for cell in grid.playable where grid.cells[cell] == HexGrid.empty {
            next.cells[cell] = color
            if HexConnection.isGuaranteed(next, color), let missing = HexDistance(next, color).missing,
               missing < best?.missing ?? .max {
                best = (cell, missing)
            }
            next.cells[cell] = HexGrid.empty
        }
        return best?.cell
    }

    private static func stubbornCell(_ grid: HexGrid, _ color: HexGrid.Cell) -> Int {
        var next = grid
        func score(_ cell: Int) -> (Int, Int) {
            next.cells[cell] = color
            defer { next.cells[cell] = HexGrid.empty }
            return (HexDistance(next, 3 - color).missing ?? .max, -(HexDistance(next, color).missing ?? .max))
        }
        return grid.playable.filter { grid.cells[$0] == HexGrid.empty }.max { score($0) < score($1) }!
    }
}
