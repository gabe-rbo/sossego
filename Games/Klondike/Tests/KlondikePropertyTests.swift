import CardCore
import KlondikeRules
import SuiteCore
import SuiteTestSupport
import Testing

struct Broken: Error { let text: String }

/// Conferência independente da validação interna das regras.
func checkPosition(_ state: State) throws {
    let cards = allCards(state)
    guard cards.count == 52, Set(cards) == Set([Card].decks()) else { throw Broken(text: "cartas") }
    for column in state.tableau {
        if column.faceUp.isEmpty && !column.faceDown.isEmpty { throw Broken(text: "carta sem virar") }
        for (below, above) in zip(column.faceUp, column.faceUp.dropFirst()) {
            guard below.rank!.rawValue == above.rank!.rawValue + 1, below.suit!.isRed != above.suit!.isRed
            else { throw Broken(text: "sequência inválida") }
        }
    }
    for suit in Suit.allCases {
        for (index, card) in state.foundation(suit).enumerated() {
            guard card.suit == suit, card.rank?.rawValue == index + 1 else { throw Broken(text: "fundação") }
        }
    }
    if let maximum = state.options.passLimit.maximum, state.passesUsed > maximum { throw Broken(text: "passagens") }
}

/// Todo o espaço de jogadas, incluindo as absurdas.
let moveSpace: [Move] = {
    let piles: [Pile] = [.stock, .waste] + Suit.allCases.map(Pile.foundation) + (-1...7).map(Pile.tableau)
    return [.draw, .recycle] + piles.flatMap { from in
        piles.flatMap { to in (-1...14).map { Move.move(from: from, to: to, count: $0) } }
    }
}()

@Suite struct PropertyTests {
    @Test(arguments: allOptions) func randomPlay(options: Options) throws {
        var moves = 0, recycles = 0, back = 0, runs = 0, foundation = 0
        for seed in 0..<200 as Range<UInt64> {
            let match = try checkRules(
                KlondikeRules.self, options: options, seed: seed, maxMoves: 300,
                choose: { state, random in random.element(of: KlondikeRules.legalMoves(in: state)) },
                invariant: checkPosition)
            moves += match.entries.count
            for entry in match.entries {
                switch entry.move {
                case .draw: break
                case .recycle: recycles += 1
                case let .move(from, to, count):
                    if case .foundation = from { back += 1 }
                    if case .foundation = to { foundation += 1 }
                    if count > 1 { runs += 1 }
                }
            }
        }
        print("\(options.draw)/\(options.passLimit): \(moves) jogadas, \(recycles) reciclagens, "
            + "\(foundation) para fundação, \(back) de volta, \(runs) sequências")
        #expect(foundation > 0 && back > 0 && runs > 0)
        #expect((recycles > 0) == (options.passLimit != .one))
    }

    @Test(arguments: allOptions) func legalMovesMatchApplying(options: Options) throws {
        var positions = 0
        for seed in 0..<10 as Range<UInt64> {
            var random = SeededGenerator(seed: seed)
            var state = try KlondikeRules.newGame(options: options, seed: seed)
            for step in 0..<200 {
                let listed = KlondikeRules.legalMoves(in: state)
                if step.isMultiple(of: 10) {
                    let accepted = moveSpace.filter { KlondikeRules.applying($0, to: state) != nil }
                    #expect(Set(accepted) == Set(listed))
                    #expect(listed.count == Set(listed).count)
                    positions += 1
                }
                guard let next = random.element(of: listed) else { break }
                state = try #require(KlondikeRules.applying(next, to: state))
            }
        }
        print("legalMoves: \(positions) posições, \(moveSpace.count) candidatas cada")
    }
}
