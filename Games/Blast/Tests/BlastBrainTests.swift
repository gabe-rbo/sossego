import ArcadeKit
@testable import BlastRules
import SuiteCore
import Testing

private typealias Rules = BlastRules

/// Quem decide por um lugar, em cada passo.
private typealias Policy = (BlastState, Int, inout BlastMemory) -> BlastOrder

private func computer(_ level: ComputerLevel) -> Policy {
    { state, seat, memory in BlastBrain.decide(BlastSight(state), me: seat, level: level, memory: &memory) }
}

/// Como uma pessoa mediana: a cabeça do Intermediário com as notícias de 250 ms atrás. Ela conta o tempo sozinha (o
/// pavio que já viu continua queimando, quem andava segue andando) e sabe onde estão o próprio tatu e as próprias
/// bombas; o que mudou nos últimos 15 passos ainda não viu.
private func human(_ level: ComputerLevel = .intermediario) -> Policy {
    var past: [BlastState] = []
    return { state, seat, memory in
        if state.clock <= 1 { past = [] }
        past.append(state)
        if past.count > 16 { past.removeFirst() }
        var seen = past[0]
        seen.phase = .playing
        for _ in 1..<past.count where seen.phase == .playing { Rules.tick(&seen) }
        // O que caiu dos caixotes nesse meio-tempo ela ainda não sabe.
        for cell in seen.items.indices where past[0].tiles[cell] == .crate { seen.items[cell] = nil }
        seen.phase = state.phase
        seen.clock = state.clock
        seen.tatus[seat] = state.tatus[seat]
        seen.bombs.removeAll { bomb in
            bomb.owner == seat || state.bombs.contains { $0.owner == seat && $0.cell == bomb.cell }
        }
        seen.bombs += state.bombs.filter { $0.owner == seat }
        return BlastBrain.decide(BlastSight(seen), me: seat, level: level, memory: &memory)
    }
}

/// O que aconteceu numa rodada.
private struct Round {
    var winner: Int?
    /// Quem caiu num fogo em que uma bomba própria tomou parte, com a rodada ainda valendo.
    var ownFire: [Bool]
    /// Destes, quem caiu sem o outro ter soltado bomba nenhuma depois da sua: tudo já estava à vista.
    var alone = [false, false]
    var drowned: [Bool]
    var ticks = 0
}

/// Uma rodada de dois já valendo, os dois dirigidos pelo teste.
private func start(_ seed: UInt64) -> BlastState {
    var options = BlastOptions()
    options.people = 2
    options.computers = 0
    options.wins = 1
    var state = Rules.newGame(options: options, seed: seed)
    while state.phase == .ready { Rules.tick(&state) }
    return state
}

/// Um computador no lugar da pessoa, em ações de jogador: uma por passo, então soltar adia a direção um passo.
private func seatZero(_ level: ComputerLevel) -> (BlastState) -> BlastInput? {
    var memory = BlastMemory(seed: 1), round = 0
    return { state in
        if state.round != round {
            round = state.round
            memory = BlastMemory(seed: UInt64(round))
        }
        guard state.phase == .playing || state.phase == .ending, state.tatus[0].isAlive else { return nil }
        let order = BlastBrain.decide(BlastSight(state), me: 0, level: level, memory: &memory)
        return order.drop ? .drop(player: 0) : .hold(player: 0, direction: order.direction)
    }
}

/// Joga uma rodada com todos os lugares dados de fora: `people = 2` deixa o teste dirigir os dois.
private func duel(_ policies: [Policy], seed: UInt64) -> Round {
    var state = start(seed)
    var result = Round(ownFire: [false, false], drowned: [false, false])
    /// Quando cada um soltou a bomba mais nova, e quando foi solta a mais nova de cada um no fogo de cada casa.
    var lastDrop = [-1000, -1000]
    var fatalDrop = [[Int]](repeating: [-1000, -1000], count: Rules.size.count)
    /// De quem é o fogo de cada casa.
    var owners = [Set<Int>](repeating: [], count: Rules.size.count)
    while state.phase == .playing || state.phase == .ending, state.round == 1 {
        let before = state
        var orders: [BlastOrder] = []
        for seat in 0..<2 {
            orders.append(before.tatus[seat].isAlive
                ? policies[seat](before, seat, &state.memories[seat]) : BlastOrder())
        }
        for offset in 0..<2 {
            let seat = (offset + state.clock) % 2
            guard state.tatus[seat].isAlive else { continue }
            _ = Rules.apply(.hold(player: seat, direction: orders[seat].direction), to: &state)
            if orders[seat].drop { _ = Rules.apply(.drop(player: seat), to: &state) }
        }
        let placed = state
        Rules.tick(&state)
        guard state.round == 1 else { break }
        for bomb in placed.bombs {
            lastDrop[bomb.owner] = max(lastDrop[bomb.owner], placed.clock - (Rules.fuse - bomb.timer))
        }
        let gone = placed.bombs.filter { bomb in
            !state.bombs.contains { $0.owner == bomb.owner && $0.timer == bomb.timer - 1 }
        }
        var fresh = [Set<Int>](repeating: [], count: Rules.size.count)
        for bomb in gone {
            for cell in Rules.blast(from: bomb.cell, range: bomb.range, tiles: placed.tiles, hasBomb: { cell in
                placed.bombs.contains { $0.cell == cell }
            }) {
                if placed.flames[cell] <= 1 { owners[cell] = owners[cell].intersection(fresh[cell]) }
                fresh[cell].insert(bomb.owner)
                owners[cell].insert(bomb.owner)
                fatalDrop[cell][bomb.owner] = placed.clock - (Rules.fuse - bomb.timer)
            }
        }
        for seat in 0..<2 where before.tatus[seat].isAlive && !state.tatus[seat].isAlive {
            if state.tiles[state.tatus[seat].cell] == .water { result.drowned[seat] = true }
            else if owners[state.tatus[seat].cell].contains(seat) {
                result.ownFire[seat] = true
                result.alone[seat] = lastDrop[1 - seat] < fatalDrop[state.tatus[seat].cell][seat]
            }
        }
        result.ticks += 1
    }
    result.winner = state.roundWinner
    return result
}

private struct Tally: CustomStringConvertible {
    var wins = [0, 0], draws = 0, ownFire = [0, 0], alone = [0, 0], drowned = [0, 0], ticks = 0, rounds = 0
    var description: String {
        "\(wins[0]) a \(wins[1]), \(draws) empates; no próprio fogo \(ownFire), \(alone) sem ajuda; "
            + "afogados \(drowned); "
            + "\(ticks / max(rounds, 1) / 60) s por rodada"
    }
}

/// `a` contra `b`, cada semente jogada com os lugares nos dois sentidos.
private func match(_ a: () -> Policy, _ b: () -> Policy, seeds: Range<UInt64>) -> Tally {
    var tally = Tally()
    for seed in seeds {
        for swap in 0..<2 {
            let round = duel(swap == 0 ? [a(), b()] : [b(), a()], seed: seed)
            tally.rounds += 1
            tally.ticks += round.ticks
            if let winner = round.winner { tally.wins[winner ^ swap] += 1 } else { tally.draws += 1 }
            for seat in 0..<2 {
                if round.ownFire[seat] { tally.ownFire[seat ^ swap] += 1 }
                if round.alone[seat] { tally.alone[seat ^ swap] += 1 }
                if round.drowned[seat] { tally.drowned[seat ^ swap] += 1 }
            }
        }
    }
    return tally
}

@Suite(.serialized) struct BlastBrainTests {
    /// A previsão do fogo bate com as regras: nunca deixa de avisar, e só erra para mais pela folga.
    @Test func theForecastMatchesTheRules() {
        var random = SeededGenerator(seed: 5)
        for seed in 0..<120 as Range<UInt64> {
            var options = BlastOptions()
            options.people = 2
            options.computers = 0
            var state = Rules.newGame(options: options, seed: seed)
            state.phase = .playing
            state.tatus = [BlastTatu(cell: 0), BlastTatu(cell: Rules.size.count - 1)]
            state.tatus[0].isAlive = false
            state.tatus[1].isAlive = false
            state.clock = random.int(below: 3) == 0 ? options.seconds * 60 - random.int(below: 170) : 100
            for cell in state.tiles.indices where state.tiles[cell] == .crate && random.int(below: 2) == 0 {
                state.tiles[cell] = .floor
            }
            for _ in 0..<(2 + random.int(below: 9)) {
                let cell = random.int(below: Rules.size.count)
                guard state.tiles[cell] == .floor, !state.bombs.contains(where: { $0.cell == cell }) else { continue }
                state.bombs.append(BlastBomb(
                    owner: 0, cell: cell, timer: 1 + random.int(below: 150), range: 1 + random.int(below: 6)))
            }
            if random.int(below: 3) == 0, !state.bombs.isEmpty {
                state.bombs[0].slide = random.element(of: GridDirection.allCases)
            }
            // Os computadores decidem no meio do passo, com o relógio já adiantado.
            var middle = state
            middle.clock += 1
            let sight = BlastSight(middle)
            let forecast = BlastForecast(sight, state.bombs.map { BlastForecast.charge($0, sliding: $0.slide, in: sight) })
            var burns = [[Int]](repeating: [], count: Rules.size.count)
            for tick in 0..<189 {
                state.phase = .playing
                Rules.tick(&state)
                for cell in burns.indices {
                    if state.flames[cell] > 0 { burns[cell].append(tick) }
                    let isWater = state.tiles[cell] == .water
                    let expectsWater = tick >= forecast.flood[cell]
                    if isWater { #expect(expectsWater, "água \(seed) \(cell) \(tick)") }
                    let isSolid = state.tiles[cell] == .rock || state.tiles[cell] == .crate
                        || state.bombs.contains { $0.cell == cell }
                    if isSolid {
                        #expect(forecast.solid[cell] & BlastForecast.bits(tick, tick) != 0, "fechada \(seed) \(cell) \(tick)")
                    }
                }
            }
            for cell in burns.indices {
                for tick in burns[cell] {
                    #expect(forecast.lethal[cell] & BlastForecast.bits(tick, tick) != 0, "fogo \(seed) \(cell) \(tick)")
                }
                for tick in 0..<189 where forecast.lethal[cell] & BlastForecast.bits(tick, tick) != 0 {
                    guard tick < forecast.flood[cell] else { break }
                    #expect(burns[cell].contains { abs($0 - tick) <= 5 }, "à toa \(seed) \(cell) \(tick)")
                }
            }
        }
    }

    @Test func eachLevelBeatsThePrevious() {
        for (weaker, stronger) in zip(ComputerLevel.allCases, ComputerLevel.allCases.dropFirst()) {
            let tally = match({ computer(stronger) }, { computer(weaker) }, seeds: 20_000..<20_040)
            print("\(stronger.name) x \(weaker.name): \(tally)")
            #expect(tally.wins[0] * 2 >= tally.wins[1] * 3, "\(stronger.name) x \(weaker.name)")
            #expect(tally.wins[0] - tally.wins[1] >= 12, "\(stronger.name) x \(weaker.name)")
        }
    }

    /// Com o outro parado e a salvo, cair só pode ser culpa própria: em 30 rodadas até a chuva, no máximo uma vez. O
    /// Iniciante também não pode se estourar logo de cara.
    @Test(arguments: [ComputerLevel.iniciante, .forte, .mestre])
    func theyRarelyBlowThemselvesUp(level: ComputerLevel) {
        var falls: [Int] = []
        for seed in 21_000..<21_030 as Range<UInt64> {
            var state = start(seed)
            let policy = computer(level)
            while state.phase == .playing, state.clock < 5400 {
                state.tatus[1].invulnerable = 1000
                let order = policy(state, 0, &state.memories[0])
                _ = Rules.apply(.hold(player: 0, direction: order.direction), to: &state)
                if order.drop { _ = Rules.apply(.drop(player: 0), to: &state) }
                Rules.tick(&state)
            }
            if !state.tatus[0].isAlive { falls.append(state.clock) }
        }
        print("\(level.name) sozinho: caiu em \(falls.count) de 30 rodadas, nos passos \(falls)")
        #expect(falls.count <= (level == .iniciante ? 4 : 1))
        #expect(falls.allSatisfy { $0 > 900 })
    }

    /// Em duelo, o próprio fogo também pega quem o adversário encurralou ou cuja bomba ele acendeu antes da hora. Se o
    /// outro não soltou nada depois, a culpa é só de quem caiu: quase sempre, os dois soltaram lado a lado com poucos
    /// passos de diferença, antes de dar para notar a do outro. Medido: 1 em 60 no Forte e 3 em 60 no Mestre.
    @Test func theStrongRarelyFallToTheirOwnFireInDuels() {
        for level in [ComputerLevel.forte, .mestre] {
            let tally = match({ computer(level) }, { computer(.intermediario) }, seeds: 22_000..<22_030)
            print("\(level.name) x Intermediário: \(tally)")
            #expect(tally.alone[0] <= 6, "\(level.name)")
            #expect(tally.ownFire[0] * 3 <= tally.rounds, "\(level.name)")
        }
    }

    /// Coice e unha não são enfeite: os níveis que sabem usá-los usam.
    @Test func theStrongKickAndDig() {
        var kicks = 0, digs = 0
        for seed in 24_000..<24_030 as Range<UInt64> {
            var state = start(seed)
            while state.phase == .playing {
                let before = state
                for seat in 0..<2 {
                    let order = BlastBrain.decide(
                        BlastSight(before), me: seat, level: .mestre, memory: &state.memories[seat])
                    _ = Rules.apply(.hold(player: seat, direction: order.direction), to: &state)
                    if order.drop { _ = Rules.apply(.drop(player: seat), to: &state) }
                }
                Rules.tick(&state)
                kicks += state.bombs.count { $0.slide != nil } > before.bombs.count { $0.slide != nil } ? 1 : 0
                digs += (0..<2).count { state.tatus[$0].claws < before.tatus[$0].claws }
            }
        }
        print("em 30 duelos do Mestre: \(kicks) coices, \(digs) caixotes cavados")
        #expect(kicks > 0 && digs > 0)
    }

    @Test func aPersonBeatsTheBeginnerButNotTheMaster() {
        let easy = match({ human() }, { computer(.iniciante) }, seeds: 23_000..<23_030)
        print("pessoa x Iniciante: \(easy)")
        #expect(easy.wins[0] * 2 > easy.rounds && easy.wins[0] >= easy.wins[1] * 5)
        let hard = match({ human() }, { computer(.mestre) }, seeds: 23_000..<23_030)
        print("pessoa x Mestre: \(hard)")
        #expect(hard.wins[0] * 3 < hard.rounds && hard.wins[0] < hard.wins[1])
    }

    /// Quatro computadores (o primeiro no lugar da pessoa) terminam a partida, igual depois de salvar no meio.
    @Test(arguments: [ComputerLevel.iniciante, .casual, .mestre])
    func aWholeMatchEndsAndReplaysTheSame(level: ComputerLevel) throws {
        var options = BlastOptions()
        options.level = level
        options.wins = 1
        var run = try RealtimeRun<BlastRules>(options: options, seed: 77)
        var ticks = 0
        let first = seatZero(level)
        while !run.status.isFinished, ticks < 100_000 {
            if let input = first(run.state) { run.apply(input) }
            run.advance(by: RealtimeRun<BlastRules>.step)
            ticks += 1
        }
        #expect(run.status.isFinished)
        let again = seatZero(level)
        // Com esta conta de passos, salva na metade da partida.
        let last = try checkRealtime(Rules.self, options: options, seed: 77, ticks: ticks) { state, _ in again(state) }
        #expect(last == run.state)
        print("partida de quatro no \(level.name): \(run.state.round) rodadas, \(ticks / 60) s")
    }

    /// A partida padrão, com várias rodadas: a memória recomeça a cada uma.
    @Test func aMatchOfManyRoundsReplaysTheSame() throws {
        let policy = seatZero(.casual)
        let last = try checkRealtime(Rules.self, seed: 78, ticks: 80_000) { state, _ in policy(state) }
        #expect(last.phase == .over && last.round > 2)
        print("partida padrão: \(last.round) rodadas, vitórias \(last.wins)")
    }

    /// Só de olhar: quanto custa decidir, por chamada.
    @Test func thinkingIsCheap() {
        for level in ComputerLevel.allCases {
            var state = start(5)
            var spent = Duration.zero, calls = 0
            while state.phase == .playing, state.clock < 3000 {
                let sight = BlastSight(state)
                for seat in 0..<2 {
                    state.tatus[seat].invulnerable = 1000
                    var order = BlastOrder()
                    spent += ContinuousClock().measure {
                        order = BlastBrain.decide(sight, me: seat, level: level, memory: &state.memories[seat])
                    }
                    calls += 1
                    _ = Rules.apply(.hold(player: seat, direction: order.direction), to: &state)
                    if order.drop { _ = Rules.apply(.drop(player: seat), to: &state) }
                }
                Rules.tick(&state)
            }
            let average = Double((spent / calls).components.attoseconds) / 1e12
            print("decidir no \(level.name): \((average * 10).rounded() / 10) µs em média")
            // A folga é grande: um passo tem 16 mil µs, e o Mac pode estar ocupado.
            #expect(average < 1000)
        }
    }
}
