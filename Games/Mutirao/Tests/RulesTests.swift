import SuiteCore
import SuiteTestSupport
import Testing
@testable import MutiraoRules

typealias State = MutiraoRules.State
typealias Move = MutiraoRules.Move
typealias Options = MutiraoOptions

let everyVariant: [Options] = Options.playerRange.flatMap { players in
    ComputerLevel.allCases.map { level in
        var options = Options(players: players, level: level)
        if level == .casual { options.partners = .person }
        if level == .forte { options.aids = 2; options.role = .pilot }
        if level == .mestre { options.cardsToCure = 4 }
        return options
    }
}

/// Uma jogada legal qualquer, sem preferir as que têm muitas variações.
func anyMove(_ state: State, _ random: inout SeededGenerator) -> Move? {
    let moves = MutiraoRules.legalMoves(in: state)
    func kind(_ move: Move) -> Int {
        switch move {
        case .drive: 0
        case .fly, .charter, .shuttle, .lift: 1
        case .build, .cure: 2
        case .treat: 3
        case .give, .take: 4
        case .aid: 5
        case .draw, .infect, .discard: 6
        }
    }
    guard let first = random.element(of: Array(Set(moves.map(kind))).sorted()) else { return nil }
    return random.element(of: moves.filter { kind($0) == first })
}

extension State {
    func after(_ moves: Move...) -> State {
        moves.reduce(self) { state, move in
            guard let next = MutiraoRules.applying(move, to: state) else {
                Issue.record("ilegal: \(move)")
                return state
            }
            return next
        }
    }

    /// Uma mesa limpa: sem casos, todos no começo e as mãos pedidas.
    static func bare(_ roles: [Role], hands: [[Card]] = []) -> State {
        var state = State(options: Options(players: roles.count), seed: 1)
        state.roles = roles
        state.cases = state.cases.map { _ in 0 }
        state.hands = roles.indices.map { hands.indices.contains($0) ? hands[$0] : [] }
        return state
    }

    mutating func set(_ count: Int, _ disease: Disease, in city: City) { cases[city.rawValue * 4 + disease.rawValue] = UInt8(count) }
}

func city(_ name: String) -> City { City.all.first { $0.name == name }! }
func cards(_ disease: Disease, _ count: Int) -> [Card] { (0..<count).map { Card(rawValue: disease.rawValue * 12 + $0) } }

@Suite struct AtlasTests {
    @Test func mapIsConnectedAndPlanar() {
        #expect(Atlas.names.count == 48 && Set(Atlas.names).count == 48 && Atlas.points.count == 48)
        #expect(City.all.allSatisfy { a in City.all.allSatisfy { a.distance(to: $0) < 12 && a.distance(to: $0) == $0.distance(to: a) } })
        #expect(City.all.allSatisfy { $0.neighbors.count >= 2 })
        #expect(Set(Atlas.links.map { "\($0.0.rawValue)-\($0.1.rawValue)" }).count == Atlas.links.count)
        func side(_ p: City, _ q: City, _ r: City) -> Double {
            (q.position.x - p.position.x) * (r.position.y - p.position.y) - (q.position.y - p.position.y) * (r.position.x - p.position.x)
        }
        for (index, one) in Atlas.links.enumerated() {
            for two in Atlas.links[(index + 1)...] where Set([one.0, one.1, two.0, two.1]).count == 4 {
                let crosses = side(one.0, one.1, two.0) * side(one.0, one.1, two.1) < 0 && side(two.0, two.1, one.0) * side(two.0, two.1, one.1) < 0
                #expect(!crosses, "\(one.0.name)–\(one.1.name) cruza \(two.0.name)–\(two.1.name)")
            }
        }
    }
}

@Suite struct RulesTests {
    /// Partidas inteiras ao acaso, em todas as variantes, sem perder nem criar cartas.
    @Test(arguments: 0..<45) func randomGamesHold(seed: Int) throws {
        let options = everyVariant[seed % everyVariant.count]
        try checkRules(
            MutiraoRules.self, options: options, seed: UInt64(seed), maxMoves: 400, choose: anyMove,
            invariant: { state in
                let all = state.deck.filter { $0 != .epidemic } + state.discard + state.hands.joined()
                #expect(all.count == 48 + options.aids && Set(all).count == all.count)
                #expect(state.deck.count { $0 == .epidemic } == state.epidemicsLeft || state.phase == .over)
                #expect(state.piles.reduce(0, +) == state.deck.count && state.layers.reduce(0, +) == state.threats.count)
                #expect(Set(state.threats + state.threatDiscard).count == state.threats.count + state.threatDiscard.count)
                #expect(state.cases.allSatisfy { $0 <= 3 } && state.posts.count <= State.maxPosts)
                for (seat, hand) in state.hands.enumerated() where hand.count > State.handLimit { #expect(state.phase == .discard(seat) || state.phase == .over) }
                #expect((state.phase == .over) == (state.ending != nil))
                // Cada parte do monte ainda por abrir tem uma epidemia.
                var end = state.deck.count
                for (index, size) in state.piles.enumerated() where state.phase != .over {
                    end -= size
                    #expect(state.deck[end..<end + size].count { $0 == .epidemic } == (index > 0 || state.topPile.hasEpidemic ? 1 : 0))
                }
                if state.phase != .over { #expect(!MutiraoRules.legalMoves(in: state).isEmpty) }
                for move in MutiraoRules.legalMoves(in: state) { #expect(MutiraoRules.applying(move, to: state) != nil, "\(move)") }
            })
    }

    @Test func seedIsStableForever() throws {
        let state = try MutiraoRules.newGame(options: Options(), seed: 7)
        #expect(state.threatDiscard.map(\.rawValue) == [28, 44, 15, 41, 4, 0, 16, 37, 19])
        #expect(state.roles.map(\.rawValue) == [0, 5, 2])
        #expect(state.hands.map { $0.map(\.rawValue) } == [[14, 36, 42], [19, 33, 35], [30, 34, 43]])
    }

    @Test func setupFollowsTheRules() throws {
        for options in everyVariant {
            let state = try MutiraoRules.newGame(options: options, seed: 3)
            #expect(state.hands.allSatisfy { $0.count == 6 - options.players })
            #expect(Disease.allCases.reduce(0) { $0 + state.total($1) } == 18 && state.posts == [.start])
            #expect(state.piles.count == options.epidemics && state.piles.max()! - state.piles.min()! <= 1)
            if let role = options.role { #expect(state.roles[0] == role) }
            #expect(Set(state.roles).count == options.players)
        }
        #expect(throws: (any Error).self) { try MutiraoRules.newGame(options: Options(players: 5), seed: 1) }
    }

    @Test func movingSpendsTheRightCard() {
        let manaus = city("Manaus"), brasilia = City.start
        let state = State.bare([.teacher, .nurse], hands: [[Card(manaus), Card(brasilia)]])
        #expect(state.after(.fly(manaus)).hands[0] == [Card(brasilia)])
        #expect(state.after(.charter(manaus)).hands[0] == [Card(manaus)])
        #expect(MutiraoRules.applying(.drive(manaus), to: state) == nil)
        #expect(MutiraoRules.applying(.shuttle(manaus), to: state) == nil)
        #expect(MutiraoRules.applying(.lift(manaus, Card(brasilia)), to: state) == nil)
        let driver = State.bare([.driver, .nurse])
        #expect(driver.after(.drive(city("Belo Horizonte"))).actions == 3)
        #expect(MutiraoRules.applying(.drive(city("Rio")), to: driver) == nil)
        let pilot = State.bare([.pilot, .nurse], hands: [[Card(rawValue: 0)]])
        #expect(pilot.after(.lift(manaus, Card(rawValue: 0))).hands[0].isEmpty)
    }

    /// O caminho mais curto sem gastar cartas usa ligações e postos, e vale como está.
    @Test func routesArePlayable() {
        var state = State.bare([.driver, .teacher])
        #expect(state.route(to: city("Rio"))?.count == 2)
        state.postBits |= 1 << UInt64(city("Natal").rawValue)
        state.turn = 1
        #expect(state.route(to: city("Recife")) == [.shuttle(city("Natal")), .drive(city("Recife"))])
        for target in City.all where target != .start {
            guard let route = state.route(to: target) else { Issue.record("sem caminho"); continue }
            #expect(route.count <= City.start.distance(to: target))
            var next = state
            next.actions = 20
            for move in route { next = next.after(move) }
            #expect(next.places[1] == target)
        }
        #expect(state.route(to: .start) == [])
    }

    @Test func outbreaksSpreadOnce() {
        var state = State.bare([.teacher, .pilot])
        let sp = city("São Paulo"), santos = city("Santos")
        state.set(3, .blue, in: sp)
        state.set(3, .blue, in: santos)
        state.threats = state.threats.filter { $0 != sp } + [sp]
        state.phase = .infect
        state.epidemics = 0
        // Só São Paulo interessa: a segunda carta é outra, longe.
        let far = city("Tabatinga")
        state.threats = [far, sp] + state.threats.filter { $0 != sp && $0 != far }
        state.threats.swapAt(0, state.threats.count - 2)
        state.threats.swapAt(1, state.threats.count - 1)
        let next = state.after(.infect)
        #expect(next.outbreaks == 2 && next.cases(.blue, in: sp) == 3 && next.cases(.blue, in: santos) == 3)
        // O Rio e Curitiba tocam as duas; Bauru, só uma. Belo Horizonte recebe a doença de fora.
        #expect(next.cases(.blue, in: city("Rio")) == 2 && next.cases(.blue, in: city("Curitiba")) == 2)
        #expect(next.cases(.blue, in: city("Bauru")) == 1 && next.cases(.blue, in: city("Belo Horizonte")) == 1)
        #expect(next.turn == 1 && next.actions == 4 && next.phase == .act)
    }

    @Test func inspectorProtects() {
        var state = State.bare([.inspector, .pilot])
        state.places[0] = city("São Paulo")
        #expect(state.isProtected(city("Santos"), from: .blue) && !state.isProtected(city("Foz"), from: .blue))
        state.roles[0] = .nurse
        #expect(!state.isProtected(city("São Paulo"), from: .blue))
        state.remedies[Disease.blue.rawValue] = .found
        #expect(state.isProtected(city("São Paulo"), from: .blue) && !state.isProtected(city("Santos"), from: .blue))
    }

    @Test func curesEndTheGame() {
        var state = State.bare([.researcher, .nurse], hands: [cards(.blue, 4)])
        state.remedies = [.found, .found, .found, .none]
        state.set(1, .green, in: city("Manaus"))
        let won = state.after(.cure(.blue))
        #expect(won.ending == .won && MutiraoRules.status(of: won) == .finished(.won(by: [Seat(0), Seat(1)])))
        state.roles[0] = .teacher
        #expect(MutiraoRules.applying(.cure(.blue), to: state) == nil)
    }

    @Test func treatingAndErasing() {
        var state = State.bare([.teacher, .nurse])
        state.set(3, .purple, in: .start)
        #expect(state.after(.treat(.purple)).cases(.purple, in: .start) == 2)
        state.remedies[Disease.purple.rawValue] = .found
        let clean = state.after(.treat(.purple))
        #expect(clean.remedies[Disease.purple.rawValue] == .erased)
        state.remedies[Disease.purple.rawValue] = .none
        state.turn = 1
        #expect(state.after(.treat(.purple)).total(.purple) == 0)
    }

    @Test func sharingNeedsTheCityCard() {
        let here = Card(City.start), other = Card(rawValue: 0)
        var state = State.bare([.driver, .teacher], hands: [[other, here], [Card(rawValue: 5)]])
        #expect(MutiraoRules.applying(.give(other, 1), to: state) == nil)
        #expect(state.after(.give(here, 1)).hands[1] == [Card(rawValue: 5), here])
        // Do professor dá para pegar qualquer uma.
        #expect(state.after(.take(Card(rawValue: 5), 1)).hands[0].count == 3)
        // Quem passa do limite descarta na hora, e a vez continua.
        state.hands[1] = cards(.green, 7)
        let full = state.after(.give(here, 1))
        #expect(full.phase == .discard(1) && full.decider == 1)
        let back = full.after(.discard(Card(rawValue: 1)))
        #expect(back.phase == .act && back.decider == 0 && back.actions == 3)
    }

    @Test func aidsWork() {
        let hand = Aid.allCases.map { Card($0) }
        var state = State.bare([.driver, .teacher], hands: [hand])
        #expect(state.after(.aid(.shift, nil)).actions == 6)
        #expect(state.after(.aid(.ride, city("Natal"))).places[0] == city("Natal"))
        #expect(state.after(.aid(.grant, city("Natal"))).hasPost(city("Natal")))
        let sick = state.threatDiscard[0]
        #expect(!state.after(.aid(.vaccine, sick)).threatDiscard.contains(sick))
        #expect(MutiraoRules.applying(.aid(.vaccine, state.threats[0]), to: state) == nil)
        state.phase = .infect
        state.hasDrawn = true
        let calm = state.after(.aid(.calm, nil), .infect)
        #expect(calm.threats == state.threats && calm.turn == 1 && !calm.isCalm)
        #expect(MutiraoRules.applying(.aid(.shift, nil), to: state) == nil)
    }

    @Test func epidemicsBringCitiesBack() {
        var state = State.bare([.driver, .teacher])
        let bottom = state.threats[0], out = Set(state.threatDiscard + [bottom])
        state.deck[state.deck.count - 1] = .epidemic
        state.deck[state.deck.count - 2] = Card(rawValue: 0)
        let next = state.after(.draw)
        #expect(next.epidemics == 1 && next.cases(bottom.disease, in: bottom) == 3)
        #expect(Set(next.threatLayers[0]) == out && next.threatDiscard.isEmpty && next.phase == .infect)
    }

    /// Quando o grupo de cima não basta, o próximo contágio também tira do seguinte.
    @Test func nextInfectionReachesDeeperLayers() {
        var state = State.bare([.driver, .teacher])
        state.phase = .infect
        state.hasDrawn = true
        let count = state.threats.count
        #expect(state.nextLayers == 1)
        state.layers = [1, 1, count - 2]
        #expect(state.nextLayers == 2)
        let able = Set(state.threatLayers.prefix(state.nextLayers).joined())
        #expect(Set(state.after(.infect).threatDiscard).subtracting(state.threatDiscard) == able)
        state.layers = [1, count - 1]
        #expect(state.nextLayers == 2)
        state.isCalm = true
        #expect(state.nextLayers == 0)
    }

    @Test func runningOutOfCardsLoses() {
        var state = State.bare([.driver, .teacher])
        state.deck = [Card(rawValue: 1)]
        state.piles = [1]
        state.epidemics = state.options.epidemics
        #expect(state.after(.draw).ending == .cards)
    }
}
