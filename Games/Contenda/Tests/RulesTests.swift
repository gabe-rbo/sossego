@testable import ContendaRules
import SuiteCore
import SuiteTestSupport
import Testing

typealias Rules = ContendaRules

/// Uma mesa montada à mão. Os lugares sem terra citada dividem o que sobra.
func table(_ options: ContendaOptions = .classic, seed: UInt64 = 1, turn: Int = 0, phase: Phase = .attack, _ change: (inout ContendaState) -> Void = { _ in }) -> ContendaState {
    var state = try! Rules.newGame(options: options, seed: seed)
    state.table.first = 0
    state.table.turn = turn
    state.table.round = 2
    state.table.phase = phase
    state.table.reserve = 0
    state.table.regional = state.table.regional.map { _ in 0 }
    change(&state)
    return state
}

func place(_ name: String, _ options: ContendaOptions = .classic) -> Int { options.world.names.firstIndex(of: name)! }

func randomMove(_ state: ContendaState, _ random: inout SeededGenerator) -> ContendaMove? {
    let moves = Rules.legalMoves(in: state)
    // Mais ataques do que passadas de vez, para a partida andar.
    let strong = moves.filter { move in
        switch move {
        case .assault, .exchange, .occupy: true
        case .place(_, let count): count == state.table.waiting || random.int(below: 9) == 0
        default: false
        }
    }
    return !strong.isEmpty && random.int(below: 8) > 0 ? random.element(of: strong) : random.element(of: moves)
}

func variants() -> [ContendaOptions] {
    var all: [ContendaOptions] = [.classic, .open, .quick]
    for change in [{ $0.aim = .all }, { $0.exchange = .none }, { $0.exchange = .fixed; $0.map = .twoShores }, { $0.redeploy = .path }, { $0.limitsAdvance = false; $0.aim = .share }, { $0.keepsBonusHome = false; $0.map = .twoShores }] as [(inout ContendaOptions) -> Void] {
        var options = ContendaOptions.classic
        change(&options)
        all.append(options)
    }
    return all
}

struct RulesTests {
    @Test func randomGames() throws {
        for var options in variants() {
            for players in ContendaOptions.playerRange {
                options.players = players
                for seed in 0..<4 {
                    try checkRules(Rules.self, options: options, seed: UInt64(seed), maxMoves: 260, choose: randomMove) { state in
                        let table = state.table, world = table.world
                        try #require(table.troops.allSatisfy { $0 >= 1 })
                        try #require(state.hands.map(\.count) == table.cardCounts)
                        let cards = state.hands.joined() + state.deck + state.discards
                        try #require(cards.sorted() == (options.exchange == .none ? [] : Array(0..<(world.count + 2))))
                        for seat in table.seats { try #require(table.isAlive[seat] == (table.lands(seat) > 0)) }
                        try #require(table.reserve >= 0 && table.regional.allSatisfy { $0 >= 0 })
                        // Sempre há o que fazer.
                        try #require(table.isOver == Rules.legalMoves(in: state).isEmpty)
                        if !table.isOver { try #require(table.isAlive[table.turn]) }
                    }
                }
            }
        }
    }

    @Test func seedIsStableForever() throws {
        let state = try Rules.newGame(options: .classic, seed: 7)
        #expect(state.table.owner == [3, 0, 3, 0, 2, 0, 1, 1, 0, 1, 1, 2, 3, 1, 0, 1, 3, 2, 1, 2, 3, 0, 1, 2, 2, 3, 3, 1, 3, 2, 0, 2, 3, 3, 0, 0, 1, 0, 2, 2])
        #expect(state.table.first == 2)
        #expect(state.goals == [.regions([0, 5], plusOne: true), .eliminate(0), .eliminate(3), .regions([1, 5], plusOne: false)])
        #expect(Array(state.deck.suffix(5)) == [31, 23, 38, 10, 35])
    }

    @Test func dealIsFair() throws {
        for players in ContendaOptions.playerRange {
            var options = ContendaOptions.classic
            options.players = players
            for seed in 0..<30 {
                let state = try Rules.newGame(options: options, seed: UInt64(seed)), table = state.table
                let lands = table.seats.map(table.lands)
                #expect(lands.max()! - lands.min()! <= 1)
                // Quem joga primeiro nunca tem mais terras que o último.
                #expect(lands[table.first] <= lands[(table.first + players - 1) % players])
                #expect(table.owner.contains(ContendaTable.nobody) == (players == 2))
                #expect(Set(state.goals).count == players)
                for seat in table.seats { #expect(state.goals[seat] != .eliminate(seat)) }
            }
        }
    }

    // MARK: Tropas

    @Test func incomeCountsLandsAndRegions() {
        var state = table()
        for index in state.table.owner.indices { state.table.owner[index] = 1 }
        for index in state.table.world.regions[3].territories { state.table.owner[index] = 0 }
        #expect(state.table.income(0) == (3, [0, 0, 0, 2, 0, 0]))
        #expect(state.table.income(1).free == 18)
        state.table.options.landsPerTroop = 3
        #expect(state.table.income(1).free == 12)
        state.table.options.keepsBonusHome = false
        #expect(state.table.income(0) == (5, [0, 0, 0, 0, 0, 0]))
    }

    @Test func bonusStaysHome() {
        let farol = place("Farol"), mirante = place("Mirante")
        let state = table(phase: .place) {
            for index in $0.table.world.regions[3].territories { $0.table.owner[index] = 0 }
            $0.table.owner[mirante] = 0
            $0.table.reserve = 3
            $0.table.regional = [0, 0, 0, 2, 0, 0]
        }
        #expect(state.table.room(at: farol) == 5 && state.table.room(at: mirante) == 3)
        #expect(Rules.applying(.place(at: mirante, count: 4), to: state) == nil)
        #expect(Rules.applying(.endTurn, to: state) == nil)
        let next = Rules.applying(.place(at: farol, count: 3), to: state)!
        #expect(next.table.reserve == 2 && next.table.regional[3] == 0 && next.table.phase == .place)
        #expect(Rules.applying(.place(at: mirante, count: 2), to: next)!.table.phase == .attack)
    }

    // MARK: Ataque

    @Test func attackNeedsTwoTroopsAndAnEnemyNextDoor() {
        let mirante = place("Mirante"), porto = place("Porto Raso"), farol = place("Farol"), grota = place("Grota Fria")
        var state = table {
            for index in $0.table.owner.indices { $0.table.owner[index] = 1 }
            $0.table.owner[mirante] = 0
            $0.table.owner[grota] = 0
            $0.table.troops[mirante] = 4
        }
        #expect(state.table.canAttack(from: mirante, to: porto), "por barco também vale")
        #expect(!state.table.canAttack(from: mirante, to: farol))
        #expect(!state.table.canAttack(from: mirante, to: grota))
        #expect(!state.table.canAttack(from: porto, to: mirante))
        state.table.troops[mirante] = 1
        #expect(!state.table.canAttack(from: mirante, to: porto))
        state.table.troops[mirante] = 4
        state.table.round = 1
        #expect(!state.table.canAttack(from: mirante, to: porto), "a primeira rodada é de paz")
        state.table.options.opensInPeace = false
        #expect(state.table.canAttack(from: mirante, to: porto))
    }

    /// Muitas rolagens: os dados na mesa explicam as perdas, e o empate é de quem defende.
    @Test func diceDecideLosses() {
        let a = place("Mirante"), b = place("Porto Raso")
        var ties = 0, extremes = Set<Int>()
        for (dice, defense) in [(3, 3), (3, 2), (2, 1)] {
            for seed in 0..<400 {
                let state = table {
                    $0.table.options.defenseDice = defense
                    for index in $0.table.owner.indices { $0.table.owner[index] = 1 }
                    $0.table.owner[a] = 0
                    $0.table.troops[a] = Int16(dice + 1)
                    $0.table.troops[b] = Int16(defense == 1 ? 1 : 9)
                    $0.dice = SeededGenerator(seed: UInt64(seed))
                }
                let next = Rules.applying(.attack(from: a, to: b), to: state)!, battle = next.table.battle!
                #expect(battle.attackDice.count == dice && battle.defenseDice.count == defense && battle.rolls == 1)
                let pairs = Array(zip(battle.attackDice.sorted(by: >), battle.defenseDice.sorted(by: >)))
                #expect(battle.defenseLosses == pairs.count { $0 > $1 })
                #expect(battle.attackLosses == pairs.count { $0 <= $1 })
                ties += pairs.count { $0 == $1 }
                extremes.formUnion(battle.attackDice)
                if !battle.isConquest { #expect(next.table.troops[a] == Int16(dice + 1 - battle.attackLosses)) }
            }
        }
        #expect(ties > 100 && extremes == Set(1...6))
    }

    @Test func assaultStopsWhereAsked() {
        let a = place("Mirante"), b = place("Porto Raso")
        var conquests = 0
        for seed in 0..<300 {
            let state = table {
                for index in $0.table.owner.indices { $0.table.owner[index] = 1 }
                $0.table.owner[a] = 0
                $0.table.troops[a] = 12
                $0.table.troops[b] = 6
                $0.dice = SeededGenerator(seed: UInt64(seed))
                $0.goals = [.last, .last, .last, .last]
            }
            #expect(Rules.applying(.assault(from: a, to: b, keep: 12), to: state) == nil)
            let next = Rules.applying(.assault(from: a, to: b, keep: 5), to: state)!, battle = next.table.battle!
            #expect(battle.attackLosses + battle.defenseLosses >= 6)
            if battle.isConquest {
                conquests += 1
                #expect(next.table.owner[b] == 0 && next.table.hasConquered)
                guard case .occupy(_, _, let extra) = next.table.phase else { continue }
                #expect(extra <= 2)
                let moved = Rules.applying(.occupy(extra), to: next)!
                #expect(moved.table.phase == .attack && Int(moved.table.troops[b]) == 1 + extra)
                #expect(Int(moved.table.troops[a] + moved.table.troops[b]) == 12 - battle.attackLosses)
            } else {
                #expect((3...5).contains(next.table.troops[a]))
            }
        }
        #expect(conquests > 100 && conquests < 290)
    }

    @Test func openAdvanceTakesEverybody() {
        let a = place("Mirante"), b = place("Porto Raso")
        for seed in 0..<50 {
            let state = table(.open) {
                for index in $0.table.owner.indices { $0.table.owner[index] = 1 }
                $0.table.owner[a] = 0
                $0.table.troops[a] = 20
                $0.table.troops[b] = 1
                $0.dice = SeededGenerator(seed: UInt64(seed))
            }
            let next = Rules.applying(.assault(from: a, to: b, keep: 1), to: state)!
            guard next.table.battle!.isConquest, case .occupy(_, _, let extra) = next.table.phase else { continue }
            #expect(next.table.troops[b] == 3 && extra == Int(next.table.troops[a]) - 1)
            #expect(Rules.applying(.occupy(extra + 1), to: next) == nil)
            #expect(Rules.applying(.occupy(0), to: next)!.table.troops[b] == 3)
        }
    }

    // MARK: Remanejar

    @Test func troopsMoveOnce() {
        let a = place("Pedra Alta"), b = place("Neblina"), c = place("Três Picos")
        let state = table {
            for index in $0.table.owner.indices { $0.table.owner[index] = 1 }
            for index in [a, b, c] { $0.table.owner[index] = 0 }
            ($0.table.troops[a], $0.table.troops[b], $0.table.troops[c]) = (5, 3, 1)
            $0.table.battle = Battle(from: a, to: c, attacker: 0, defender: 1, attackDice: [6], defenseDice: [1])
        }
        #expect(Rules.applying(.redeploy(from: a, to: c, count: 1), to: state) == nil, "só entre vizinhas")
        #expect(Rules.applying(.redeploy(from: a, to: b, count: 5), to: state) == nil, "uma tropa fica")
        let next = Rules.applying(.redeploy(from: a, to: b, count: 4), to: state)!
        #expect(next.table.troops[b] == 7 && next.table.movable(b) == 3)
        #expect(next.table.battle == nil, "a batalha anterior sai do mapa")
        #expect(Rules.applying(.redeploy(from: b, to: c, count: 4), to: next) == nil)
        let last = Rules.applying(.redeploy(from: b, to: c, count: 3), to: next)!
        #expect(last.table.troops[c] == 4 && last.table.movable(b) == 0)
        // Depois de remanejar não se ataca nem se troca mais.
        #expect(!Rules.legalMoves(in: last).contains { if case .attack = $0 { true } else { false } })
        #expect(!last.table.canExchange)
    }

    @Test func pathMovesOnceAndFar() {
        let a = place("Pedra Alta"), b = place("Neblina"), c = place("Três Picos"), far = place("Lajedo")
        let state = table(.open) {
            for index in $0.table.owner.indices { $0.table.owner[index] = 1 }
            for index in [a, b, c, far] { $0.table.owner[index] = 0 }
            $0.table.troops[a] = 5
        }
        #expect(Rules.applying(.redeploy(from: a, to: far, count: 1), to: state) == nil)
        let next = Rules.applying(.redeploy(from: a, to: c, count: 4), to: state)!
        #expect(next.table.troops[c] == state.table.troops[c] + 4)
        #expect(Rules.legalMoves(in: next) == [.endTurn])
    }

    // MARK: Cartas

    @Test func setsAreThreeEqualOrThreeDifferent() {
        let world = World.innerSea, wild = world.count
        #expect(ContendaCards.isSet([0, 3, 6], in: world) && ContendaCards.isSet([0, 1, 2], in: world))
        #expect(!ContendaCards.isSet([0, 3, 1], in: world) && !ContendaCards.isSet([0, 0, 0], in: world) && !ContendaCards.isSet([0, 3], in: world))
        #expect(ContendaCards.isSet([0, 1, wild], in: world) && ContendaCards.isSet([0, 3, wild], in: world) && ContendaCards.isSet([0, wild, wild + 1], in: world))
        // Cinco cartas sempre têm uma troca.
        var random = SeededGenerator(seed: 3)
        for _ in 0..<2000 { #expect(!ContendaCards.sets(in: Array(random.shuffled(0..<(world.count + 2)).prefix(5)), world: world).isEmpty) }
        #expect((0..<9).map(ContendaCards.growingValue) == [4, 6, 8, 10, 12, 15, 20, 25, 30])
        var fixed = ContendaOptions.classic
        fixed.exchange = .fixed
        #expect([[0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 1, 2], [0, 3, wild], [0, 1, wild], [0, wild, wild + 1]]
            .map { ContendaCards.value($0, options: fixed, exchanges: 5) } == [4, 6, 8, 10, 4, 10, 10])
    }

    @Test func exchangePaysAndMarksOwnLands() {
        let state = table(phase: .place) {
            $0.table.owner[0] = 0
            $0.table.owner[1] = 1
            $0.table.owner[2] = 0
            $0.hands[0] = [0, 1, 2, 3]
            $0.table.cardCounts[0] = 4
            $0.table.exchanges = 2
            $0.table.reserve = 3
        }
        #expect(Rules.applying(.exchange([0, 1, 3]), to: state) == nil && Rules.applying(.exchange([0, 1, 5]), to: state) == nil)
        let next = Rules.applying(.exchange([0, 1, 2]), to: state)!
        #expect(next.table.reserve == 11 && next.hands[0] == [3] && next.discards == [0, 1, 2] && next.table.exchanges == 3)
        #expect(next.table.troops[0] == state.table.troops[0] + 2 && next.table.troops[1] == state.table.troops[1])
    }

    @Test func fiveCardsMustBeExchanged() {
        let state = table(phase: .place) {
            $0.hands[0] = [0, 1, 2, 3, 4, 5, 6, 7]
            $0.table.cardCounts[0] = 8
            $0.table.reserve = 3
        }
        let mine = state.table.owner.firstIndex(of: 0)!
        #expect(Rules.applying(.place(at: mine, count: 1), to: state) == nil)
        let once = Rules.applying(.exchange([0, 1, 2]), to: state)!
        #expect(once.table.mustExchange, "ainda são cinco")
        let twice = Rules.applying(.exchange([3, 4, 5]), to: once)!
        #expect(Rules.applying(.place(at: mine, count: 1), to: twice) != nil)
    }

    @Test func forgottenCardsCanStillBeExchangedBeforeAttacking() {
        let a = place("Mirante"), b = place("Porto Raso")
        var state = table {
            $0.hands[0] = [0, 1, 2]
            $0.table.cardCounts[0] = 3
            $0.table.owner[a] = 0
            $0.table.owner[b] = 1
            $0.table.troops[a] = 9
            $0.goals[0] = .last
        }
        #expect(Rules.applying(.exchange([0, 1, 2]), to: state)!.table.phase == .place)
        state = Rules.applying(.attack(from: a, to: b), to: state)!
        #expect(!state.table.canExchange)
    }

    @Test func oneCardForAConqueringTurn() {
        let state = table { $0.goals = [.last, .last, .last, .last] }
        #expect(Rules.applying(.endTurn, to: state)!.table.cardCounts == [0, 0, 0, 0])
        var other = state
        other.table.hasConquered = true
        let next = Rules.applying(.endTurn, to: other)!
        #expect(next.table.cardCounts == [1, 0, 0, 0] && next.table.turn == 1 && next.hands[0] == [state.deck.last!])
        // Sem monte, as cartas trocadas voltam embaralhadas.
        other.discards = other.deck
        other.deck = []
        #expect(Rules.applying(.endTurn, to: other)!.deck.count == 41)
    }

    // MARK: Fim

    private func finalBlow(_ options: ContendaOptions = .classic, _ change: (inout ContendaState) -> Void) -> ContendaState {
        let a = place("Mirante", options), b = place("Porto Raso", options)
        var seed: UInt64 = 0
        while true {
            let state = table(options) {
                for index in $0.table.owner.indices { $0.table.owner[index] = Int8(index % 2 == 0 ? 0 : 2) }
                $0.table.owner[a] = 0
                $0.table.owner[b] = 1
                for index in 3..<max(3, options.players) {
                    $0.table.owner[20 + index] = Int8(index)
                }
                $0.table.troops[a] = 30
                $0.table.troops[b] = 1
                $0.goals = Array(repeating: .last, count: options.players)
                $0.dice = SeededGenerator(seed: seed)
                change(&$0)
            }
            let next = Rules.applying(.assault(from: a, to: b, keep: 1), to: state)!
            if next.table.battle!.isConquest { return next }
            seed += 1
        }
    }

    @Test func eliminatingTakesCardsAndMeetsTheGoal() {
        let next = finalBlow {
            $0.goals = [.eliminate(1), .last, .eliminate(1), .last]
            ($0.hands[0], $0.hands[1]) = ([4], [2, 9])
            $0.table.cardCounts = [1, 2, 0, 0]
        }
        #expect(next.hands[0] == [2, 4, 9] && next.table.cardCounts == [3, 0, 0, 0] && !next.table.isAlive[1])
        #expect(next.table.phase == .over(winner: 0, .goal))
        #expect(Rules.status(of: next) == .finished(.won(by: [Seat(0)])))
    }

    @Test func aTargetTakenByAnotherChangesTheGoal() {
        let next = finalBlow { $0.goals = [.last, .last, .eliminate(1), .eliminate(2)] }
        #expect(next.goals == [.last, .last, .lands(23), .eliminate(2)] && !next.table.isOver)
    }

    @Test func losingEverybodyEndsTheGame() {
        #expect(finalBlow { $0.table.isPerson = [false, true, false, false] }.table.phase == .over(winner: 0, .peopleOut))
        #expect(!finalBlow { $0.table.isPerson = [false, true, true, false] }.table.isOver)
        #expect(!finalBlow { $0.table.isPerson = [false, false, false, false] }.table.isOver)
    }

    @Test func lastOneWins() {
        var options = ContendaOptions.classic
        options.players = 2
        let next = finalBlow(options) { for index in $0.table.owner.indices where $0.table.owner[index] == 2 { $0.table.owner[index] = ContendaTable.nobody } }
        #expect(next.table.phase == .over(winner: 0, .last), "terras sem dono não contam")
    }

    @Test func goalsReadTheMap() {
        var state = table { for index in $0.table.owner.indices { $0.table.owner[index] = 1; $0.table.troops[index] = 1 } }
        func isMet(_ goal: Goal) -> Bool { goal.isMet(by: 0, in: state.table) }
        for index in 0..<17 { state.table.owner[index] = 0 }
        #expect(isMet(.lands(17)) && !isMet(.lands(18)) && !isMet(.garrisons(1)))
        #expect(isMet(.regions([0, 1], plusOne: false)) && !isMet(.regions([0, 1], plusOne: true)) && isMet(.regions([1], plusOne: true)) && !isMet(.regions([0, 3], plusOne: false)))
        for index in 0..<16 { state.table.troops[index] = 2 }
        #expect(isMet(.garrisons(16)) && !isMet(.garrisons(17)))
        #expect(!isMet(.eliminate(1)))
    }

    @Test func roundLimitCountsLands() {
        var options = ContendaOptions.classic
        options.rounds = 10
        let state = table(options, turn: 3) {
            $0.table.round = 10
            for index in $0.table.owner.indices { $0.table.owner[index] = Int8(index % 4) }
            $0.table.owner[0] = 2
            $0.goals = [.last, .last, .last, .last]
        }
        #expect(Rules.applying(.endTurn, to: state)!.table.phase == .over(winner: 2, .rounds))
    }

    /// O objetivo só vale na própria vez: quem já o tem cumprido ganha quando ela começa.
    @Test func goalIsCheckedAsTheTurnBegins() {
        let state = table { $0.goals = [.last, .lands(1), .last, .last] }
        #expect(!state.table.isOver)
        #expect(Rules.applying(.endTurn, to: state)!.table.phase == .over(winner: 1, .goal))
    }

    @Test func brokenOptionsAreRefused() {
        var options = ContendaOptions.classic
        options.players = 9
        #expect(throws: ContendaError.self) { try Rules.newGame(options: options, seed: 1) }
    }
}
