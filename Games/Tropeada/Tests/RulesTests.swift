@testable import TropeadaRules
import SuiteCore
import SuiteTestSupport
import Testing

/// Todas as jogadas legais, conferidas uma a uma pela regra.
private func moves(_ state: TropeadaState) -> [TropeadaRules.Move] {
    var all: [TropeadaRules.Move] = [.drawDeck, .askOrders, .pass] + (0..<5).map { .drawOpen($0) }
    if case let .choosing(offer?, _, _) = state.table.phase {
        for mask in 1..<1 << offer.count { all.append(.keep(offer.indices.filter { mask & 1 << $0 != 0 }.map { offer[$0] })) }
    }
    for trail in TropeadaMap.trails.indices { all += state.table.payments(for: trail).map { .open(trail, $0) } }
    return all.filter(state.canPlay)
}

/// Uma partida já depois da escolha das encomendas do começo.
private func started(_ options: TropeadaRules.Options = .init(), seed: UInt64 = 1) throws -> TropeadaState {
    var state = try TropeadaRules.newGame(options: options, seed: seed)
    while case let .choosing(offer?, _, _) = state.table.phase {
        state = try #require(TropeadaRules.applying(.keep(Array(offer.prefix(2))), to: state))
    }
    return state
}

private func trail(_ a: String, _ b: String) -> Int {
    TropeadaMap.trails.firstIndex {
        Set([TropeadaMap.towns[$0.from].name, TropeadaMap.towns[$0.to].name]) == [a, b]
    }!
}

@Suite struct RulesTests {
    @Test func followsTheContract() throws {
        for seed in 0..<9 as Range<UInt64> {
            let options = TropeadaRules.Options(
                players: 2 + Int(seed % 3), mules: TropeadaRules.muleCounts[Int(seed / 3)], hasTrailBonus: seed % 2 == 0)
            try checkRules(
                TropeadaRules.self, options: options, seed: seed, maxMoves: 900,
                choose: { state, random in
                    // Abre trilhas mais vezes que o puro acaso, para a partida andar.
                    let all = moves(state), opens = all.filter { if case .open = $0 { true } else { false } }
                    return random.element(of: !opens.isEmpty && random.chance(1, in: 2) ? opens : all)
                },
                invariant: { state in
                    let table = state.table
                    var cards = table.discard
                    for player in table.players { cards = cards + player.hand! }
                    for case let card? in table.market { cards[card] += 1 }
                    for card in state.deckCards { cards[card] += 1 }
                    #expect(cards == TropeadaTable.deck)
                    #expect(table.deckCount == state.deckCards.count && table.orderDeckCount == state.orderCards.count)
                    for (seat, player) in table.players.enumerated() {
                        let mine = table.owners.indices.filter { table.owners[$0] == seat }.map { TropeadaMap.trails[$0].length }
                        #expect(player.mules + mine.reduce(0, +) == options.mules && player.mules >= 0)
                        #expect(player.points == mine.reduce(0) { $0 + TropeadaMap.trailPoints[$1] })
                        #expect(player.hand!.total == player.handCount && player.hand!.covers(player.shown))
                        #expect(player.orders!.count == player.orderCount)
                    }
                    // Uma encomenda está em um lugar só, e uma dupla nunca é do mesmo tropeiro.
                    var orders = table.players.flatMap { $0.orders! } + state.orderCards
                    if case let .choosing(offer?, _, _) = table.phase { orders += offer }
                    #expect(Set(orders).count == orders.count)
                    for (index, info) in TropeadaMap.trails.enumerated() {
                        guard let twin = info.twin, let owner = table.owners[index], let other = table.owners[twin] else { continue }
                        #expect(owner != other && options.players == 4)
                    }
                    #expect(table.isOver || !moves(state).isEmpty)
                })
        }
        #expect(throws: TropeadaRules.InvalidOptions.self) { try TropeadaRules.newGame(options: .init(mules: 7), seed: 1) }
    }

    @Test func drawing() throws {
        let state = try started()
        let seat = state.table.turn
        let first = try #require(TropeadaRules.applying(.drawDeck, to: state))
        #expect(first.table.turn == seat && first.table.phase == .secondDraw)
        #expect(first.table.payments(for: 0).isEmpty && !first.canPlay(.askOrders))
        // A madrinha aberta vale a vez toda, e não pode ser a segunda carta.
        var withLead = state
        withLead.editForTest { $0.market = [Load.lead, 0, 1, 2, 3] }
        #expect(try #require(TropeadaRules.applying(.drawOpen(0), to: withLead)).table.turn != seat)
        withLead.editForTest { $0.phase = .secondDraw }
        #expect(!withLead.canPlay(.drawOpen(0)) && withLead.canPlay(.drawOpen(1)))
        let second = try #require(TropeadaRules.applying(.drawDeck, to: first))
        #expect(second.table.turn != seat && second.table.players[seat].handCount == 6)
        #expect(second.lastPlayed[seat]?.deed == .drew([nil, nil]))
    }

    @Test func payingForTrails() throws {
        var state = try started()
        let seat = state.table.turn, trail = trail("Barra do Sal", "Vila das Flores")
        #expect(TropeadaMap.trails[trail].cargo == nil && TropeadaMap.trails[trail].length == 3)
        state.editForTest {
            $0.players[seat].hand = Load([3, 2, 0, 0, 0, 0, 1])
            $0.players[seat].handCount = 6
        }
        #expect(Set(state.table.payments(for: trail)) == [Load([3]), Load([2, 0, 0, 0, 0, 0, 1]), Load([0, 2, 0, 0, 0, 0, 1])])
        #expect(!state.canPlay(.open(trail, Load([2, 1]))) && !state.canPlay(.open(trail, Load([2]))))
        let next = try #require(TropeadaRules.applying(.open(trail, Load([3])), to: state))
        #expect(next.table.owners[trail] == seat && next.table.players[seat].points == 5)
        #expect(next.table.players[seat].mules == 27 && next.table.players[seat].handCount == 3)
        #expect(!next.table.isOpen(trail))
    }

    @Test func twinTrails() throws {
        let trail = trail("Porto Manso", "Três Cruzes"), twin = TropeadaMap.trails[trail].twin!
        for players in 2...4 {
            var state = try started(.init(players: players))
            state.editForTest { $0.owners[trail] = 1 }
            // Só com quatro a outra continua aberta, e nunca para o mesmo tropeiro.
            #expect(state.table.isOpen(twin) == (players == 4))
            state.editForTest { $0.turn = 1 }
            #expect(!state.table.isOpen(twin))
        }
    }

    @Test func lastRound() throws {
        for players in 2...4 {
            var state = try started(.init(players: players))
            let trail = trail("Barra do Sal", "Vila das Flores")
            state.editForTest {
                $0.turn = 1
                $0.players[1].mules = 5
                $0.players[1].hand = Load([3])
                $0.players[1].handCount = 3
            }
            state = try #require(TropeadaRules.applying(.open(trail, Load([3])), to: state))
            #expect(state.table.turnsLeft == players && !state.isOver)
            var turns: [Int] = []
            while !state.isOver {
                turns.append(state.table.turn)
                // Uma vez inteira: duas cartas do monte.
                state = try #require(TropeadaRules.applying(.drawDeck, to: state))
                state = try #require(TropeadaRules.applying(.drawDeck, to: state))
            }
            #expect(turns == (1...players).map { (1 + $0) % players })
            #expect(state.scores?.count == players && state.winners?.isEmpty == false)
        }
    }

    @Test func longestTrailRevisitsTownsButNotTrails() throws {
        var table = try started().table
        #expect(table.longestTrail(of: 0) == 0)
        // Um laço de três vilas com uma ponta: dá para andar por tudo.
        for (a, b) in [("Pedra Alta", "Olho d'Água"), ("Olho d'Água", "Três Cruzes"), ("Três Cruzes", "Pedra Alta"), ("Três Cruzes", "Barra do Sal")] {
            table.owners[trail(a, b)] = 0
        }
        let all = table.owners.indices.filter { table.owners[$0] == 0 }.reduce(0) { $0 + TropeadaMap.trails[$1].length }
        #expect(table.longestTrail(of: 0) == all)
        // Um segundo ramo em Três Cruzes: do ramo ao laço e ao outro ramo.
        table.owners[trail("Três Cruzes", "Capão do Meio")] = 0
        #expect(table.longestTrail(of: 0) == all + TropeadaMap.trails[trail("Três Cruzes", "Capão do Meio")].length)
        // Um terceiro ramo no mesmo lugar já não cabe no caminho.
        let third = trail("Três Cruzes", "Vila das Flores"), short = TropeadaMap.trails[trail("Três Cruzes", "Barra do Sal")].length
        table.owners[third] = 0
        #expect(table.longestTrail(of: 0) == all + 3 + TropeadaMap.trails[third].length - short)
        #expect(table.isJoined(3, 1, by: 0) && !table.isJoined(3, 1, by: 1) && !table.isJoined(3, 5, by: 0))
    }

    @Test func secretsStaySecret() throws {
        var state = try TropeadaRules.newGame(options: .init(players: 3), seed: 9)
        var random = SeededGenerator(seed: 2)
        for _ in 0..<200 where !state.isOver {
            for seat in 0..<3 {
                let seen = TropeadaRules.observation(of: state, for: Seat(seat))
                for other in 0..<3 where other != seat {
                    #expect(seen.players[other].hand == nil && seen.players[other].orders == nil)
                    #expect(seen.players[other].handCount == state.table.players[other].handCount)
                }
                #expect(seen.players[seat] == state.table.players[seat])
                if case let .choosing(offer, _, _) = seen.phase { #expect((offer != nil) == (seat == state.table.turn)) }
            }
            let pick = random.element(of: moves(state))
            let move = try #require(pick)
            state = try #require(TropeadaRules.applying(move, to: state))
        }
    }
}
