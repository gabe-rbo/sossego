import SearchKit
import SuiteCore
import SuiteTestSupport
import Testing
@testable import TrilhaRules

/// As regras escritas com listas de linhas e conjuntos, sem mapas de bits.
private enum Naive {
    typealias P = TrilhaPoint

    static func point(_ name: String) -> P { P.all.first { $0.name == name }! }

    /// As dezesseis linhas do tabuleiro, lidas do desenho.
    static let lines: [[P]] = [
        "a7 d7 g7", "b6 d6 f6", "c5 d5 e5", "a4 b4 c4", "e4 f4 g4", "c3 d3 e3", "b2 d2 f2", "a1 d1 g1",
        "a7 a4 a1", "b6 b4 b2", "c5 c4 c3", "d7 d6 d5", "d3 d2 d1", "e5 e4 e3", "f6 f4 f2", "g7 g4 g1",
    ].map { $0.split(separator: " ").map { point(String($0)) } }
    static let diagonals: [[P]] = ["a7 b6 c5", "g7 f6 e5", "a1 b2 c3", "g1 f2 e3"]
        .map { $0.split(separator: " ").map { point(String($0)) } }

    static func lines(_ rules: TrilhaRuleSet) -> [[P]] { rules.hasDiagonals ? lines + diagonals : lines }

    static func neighbors(_ p: P, _ rules: TrilhaRuleSet) -> Set<P> {
        Set(lines(rules).flatMap { line in
            [(0, 1), (1, 0), (1, 2), (2, 1)].filter { line[$0.0] == p }.map { line[$0.1] }
        })
    }

    static func stones(_ s: TrilhaPosition, _ color: TrilhaColor) -> Set<P> { Set(P.all.filter { s.color(at: $0) == color }) }

    static func removable(_ stones: Set<P>, _ rules: TrilhaRuleSet) -> Set<P> {
        guard rules.protectsMills else { return stones }
        let safe = Set(lines(rules).filter { stones.isSuperset(of: $0) }.joined())
        let loose = stones.subtracting(safe)
        return loose.isEmpty ? stones : loose
    }

    static func legal(_ s: TrilhaPosition) -> Set<TrilhaMove> {
        let color = s.colorToMove, own = stones(s, color), enemy = stones(s, color.opposite)
        let empty = Set(P.all).subtracting(own).subtracting(enemy)
        guard own.count + s.hand(of: color) >= 3 else { return [] }
        var result: Set<TrilhaMove> = []
        let flies = s.rules.allowsFlying && own.count == 3
        let origins: [P?] = s.hand(of: color) > 0 ? [nil] : own.map { $0 }
        for origin in origins {
            for target in empty {
                if let origin, !flies, !neighbors(origin, s.rules).contains(target) { continue }
                let next = own.subtracting(origin.map { [$0] } ?? []).union([target])
                let closed = lines(s.rules).filter { $0.contains(target) && next.isSuperset(of: $0) }.count
                let takes = min(enemy.count, closed == 0 ? 0 : s.rules.doubleTakesTwo ? closed : 1)
                if takes == 0 { result.insert(TrilhaMove(from: origin, to: target)); continue }
                for one in removable(enemy, s.rules) {
                    if takes == 1 { result.insert(TrilhaMove(from: origin, to: target, taking: [one])); continue }
                    for two in removable(enemy.subtracting([one]), s.rules) {
                        result.insert(TrilhaMove(from: origin, to: target, taking: [one, two]))
                    }
                }
            }
        }
        return result
    }
}

private func rules(_ seed: UInt64) -> TrilhaRuleSet {
    TrilhaRuleSet(hasDiagonals: seed % 3 == 1, allowsFlying: seed % 2 == 0, doubleTakesTwo: seed % 5 < 2,
                  protectsMills: seed % 7 < 5)
}

/// Prefere capturas, para as partidas ao acaso chegarem ao fim.
private func eager(_ moves: [TrilhaMove], _ random: inout SeededGenerator) -> TrilhaMove? {
    let captures = moves.filter { !$0.captures.isEmpty }
    return random.element(of: captures.isEmpty || random.chance(1, in: 4) ? moves : captures)
}

private func state(_ white: String, _ black: String, _ color: TrilhaColor, hands: (Int, Int) = (0, 0),
                   rules: TrilhaRuleSet = TrilhaRuleSet()) throws -> TrilhaState {
    let (whites, blacks) = (white.split(separator: " ").map(String.init), black.split(separator: " ").map(String.init))
    let text = String(TrilhaPoint.all.map { whites.contains($0.name) ? "W" : blacks.contains($0.name) ? "B" : "." } as [Character])
    return TrilhaState(position: try #require(TrilhaPosition(
        text, whiteHand: hands.0, blackHand: hands.1, colorToMove: color, rules: rules)))
}

@Suite struct RulesTests {
    @Test func followsTheContract() throws {
        for seed in 0..<40 as Range<UInt64> {
            try checkRules(
                TrilhaRules.self, options: .init(rules: rules(seed), opponent: .person), seed: seed, maxMoves: 150,
                choose: { state, random in eager(state.legalMoves, &random) },
                invariant: { state in
                    let position = state.position
                    #expect(position.total(.white) <= position.rules.pieces && position.total(.black) <= position.rules.pieces)
                    #expect(state.ending != nil || !state.legalMoves.isEmpty)
                })
        }
    }

    @Test func agreesWithTheNaiveRules() throws {
        var random = SeededGenerator(seed: 6)
        var endings: [String: Int] = [:], pairs = 0
        for seed in 0..<300 as Range<UInt64> {
            var state = try TrilhaRules.newGame(options: .init(rules: rules(seed), opponent: .person), seed: seed)
            for point in TrilhaPoint.all {
                #expect(state.position.neighbors(of: point) == Naive.neighbors(point, state.position.rules))
            }
            while state.ending == nil {
                let position = state.position
                let moves = position.legalMoves
                #expect(Set(moves) == Naive.legal(position) && Set(moves).count == moves.count)
                // A busca em posições calmas segue exatamente as capturas.
                var noisy: [TrilhaMove] = []
                position.generateMoves(into: &noisy, noisyOnly: true)
                #expect(Set(noisy) == Set(moves.filter { !$0.captures.isEmpty }))
                pairs += moves.contains { $0.captures.count == 2 } ? 1 : 0
                // Parte das partidas evita capturas, para o tabuleiro ficar cheio e alguém ficar preso.
                let calm = moves.filter { $0.captures.isEmpty }
                let move = seed % 4 == 1 && !calm.isEmpty ? random.element(of: calm)! : eager(moves, &random)!
                state = try #require(TrilhaRules.applying(move, to: state))
            }
            switch state.ending! {
            case .won(let winner, let loss):
                #expect(winner == state.position.colorToMove.opposite && Naive.legal(state.position).isEmpty)
                #expect((loss == .reduced) == (state.position.total(winner.opposite) < 3))
                endings[loss.rawValue, default: 0] += 1
            case .repetition: endings["repetição", default: 0] += 1
            case .quiet: endings["parada", default: 0] += 1
            case .full: endings["cheio", default: 0] += 1
            }
        }
        #expect(endings["reduced", default: 0] > 100 && endings["blocked", default: 0] > 5, "\(endings)")
        #expect(pairs > 20)
    }

    /// Posições alcançadas pondo as primeiras peças, sem capturas possíveis: 24 × 23 × 22 × 21 sequências.
    @Test func countsTheFirstPlacements() {
        func count(_ position: TrilhaPosition, _ depth: Int) -> Int {
            depth == 0 ? 1 : position.legalMoves.reduce(0) { $0 + count(position.playing($1), depth - 1) }
        }
        #expect((1...4).map { count(TrilhaPosition(), $0) } == [24, 552, 12144, 255_024])
    }

    @Test func millsProtectTheirPieces() throws {
        // As pretas têm uma trilha em a1 d1 g1 e uma peça solta em e4.
        let start = try state("a7 d7 g4 b2", "a1 d1 g1 e4", .white)
        let closing = start.legalMoves.filter { $0.name.hasPrefix("g4-g7") }
        #expect(closing.map(\.name) == ["g4-g7xe4"])
        // Sem peça solta, qualquer uma pode sair.
        let onlyMill = try state("a7 d7 g4 b2", "a1 d1 g1", .white)
        #expect(Set(onlyMill.legalMoves.filter { $0.name.hasPrefix("g4-g7") }.map(\.name)) == ["g4-g7xa1", "g4-g7xd1", "g4-g7xg1"])
        // Com a regra desligada, também.
        let open = try state("a7 d7 g4 b2", "a1 d1 g1 e4", .white, rules: .init(protectsMills: false))
        #expect(open.legalMoves.filter { $0.name.hasPrefix("g4-g7") }.count == 4)
    }

    @Test func aDoubleMillTakesOneOrTwo() throws {
        for takesTwo in [false, true] {
            // Uma peça em d7 fecha a7 d7 g7 e d7 d6 d5 ao mesmo tempo.
            let start = try state("a7 g7 d6 d5", "a1 b4 f2 e3", .white, hands: (3, 3), rules: .init(doubleTakesTwo: takesTwo))
            let closing = start.legalMoves.filter { $0.to.name == "d7" }
            #expect(closing.count == (takesTwo ? 6 : 4))
            #expect(closing.allSatisfy { $0.captures.count == (takesTwo ? 2 : 1) })
        }
    }

    @Test func threePiecesFlyOnlyWithTheRule() throws {
        for flies in [false, true] {
            let start = try state("a7 b4 e3", "a1 d1 f2 e4", .white, rules: .init(allowsFlying: flies))
            #expect(start.legalMoves.contains { $0.name == "a7-g1" } == flies)
            #expect(start.legalMoves.contains { $0.name == "a7-d7" })
        }
    }

    @Test func twoPiecesOrNoMovesLose() throws {
        let start = try state("a7 d7 g4", "a1 f2 e4", .white)
        let win = try #require(TrilhaRules.applying(start.legalMoves.first { $0.name.hasPrefix("g4-g7") }!, to: start))
        #expect(win.ending == .won(by: .white, .reduced))
        #expect(TrilhaRules.status(of: win) == .finished(.won(by: [Seat(0)])))
        // As brancas ficam sem saída: a7 e g7 estão cercados, d7 também.
        let stuck = try state("a7 d7 g7 a4", "a1 b4 d6 g1 f2", .black)
        let block = try #require(TrilhaRules.applying(stuck.legalMoves.first { $0.name == "g1-g4" }!, to: stuck))
        #expect(block.ending == .won(by: .black, .blocked))
        // Peças na mão contam: duas no tabuleiro não é derrota enquanto se põe.
        #expect(try state("a7 d7", "a1 f2", .white, hands: (7, 7)).ending == nil)
    }

    @Test func repetitionAndQuietMovesDraw() throws {
        var state = try state("a7 d6 g4 b2", "a1 c4 f2 e5", .white)
        let cycle = ["a7-d7", "a1-d1", "d7-a7", "d1-a1"]
        for name in cycle + cycle {
            #expect(state.ending == nil)
            state = try #require(TrilhaRules.applying(state.legalMoves.first { $0.name == name }!, to: state))
        }
        #expect(state.ending == .repetition)

        let quiet = TrilhaPosition(state.position.text, whiteHand: 0, blackHand: 0, colorToMove: .white, quietPlies: 99)
        let last = TrilhaState(position: try #require(quiet))
        #expect(last.ending == nil)
        #expect(TrilhaRules.applying(last.legalMoves.first { $0.name == "a7-d7" }!, to: last)?.ending == .quiet)
    }

    @Test func linesMatchTheDrawing() {
        for hasDiagonals in [false, true] {
            #expect(Set(TrilhaPosition.lines(hasDiagonals: hasDiagonals).map(Set.init))
                == Set(Naive.lines(.init(hasDiagonals: hasDiagonals)).map(Set.init)))
        }
    }

    @Test func rejectsIllegalMoves() throws {
        let start = try TrilhaRules.newGame(options: .init(opponent: .person), seed: 1)
        let d2 = Naive.point("d2"), a1 = Naive.point("a1")
        #expect(TrilhaRules.applying(TrilhaMove(from: a1, to: d2), to: start) == nil)
        let next = try #require(TrilhaRules.applying(TrilhaMove(from: nil, to: d2), to: start))
        #expect(TrilhaRules.applying(TrilhaMove(from: nil, to: d2), to: next) == nil)
        #expect(TrilhaRules.applying(TrilhaMove(from: nil, to: a1, taking: [d2]), to: next) == nil)
        #expect(TrilhaPosition(String(repeating: "W", count: 24), whiteHand: 0, blackHand: 0, colorToMove: .white) == nil)
    }
}

@Suite struct ComputerTests {
    /// Do Casual para cima, ninguém deixa de ganhar na hora.
    @Test(arguments: ComputerLevel.allCases.dropFirst())
    func winsAtOnce(_ level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 1)
        let start = try state("a7 d7 g4 b2", "a1 f2 e4", .white)
        let move = try TrilhaComputer(level: level, timeLimit: nil).chooseMove(
            from: TrilhaRules.observation(of: start, for: Seat(0)), seat: Seat(0), random: &random)
        #expect(TrilhaRules.applying(move, to: start)?.ending == .won(by: .white, .reduced))
    }

    /// Cada nível vence o anterior com folga, em aberturas sorteadas que os dois jogam dos dois lados.
    @Test(arguments: zip(ComputerLevel.allCases.dropFirst(), ComputerLevel.allCases))
    func eachLevelBeatsThePrevious(_ stronger: ComputerLevel, _ weaker: ComputerLevel) throws {
        let pairs = stronger == .mestre ? 6 : stronger == .forte ? 10 : 20
        func player(_ level: ComputerLevel) -> TrilhaComputer {
            var computer = TrilhaComputer(level: level, timeLimit: nil)
            // O Mestre joga com uma fração do esforço de verdade.
            if level == .mestre { computer.skill.nodes /= 10 }
            return computer
        }
        let players = [player(stronger), player(weaker)]
        var points = 0
        for pair in 0..<pairs {
            var random = SeededGenerator(seed: UInt64(pair) &* 7919 &+ 5)
            var start = TrilhaState(position: TrilhaPosition())
            for _ in 0..<4 { start = start.applying(random.element(of: start.legalMoves)!)! }
            for strongSeat in 0..<2 {
                var state = start
                while let seat = TrilhaRules.seatToMove(in: state) {
                    let move = try players[seat.index == strongSeat ? 0 : 1].chooseMove(
                        from: TrilhaRules.observation(of: state, for: seat), seat: seat, random: &random)
                    state = try #require(TrilhaRules.applying(move, to: state))
                }
                if case .won(let winner, _) = state.ending { points += winner.seat.index == strongSeat ? 2 : 0 } else { points += 1 }
            }
        }
        print("torneio: \(stronger.name) fez \(points) de \(pairs * 4) meios pontos contra \(weaker.name)")
        #expect(points * 100 >= pairs * 4 * 62)
    }
}
