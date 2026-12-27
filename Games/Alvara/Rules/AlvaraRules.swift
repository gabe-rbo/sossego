import SuiteCore

/// A prefeitura de um município: o jogador traça ruas, libera lotes e paga os serviços; quem constrói são os
/// moradores, quando o lugar vale a pena.
public enum AlvaraRules: RealtimeRules {
    public enum Input: Codable, Equatable, Sendable {
        /// Constrói em todas as casas ou em nenhuma. `empty` demole.
        case build(Block, [Int])
        /// Volta a última obra e devolve o dinheiro, se ela é recente.
        case undo
        case setTax(Int)
        /// Recusa o pedido dos moradores. Outro vem na virada do mês.
        case refuseRequest
    }

    public static let rulesVersion = 1
    public static let defaultOptions = AlvaraOptions()
    public static let acceptsInputWhilePaused = true

    public static func status(of state: AlvaraState) -> GameStatus { state.hasFailed ? .finished(.lost) : .playing }

    // MARK: Obras

    public enum Problem: Equatable, Sendable {
        case locked, water, occupied, noMoney, nothing
    }

    /// Quanto custa pôr `block` na casa. Pontes e mata custam mais.
    public static func price(_ block: Block, at cell: Int, in state: AlvaraState) -> Int {
        switch state.ground[cell] {
        case .water: block.price * 6
        case .woods where state.blocks[cell] == .empty && block != .empty: block.price + 10
        default: block.price
        }
    }

    /// As casas que mudam de fato, o preço e o que impede a obra.
    public static func plan(_ block: Block, _ cells: [Int], in state: AlvaraState) -> (cells: [Int], price: Int, problem: Problem?) {
        let changed = cells.filter { state.blocks[$0] != block }
        let price = changed.reduce(0) { $0 + self.price(block, at: $1, in: state) }
        let problem: Problem? =
            if block.milestone > state.milestone { .locked }
            else if changed.isEmpty { .nothing }
            else if changed.contains(where: { state.ground[$0] == .water && !block.isRoad && block != .empty }) { .water }
            else if changed.contains(where: { !canReplace(state.blocks[$0], with: block) }) { .occupied }
            else if price > state.money { .noMoney }
            else { nil }
        return (changed, price, problem)
    }

    /// Só a demolição tira o que está de pé; alargar uma rua ou trocar um lote vazio não precisa dela.
    private static func canReplace(_ old: Block, with new: Block) -> Bool {
        old == .empty || new == .empty || old.isRoad && new.isRoad
    }

    public static func apply(_ input: Input, to state: inout AlvaraState) -> Bool {
        switch input {
        case .build(let block, let cells):
            guard Set(cells).count == cells.count, cells.allSatisfy({ 0..<Land.count ~= $0 }) else { return false }
            let plan = plan(block, cells, in: state)
            guard plan.problem == nil else { return false }
            state.money -= plan.price
            state.lastWork = Work(
                cells: plan.cells, blocks: plan.cells.map { state.blocks[$0] }, levels: plan.cells.map { state.levels[$0] },
                ground: plan.cells.map { state.ground[$0] }, price: plan.price, day: state.day)
            for cell in plan.cells {
                state.blocks[cell] = block
                state.levels[cell] = 0
                state.strain[cell] = 0
                if state.ground[cell] == .woods { state.ground[cell] = .plain }
            }
            state.revision += 1
        case .undo:
            guard state.canUndo, let work = state.lastWork else { return false }
            state.money += work.price
            for (index, cell) in work.cells.enumerated() {
                (state.blocks[cell], state.levels[cell], state.ground[cell]) = (work.blocks[index], work.levels[index], work.ground[index])
                state.strain[cell] = 0
            }
            state.lastWork = nil
            state.revision += 1
        case .setTax(let tax):
            guard AlvaraState.taxes.contains(tax), tax != state.tax, !state.isUnderIntervention else { return false }
            state.tax = tax
        case .refuseRequest:
            guard state.request != nil else { return false }
            state.request = nil
        }
        state.survey = Survey(of: state)
        return true
    }

    // MARK: Tempo

    /// A verba que cada marco traz.
    public static let prizes = [2500, 5000, 10000, 20000]

    public static func tick(_ state: inout AlvaraState) {
        state.clock += 1
        guard state.clock % AlvaraState.ticksPerDay == 0 else { return }
        state.liveOneDay()
        if state.day % AlvaraState.daysPerMonth == 0 { state.closeMonth() }
        state.survey = Survey(of: state)
        while state.milestone < state.goals.count, state.survey.population >= state.goals[state.milestone] {
            state.milestone += 1
            state.money += prizes[state.milestone - 1]
        }
        if let request = state.request, request.progress(in: state) >= request.goal {
            state.money += request.reward
            state.requestsMet += 1
            state.request = nil
        }
    }
}

extension AlvaraState {
    /// Um dia de mudanças, todas decididas pela vistoria da véspera.
    mutating func liveOneDay() {
        let old = levels
        for block in [Block.homes, .shops, .works] {
            var wanted = survey.wanted(block)
            let lots = blocks.indices.filter { blocks[$0] == block }
            if wanted > 0 {
                var open = lots.filter { levels[$0] < 3 && survey.blocker($0, in: self) == nil }
                // A cidade cresce aos poucos: alguns alvarás por dia, mais quando há muitos lotes prontos.
                let permits = random.int(below: 2) + open.count / 30
                for _ in 0..<min(open.count, permits) where wanted > 0 {
                    let cell = open.remove(at: random.int(below: open.count)), level = Int(levels[cell])
                    levels[cell] += 1
                    strain[cell] = 0
                    wanted -= block.capacity(level: level + 1) - block.capacity(level: level)
                }
            } else if -wanted > 24 + lots.reduce(0, { $0 + block.capacity(level: Int(old[$1])) }) / 8 {
                // Sobra lugar demais: o lote de menor valor perde um nível.
                if let cell = lots.filter({ levels[$0] > 0 }).min(by: { (survey.value[$0], $0) < (survey.value[$1], $1) }) {
                    levels[cell] -= 1
                }
            }
            for cell in lots where levels[cell] > 0 && levels[cell] == old[cell] {
                if survey.trouble(cell, in: self) == nil {
                    if strain[cell] > 0 { strain[cell] -= 1 }
                } else {
                    strain[cell] += 1
                    if strain[cell] >= 10 {
                        strain[cell] = 5
                        levels[cell] -= 1
                    }
                }
            }
        }
    }

    mutating func closeMonth() {
        lastMonth = forecast
        money += lastMonth.income - lastMonth.upkeep
        history.append(survey.population)
        if request == nil, milestone > 0 { request = .draw(for: self, &random) }
        monthsInDebt = money < 0 ? monthsInDebt + 1 : 0
        guard monthsInDebt >= Self.patience else { return }
        monthsInDebt = 0
        if options.canFail {
            hasFailed = true
        } else {
            // O Estado cobre a dívida e fica um tempo com o imposto alto, que espanta gente.
            interventions += 1
            interventionEnds = month + 6
            money = 1500
            tax = 14
        }
    }
}
