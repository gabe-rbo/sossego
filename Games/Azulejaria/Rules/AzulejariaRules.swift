import SuiteCore

/// Uma fábrica de azulejos: barro e pigmento saem das jazidas, passam por esteiras e máquinas e chegam ao depósito.
///
/// Não há derrota nem fim: um arquivo terminado seria apagado, e a fábrica é do jogador.
public enum AzulejariaRules: RealtimeRules {
    public enum Input: Codable, Equatable, Sendable {
        /// Constrói, troca e apaga de uma vez. Vale inteira ou não vale.
        case edit([Placement])
        case upgrade(Upgrade)
    }

    public static let rulesVersion = 1
    public static let defaultOptions = AzulejariaOptions()
    public static let acceptsInputWhilePaused = true

    public static func status(of state: AzulejariaState) -> GameStatus { .playing }

    public static func tick(_ state: inout AzulejariaState) {
        state.clock += 1
        if state.clock % 600 == 0 { state.recent = [0] + state.recent.prefix(6) }
        if state.clock - state.beatAt >= state.beat { state.runBeat() }
    }

    // MARK: Ações

    public enum Problem: Equatable, Sendable {
        case locked, occupiedByDepot, needsDeposit, outside
    }

    public static func problem(_ placement: Placement, in state: AzulejariaState) -> Problem? {
        guard state.machines.indices.contains(placement.cell), 0..<4 ~= placement.facing else { return .outside }
        if state.machines[placement.cell] == .depot || placement.machine == .depot { return .occupiedByDepot }
        guard placement.machine != .empty else { return nil }
        if !state.tools.contains(placement.machine) { return .locked }
        if placement.machine == .pottery, state.deposit(placement.cell) == nil { return .needsDeposit }
        return nil
    }

    public static func apply(_ input: Input, to state: inout AzulejariaState) -> Bool {
        switch input {
        case .edit(let placements):
            guard placements.allSatisfy({ problem($0, in: state) == nil }) else { return false }
            var changed = false
            for placement in placements { changed = state.place(placement) || changed }
            guard changed else { return false }
            state.revision += 1
            state.wiring.reset()
            return true
        case .upgrade(let upgrade):
            guard let price = state.price(upgrade), state.coins >= price else { return false }
            state.coins -= price
            state.levels[upgrade.rawValue] += 1
            return true
        }
    }

    // MARK: Mapa

    public static func newGame(options: AzulejariaOptions, seed: UInt64) throws -> AzulejariaState {
        var random = SeededGenerator(seed: seed)
        let ground = deposits(&random)
        return AzulejariaState(options: options, ground: ground, random: random)
    }

    /// Cada jazida: o que dá e a que distância do depósito. As primeiras encomendas ficam perto.
    private static let wanted: [(code: UInt8, distance: ClosedRange<Int>)] = [
        (1, 4...6), (2, 5...8), (3, 7...10), (5, 8...12), (6, 9...14), (4, 11...18), (7, 12...20),
        (1, 10...26), (2, 10...26), (3, 10...26), (4, 14...26), (5, 12...26), (6, 12...26), (7, 14...26),
    ]

    private static func deposits(_ random: inout SeededGenerator) -> [UInt8] {
        while true {
            var ground = Array(repeating: UInt8(0), count: Plan.count), centers: [(Int, Int)] = []
            for (code, distance) in wanted {
                for _ in 0..<400 {
                    let x = 3 + random.int(below: Plan.width - 6), y = 3 + random.int(below: Plan.height - 6)
                    let away = max(
                        max(Plan.depotX.lowerBound - x, x - Plan.depotX.upperBound + 1),
                        max(Plan.depotY.lowerBound - y, y - Plan.depotY.upperBound + 1))
                    guard distance.contains(away), centers.allSatisfy({ abs($0.0 - x) > 6 || abs($0.1 - y) > 5 }) else { continue }
                    centers.append((x, y))
                    for dx in -2...2 {
                        for dy in -2...2 where dx * dx + dy * dy <= 5 {
                            // As pontas variam; o miolo de nove casas é certo.
                            if max(abs(dx), abs(dy)) == 2, random.int(below: 5) < 2 { continue }
                            if let cell = Plan.cell(x + dx, y + dy) { ground[cell] = code }
                        }
                    }
                    break
                }
            }
            if centers.count == wanted.count { return ground }
        }
    }
}

extension AzulejariaState {
    /// Devolve se algo mudou. Trocar a direção de uma esteira não derruba o que está nela.
    mutating func place(_ placement: Placement) -> Bool {
        let cell = placement.cell, old = machines[cell]
        let facing = placement.machine == .empty ? 0 : UInt8(placement.facing)
        guard old != placement.machine || facings[cell] != facing else { return false }
        if old != .belt || placement.machine != .belt {
            for place in cell * Self.slots..<(cell + 1) * Self.slots where !items[place].isNone {
                ledger.clayBroken += items[place].quarterCount
                if items[place].isPot { ledger.potsBroken += 1 }
                items[place] = .none
                traces[place] = 0
            }
        }
        machines[cell] = placement.machine
        facings[cell] = facing
        charges[cell] = 0
        turns[cell] = 0
        return true
    }
}
