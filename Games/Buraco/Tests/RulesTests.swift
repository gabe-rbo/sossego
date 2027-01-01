import BuracoRules
import CardCore
import SuiteCore
import SuiteTestSupport
import Testing

@Suite struct ContractTests {
    /// Partidas ao acaso em todas as variantes: contrato, conservação das cartas e nenhum beco sem saída.
    @Test(arguments: everyVariant) func randomGames(options: Options) throws {
        let deck = Set(options.deck)
        var finishedHands = 0
        for seed in 0..<25 as Range<UInt64> {
            let match = try checkRules(
                BuracoRules.self, options: options, seed: seed, maxMoves: 700,
                choose: { state, random in
                    let moves = BuracoRules.candidateMoves(in: state)
                    let lays = moves.filter { if case .lay = $0 { true } else { false } }
                    // Baixar quase sempre faz a rodada chegar ao morto e à batida.
                    return random.element(of: !lays.isEmpty && random.chance(4, in: 5) ? lays : moves)
                },
                invariant: { state in
                    let all = state.allCards
                    #expect(all.count == deck.count && Set(all) == deck)
                    #expect(state.phase == .over || state.hands.allSatisfy { !$0.isEmpty })
                    #expect(state.isMatchOver || !BuracoRules.candidateMoves(in: state).isEmpty)
                    for (hand, known) in zip(state.hands, state.known) { #expect(Set(known).isSubset(of: hand)) }
                    for team in state.melds {
                        for meld in team {
                            #expect(Meld.arrange(meld.cards, options: options, keeping: meld.wild) == meld)
                        }
                    }
                    #expect(state.scores == state.results.reduce([0, 0]) { sum, hand in
                        [sum[0] + hand.teams[0].total, sum[1] + hand.teams[1].total]
                    })
                })
            finishedHands += match.state.results.count
        }
        #expect(finishedHands > 5)
    }

    /// Esta distribuição não pode mudar nunca: partidas salvas dependem dela.
    @Test func seedIsStableForever() throws {
        let state = try BuracoRules.newGame(options: .closed, seed: 2026)
        #expect(state.turn == 0 || state.turn == 1)
        #expect(state.hands.map(\.count) == [11, 11] && state.stock.count == 64)
        #expect(state.hands[0].map(\.id) == stableHand)
        let pairs = try BuracoRules.newGame(options: Options(table: .pairs), seed: 2026)
        #expect(pairs.stock.count == 42 && pairs.mortos.map(\.count) == [11, 11])
    }
}

private let stableHand = [31, 95, 23, 106, 84, 104, 82, 85, 94, 86, 30]

@Suite struct TurnTests {
    let long = "4c 7d 9s Jc Qd"

    @Test func undoNeverGoesBackPastAHiddenCard() throws {
        // Sorteia partidas até a pessoa abrir a rodada.
        var match = try (0..<20).lazy.map { try Match<BuracoRules>(options: .closed, seed: $0) }.first { $0.state.turn == 0 }!
        match.play(.draw)
        #expect(!match.canUndo && !match.canRestart)
        match.play(.discard(match.state.hands[0][0]))
        #expect(match.canUndo) // Ninguém respondeu ainda.
        match.play(.draw, by: .computer)
        #expect(match.canUndo) // A carta comprada pelo outro continua escondida.
        match.play(.discard(match.state.hands[1][0]), by: .computer)
        #expect(!match.canUndo)
    }

    @Test func theDealFollowsTheRules() throws {
        for options in everyVariant {
            let state = try BuracoRules.newGame(options: options, seed: 4)
            #expect(state.hands.map(\.count) == Array(repeating: options.handSize, count: options.seatCount))
            #expect(state.mortos.map(\.count) == [11, 11])
            #expect(state.allCards.count { $0.isJoker } == options.jokerCount && state.allCards.count == 104 + options.jokerCount)
        }
    }

    @Test func drawThenDiscardPassesTheTurn() throws {
        let state = try #require(State(options: .closed, hands: [cards(long), cards("3d 5s 8c")], phase: .draw))
        #expect(state.after(.discard(card("4c"))) == nil)
        #expect(state.after(lay("4c 7d 9s")) == nil)
        let drawn = try #require(state.after(.draw))
        #expect(drawn.hands[0].count == 6 && drawn.after(.draw) == nil)
        let next = try #require(drawn.after(.discard(card("4c"))))
        #expect(next.turn == 1 && next.phase == .draw && next.pile == cards("4c"))
        #expect(drawn.after(.discard(card("3d"))) == nil)
    }

    @Test func closedPileNeedsTheTopCardAtOnce() throws {
        let state = try #require(State(
            options: .closed, hands: [cards("5h 6h 9s Jc Qd"), cards("3d 5s 8c")], pile: cards("Kd 3s 7h"), phase: .draw))
        #expect(state.after(.takePile([])) == nil)
        #expect(state.after(.takePile([Play(cards("5h 6h 9s"))])) == nil)
        // Só a de cima pode ser usada: o resto do lixo ainda não está na mão.
        #expect(state.after(.takePile([Play(cards("5h 6h 7h Kd"))])) == nil)
        let taken = try #require(state.after(.takePile([Play(cards("5h 6h 7h"))])))
        #expect(taken.phase == .play && taken.pile.isEmpty && taken.melds[0].count == 1)
        #expect(Set(taken.hands[0]) == Set(cards("9s Jc Qd Kd 3s")))
        #expect(taken.known[0] == cards("Kd 3s"))
        #expect(BuracoRules.destinations(for: cards("5h 6h"), in: state).map(\.move) == [.takePile([Play(cards("5h 6h 7h"))])])
        #expect(BuracoRules.destinations(for: cards("5h"), in: state).isEmpty)
    }

    @Test func pileMayExtendAMeldOnlyWhenTheRuleIsOn() throws {
        for isOn in [true, false] {
            let state = try #require(State(
                options: Options(pileFitsMelds: isOn), hands: [cards("9s Jc Qd"), cards("3d 5s 8c")],
                melds: [[cards("4h 5h 6h")], []], pile: cards("Kd 7h"), phase: .draw))
            #expect((state.after(.takePile([Play(cards("7h"), onto: 0)])) != nil) == isOn)
            #expect(BuracoRules.pileMoves(in: state).isEmpty == !isOn)
        }
    }

    /// Quando as cartas servem em mais de um lugar, as regras dizem todos, e quem escolhe é o jogador.
    @Test func cardsMayGoToMoreThanOneMeld() throws {
        func targets(_ selected: String, _ hand: String, _ melds: [String], pile: String? = nil, _ options: Options = .withoutJokers) throws -> [BuracoRules.Target] {
            let state = try #require(State(
                options: options, hands: [cards(hand), cards("4c 5s 9d")], melds: [melds.map(cards), []],
                pile: cards(pile ?? "Kd"), phase: pile == nil ? .play : .draw))
            let all = BuracoRules.destinations(for: cards(selected), in: state)
            for item in all { #expect(state.after(item.move) != nil) }
            return all.map(\.target)
        }
        let two = ["3h 4h 5h 6h", "9h 10h Jh Qh"], rest = " 9s Jc 3d"
        // O 2 cabe em qualquer jogo limpo; o 8, com a de cima, em um dos dois ou nos dois.
        #expect(try targets("2c", "2c" + rest, two) == [.meld(0), .meld(1)])
        #expect(try targets("8h", "8h" + rest, two, pile: "4d 7h") == [.meld(0), .meld(1)])
        #expect(try targets("7h", "7h" + rest, two) == [.meld(0)])
        #expect(try targets("9s", rest, two).isEmpty)
        // Um jogo novo ou o aumento de outro.
        #expect(try targets("7h 8h 9h'", "7h 8h 9h'" + rest, two) == [.new, .meld(0)])
        #expect(try targets("8h 9h'", "8h 9h'" + rest, two, pile: "4d 7h") == [.new, .meld(0)])
        // O ás na trinca ou na sequência.
        #expect(try targets("Ah", "Ah" + rest, ["As Ad Ac", "Jh Qh Kh"]) == [.meld(0), .meld(1)])
        // Sem a regra de aumentar, o lixo só abre jogo novo; com a de juntar outra carta, a de cima não vai sozinha.
        var closed = Options.withoutJokers
        closed.pileFitsMelds = false
        #expect(try targets("8h 9h'", "8h 9h'" + rest, two, pile: "4d 7h", closed) == [.new])
        #expect(try targets("", "8h" + rest, two, pile: "4d 7h").isEmpty)
        // Com o lixo aberto não há carta para encaixar.
        #expect(try targets("8h 9h'", "8h 9h'" + rest, two, pile: "4d 7h", .open).isEmpty)
        // Só contam jogadas legais: com o morto pego, ficar com uma carta pede uma canastra, e só o primeiro jogo vira uma.
        let last = try #require(State(
            options: .closed, hands: [cards("2c 9d"), cards("4c 5s 9s")],
            melds: [[cards("3h 4h 5h 6h 7h 8h"), cards("10s Js Qs")], []], tookMorto: [true, true]))
        #expect(BuracoRules.destinations(for: cards("2c"), in: last).map(\.target) == [.meld(0)])
    }

    /// A carta de cima e ao menos mais uma da mão, no mesmo jogo.
    @Test func topCardMayNeedAnotherFromTheHand() throws {
        func table(_ needs: Bool, _ hand: String, _ pile: String) throws -> State {
            try #require(State(
                options: Options(pileNeedsHandCard: needs), hands: [cards(hand), cards("4c 5s 9d")],
                melds: [[cards("4h 5h 6h"), cards("Kc Kd Ks")], []], pile: cards(pile), phase: .draw))
        }
        let state = try table(true, "8h 9s Jc Kh 3h", "4d 7h")
        #expect(state.after(.takePile([Play(cards("7h"), onto: 0)])) == nil)
        // A outra carta não pode ir para um jogo diferente nem em outra baixada.
        #expect(state.after(.takePile([Play(cards("7h"), onto: 0), Play(cards("8h"), onto: 0)])) == nil)
        #expect(state.after(.takePile([Play(cards("7h"), onto: 0), Play(cards("Kh"), onto: 1)])) == nil)
        for other in ["8h", "3h"] {
            let taken = try #require(state.after(.takePile([Play(cards("7h \(other)"), onto: 0)])))
            #expect(taken.melds[0][0].cards.count == 5 && taken.hands[0].contains(card("4d")))
        }
        #expect(BuracoRules.pileMoves(in: state) == [.takePile([Play(cards("8h 7h"), onto: 0)]), .takePile([Play(cards("3h 7h"), onto: 0)])])
        // Um jogo novo já usa duas da mão.
        let fresh = try table(true, "8c 9c Jc Qd 3d", "4d 7c")
        #expect(fresh.after(.takePile([Play(cards("7c 8c 9c"))])) != nil)
        // Sem outra que sirva, não dá para levar; sem a regra, a de cima basta.
        #expect(BuracoRules.pileMoves(in: try table(true, "9s Jc Qd 3d", "4d 7h")).isEmpty)
        #expect(BuracoRules.pileMoves(in: try table(false, "9s Jc Qd 3d", "4d 7h")) == [.takePile([Play(cards("7h"), onto: 0)])])
        // O 7 da mão abre o caminho para o 8, nas duas mesas.
        for needs in [true, false] {
            #expect(BuracoRules.pileMoves(in: try table(needs, "7h 9s Jc Qd", "4d 8h")) == [.takePile([Play(cards("7h 8h"), onto: 0)])])
        }
    }

    /// Em partidas inteiras, o aviso de que dá para levar o lixo concorda com experimentar todas as cartas da mão, até três.
    @Test(arguments: everyVariant.filter { $0.pile == .closed }) func pileMovesMissNothing(options: Options) throws {
        var found = 0
        for seed in 0..<3 as Range<UInt64> {
            _ = try Arena.playHand(options: options, seed: seed, player: { _ in BuracoComputer(level: .casual) }) { state, _ in
                guard state.phase == .draw, let top = state.pile.last, !state.needsOpening(team: state.team) else { return }
                let hand = state.hands[state.turn], targets = [nil] + state.melds[state.team].indices.map(Int?.some)
                func works(_ chosen: [Card]) -> Bool {
                    targets.contains { state.after(.takePile([Play(chosen + [top], onto: $0)])) != nil }
                }
                var isPossible = works([])
                for a in hand.indices where !isPossible {
                    isPossible = works([hand[a]])
                    for b in hand.indices.dropFirst(a + 1) where !isPossible {
                        isPossible = works([hand[a], hand[b]])
                            || hand.indices.dropFirst(b + 1).contains { works([hand[a], hand[b], hand[$0]]) }
                    }
                }
                #expect(BuracoRules.pileMoves(in: state).isEmpty == !isPossible, "\(hand.map(\.name)) + \(top.name)")
                if isPossible { found += 1 }
            }
        }
        #expect(found > 0)
    }

    @Test func openPileIsFreeButASingleCardCannotGoStraightBack() throws {
        let state = try #require(State(
            options: .open, hands: [cards(long), cards("3d 5s 8c")], pile: cards("7h"), phase: .draw))
        let taken = try #require(state.after(.takePile([])))
        #expect(taken.after(.discard(card("7h"))) == nil)
        #expect(taken.after(.discard(card("4c"))) != nil)
        let two = try #require(State(
            options: .open, hands: [cards(long), cards("3d 5s 8c")], pile: cards("Kh 7h"), phase: .draw))
        #expect(two.after(.takePile([]), .discard(card("7h"))) != nil)
    }

    @Test func onlyTheOwnSideMeldsGrow() throws {
        let state = try #require(State(
            options: .closed, hands: [cards("7h 9s Jc Qd"), cards("3d 5s 8c")], melds: [[], [cards("4h 5h 6h")]]))
        #expect(state.after(lay("7h", onto: 0)) == nil)
    }
}

@Suite struct GoingOutTests {
    let clean = "3h 4h 5h 6h 7h 8h 9h", dirty = "3h 4h 5h 6h 7h 8h 2c"

    @Test func directMortoKeepsTheTurnAndIndirectPassesIt() throws {
        let state = try #require(State(options: .closed, hands: [cards("4c 5c 6c 9d"), cards("3d 5s 8c")]))
        let indirect = try #require(state.after(lay("4c 5c 6c"), .discard(card("9d"))))
        #expect(indirect.tookMorto == [true, false] && indirect.hands[0].count == 11 && indirect.turn == 1)
        let direct = try #require(State(options: .closed, hands: [cards("4c 5c 6c"), cards("3d 5s 8c")])?
            .after(lay("4c 5c 6c")))
        #expect(direct.turn == 0 && direct.phase == .play && direct.hands[0].count == 11 && direct.mortos.count == 1)
    }

    @Test func eachSideTakesOnlyOneMorto() throws {
        let state = try #require(State(
            options: .closed, hands: [cards("4c 5c 6c 9d"), cards("3d 5s 8c")], tookMorto: [true, false]))
        // Sem canastra não pode bater: precisa guardar pelo menos duas cartas.
        #expect(state.after(lay("4c 5c 6c")) == nil)
    }

    @Test func theCanastraRuleDecidesWhoGoesOut() throws {
        for (meld, rule, allowed) in [(clean, Options.GoingOut.clean, true), (clean, .any, true),
                                      (dirty, .clean, false), (dirty, .any, true)] {
            let state = try #require(State(
                options: Options(goingOut: rule), hands: [cards("4c 5c 6c 9d"), cards("3d 5s Kc")],
                melds: [[cards(meld)], []], tookMorto: [true, true]))
            let end = state.after(lay("4c 5c 6c"), .discard(card("9d")))
            #expect((end != nil) == allowed)
            if let end { #expect(end.phase == .over && end.results.last?.wentOut == 0) }
        }
    }

    @Test func meldingEverythingGoesOutUnlessADiscardIsRequired() throws {
        for required in [false, true] {
            let state = try #require(State(
                options: Options(mustDiscardToGoOut: required), hands: [cards("4c 5c 6c"), cards("3d 5s Kc")],
                melds: [[cards(clean)], []], tookMorto: [true, true]))
            #expect((state.after(lay("4c 5c 6c")) == nil) == required)
        }
        // A exigência não atrapalha o morto direto.
        let morto = State(options: Options(mustDiscardToGoOut: true), hands: [cards("4c 5c 6c"), cards("3d 5s Kc")])
        #expect(morto?.after(lay("4c 5c 6c")) != nil)
    }

    @Test func theLayThatCompletesTheCanastraCanAlsoGoOut() throws {
        let state = try #require(State(
            options: .stbl, hands: [cards("9h"), cards("3d 5s Kc")],
            melds: [[cards("3h 4h 5h 6h 7h 8h")], []], tookMorto: [true, true]))
        #expect(state.after(lay("9h", onto: 0))?.phase == .over)
    }

    @Test func anEmptyStockUsesTheMortoAndThenEndsTheHand() throws {
        let hands = [cards("4c 7d 9s Jc"), cards("3d 5s 8c")]
        let withMorto = try #require(State(options: .closed, hands: hands, stockCount: 0))
        let next = try #require(withMorto.after(.discard(card("4c"))))
        #expect(next.stock.count == 11 && next.mortos.count == 1 && next.phase == .draw)
        // Sem essa regra, o morto fica onde está e a rodada acaba.
        let strict = try #require(State(options: Options(mortoBecomesStock: false), hands: hands, stockCount: 0))
        #expect(strict.after(.discard(card("4c")))?.phase == .over)
        let without = try #require(State(options: .closed, hands: hands, tookMorto: [true, true], stockCount: 0))
        let end = try #require(without.after(.discard(card("4c"))))
        #expect(end.phase == .over && end.results.last?.wentOut == nil)
        // Se o morto virou monte, quem não o pegou ainda pode bater com a canastra.
        let orphan = try #require(State(
            options: .stbl, hands: [cards("4c 5c 6c"), cards("3d 5s Kc")], melds: [[cards(clean)], []],
            mortos: [], tookMorto: [false, true]))
        #expect(orphan.after(lay("4c 5c 6c"))?.phase == .over)
    }
}

@Suite struct ScoreTests {
    /// Vale também num sistema em inglês, que escreveria "1,500".
    @Test func matchLengthsAreWrittenInPortuguese() {
        #expect(BuracoOptions.Target.allCases.map(\.name).contains("1.500 pontos"))
    }

    private func final(_ options: Options, tookMorto: [Bool] = [true, false], mortos: [[Card]]? = nil) throws -> State {
        // Lado 0: canastra limpa de 3 a 9 (45 + 200) e sequência 4-5-6 (15). Lado 1: ás, 2 e coringa na mão.
        let state = try #require(State(
            options: options, hands: [cards("4c 5c 6c"), cards("As 2d *")],
            melds: [[cards("3h 4h 5h 6h 7h 8h 9h")], [cards("10s Js Qs")]], mortos: mortos, tookMorto: tookMorto))
        return try #require(state.after(lay("4c 5c 6c")))
    }

    private func parts(_ state: State, _ team: Int) -> [Int]? {
        (state.results.last?.teams[team]).map { [$0.cards, $0.canastras, $0.goingOut, $0.morto, $0.inHand] }
    }

    @Test func addsEverythingUp() throws {
        let end = try final(.closed)
        #expect(parts(end, 0) == [60, 200, 100, 0, 0])
        #expect(parts(end, 1) == [30, 0, 0, -100, -45])
        #expect(end.scores == [360, -115])
    }

    @Test func houseRulesChangeTheValues() throws {
        let end = try final(Options(mortoPenalty: .never, jokerPoints: 50, twoPoints: 20, goingOutPoints: 50))
        #expect(end.scores == [310, 30 - 85])
    }

    @Test func everyValueCanBeSet() throws {
        let end = try final(Options(
            jokerPoints: 30, twoPoints: 15, acePoints: 10, cleanPoints: 300, goingOutPoints: 0))
        #expect(parts(end, 0) == [60, 300, 0, 0, 0])
        #expect(parts(end, 1) == [30, 0, 0, -100, -55])
    }

    @Test func theMortoPenaltyFollowsTheRule() throws {
        func penalties(_ rule: Options.MortoPenalty, _ tookMorto: [Bool], _ mortos: [[Card]]? = nil) throws -> [Int]? {
            try final(Options(mortoPenalty: rule), tookMorto: tookMorto, mortos: mortos).results.last?.teams.map(\.morto)
        }
        // Com os dois mortos já no monte, ninguém os pegou.
        #expect(try Options.MortoPenalty.allCases.map { try penalties($0, [false, false], []) }
            == [[0, 0], [0, 0], [-100, -100]])
        #expect(try Options.MortoPenalty.allCases.map { try penalties($0, [true, false]) }
            == [[0, 0], [0, -100], [0, -100]])
    }

    @Test func theMatchGoesOnUntilTheTargetWithoutATie() throws {
        func finish(_ target: Options.Target, _ scores: [Int]) throws -> State {
            let state = try #require(State(
                options: Options(target: target), hands: [cards("4c 5c 6c"), cards("As 2d *")],
                melds: [[cards("3h 4h 5h 6h 7h 8h 9h")], [cards("10s Js Qs")]], tookMorto: [true, false], scores: scores))
            return try #require(state.after(lay("4c 5c 6c")))
        }
        let going = try finish(.short, [0, 0])
        #expect(BuracoRules.status(of: going) == .playing && BuracoRules.seatToMove(in: going) == Seat(0))
        let next = try #require(going.after(.nextHand))
        #expect(next.handNumber == 2 && next.starter == 1 && next.scores == going.scores && next.phase == .draw)
        #expect(try BuracoRules.status(of: finish(.short, [1140, 0])) == .finished(.won(by: [Seat(0)])))
        #expect(try BuracoRules.status(of: finish(.short, [1140, 1615])) == .playing)
        #expect(try BuracoRules.status(of: finish(.singleHand, [0, 0])) == .finished(.won(by: [Seat(0)])))
        #expect(try BuracoRules.status(of: finish(.singleHand, [0, 475])) == .finished(.draw))
        #expect(going.after(.draw) == nil)
    }

    @Test func aVulnerableSideOpensWithSeventyFive() throws {
        func state(_ score: Int, _ isOn: Bool = true) throws -> State {
            try #require(State(
                options: Options(openingMinimum: isOn ? 75 : 0), hands: [cards("9h 10h Jh Qh Kd Ks Kc As Ad Ac 3c 6s"), cards("3d 5s")],
                scores: [score, 0]))
        }
        #expect(try state(700).after(lay("9h 10h Jh")) != nil)
        #expect(try state(750, false).after(lay("9h 10h Jh")) != nil)
        #expect(try state(750).after(lay("9h 10h Jh")) == nil)
        // Desde o começo, também em rodada única: 40 pontos bastam para 40 e não para 50.
        for minimum in [40, 50] {
            let early = try #require(State(
                options: Options(target: .singleHand, openingMinimum: minimum, openingAlways: true),
                hands: [cards("9h 10h Jh Qh 3c 6s"), cards("3d 5s")]))
            #expect((early.after(lay("9h 10h Jh Qh")) != nil) == (minimum == 40))
        }
        // Dois jogos de uma vez somam: 40 dos quatro de copas e 45 dos ases.
        let selected = cards("9h 10h Jh Qh As Ad Ac")
        let plays = try #require(BuracoRules.plays(for: selected, in: state(750)))
        #expect(plays.count == 2)
        let opened = try #require(try state(750).after(.lay(plays)))
        #expect(opened.after(lay("Kd Ks Kc")) != nil)
    }
}

@Suite struct ObservationTests {
    /// Sortear de novo tudo o que está escondido não muda o que o lugar vê.
    @Test(arguments: everyVariant) func hidesWhatTheSeatCannotSee(options: Options) throws {
        var random = SeededGenerator(seed: 5)
        var state = try BuracoRules.newGame(options: options, seed: 9)
        for _ in 0..<150 {
            guard let move = random.element(of: BuracoRules.candidateMoves(in: state)) else { break }
            state = try #require(BuracoRules.applying(move, to: state))
            guard state.phase != .over else { break }
            for seat in 0..<options.seatCount {
                let seen = BuracoRules.observation(of: state, for: Seat(seat))
                let other = State(imagining: seen, random: &random)
                #expect(BuracoRules.observation(of: other, for: Seat(seat)) == seen)
                #expect(Set(other.allCards) == Set(state.allCards) && other.allCards.count == state.allCards.count)
            }
        }
    }
}
