import MahjongRules
import SuiteCore
import SuiteTestSupport
import Testing

private typealias State = MahjongRules.State
private typealias Move = MahjongRules.Move
private typealias Options = MahjongRules.Options

private func options(_ layout: MahjongLayout) -> Options { Options(layout: layout) }

/// Conferência independente de quem está livre, direto das posições.
private func isFree(_ index: Int, _ state: State) -> Bool {
    let spots = state.options.layout.spots
    let spot = spots[index]
    guard state.faces[index] != nil else { return false }
    let others = spots.indices.filter { $0 != index && state.faces[$0] != nil }.map { spots[$0] }
    let near = { (other: MahjongSpot) in abs(other.y - spot.y) < 2 }
    let isCovered = others.contains { $0.z == spot.z + 1 && abs($0.x - spot.x) < 2 && near($0) }
    let hasLeft = others.contains { $0.z == spot.z && $0.x == spot.x - 2 && near($0) }
    let hasRight = others.contains { $0.z == spot.z && $0.x == spot.x + 2 && near($0) }
    return !isCovered && !(hasLeft && hasRight)
}

/// Cada figura que sobra tem um número par de peças, e quem está livre confere.
private func check(_ state: State) {
    let groups = Dictionary(grouping: state.faces.compactMap { $0 }) { $0 }
    #expect(groups.values.allSatisfy { $0.count == 2 || $0.count == 4 })
    #expect(state.freeTiles == state.faces.indices.filter { isFree($0, state) })
}

/// Joga a solução guardada a partir de `state`.
private func finish(_ state: State, with order: [Int]) -> State? {
    var state = state
    for pair in stride(from: 0, to: order.count, by: 2) {
        guard let next = MahjongRules.applying(.remove(order[pair], order[pair + 1]), to: state) else { return nil }
        state = next
    }
    return state
}

@Test(arguments: MahjongLayout.allCases) func layoutsAreSound(layout: MahjongLayout) {
    let spots = layout.spots
    #expect(spots.count % 4 == 0 && spots.count <= 4 * MahjongRules.faceCount)
    // Nenhuma peça ocupa o lugar de outra.
    for (i, a) in spots.enumerated() {
        for b in spots[(i + 1)...] where a.z == b.z { #expect(!a.overlaps(b), "\(a) e \(b)") }
    }
    // Nada flutua: os quatro quartos de cada peça alta têm uma peça embaixo.
    for spot in spots where spot.z > 0 {
        for (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
            let isHeld = spots.contains {
                $0.z == spot.z - 1 && (0...1).contains(spot.x + dx - $0.x) && (0...1).contains(spot.y + dy - $0.y)
            }
            #expect(isHeld, "\(spot) no quarto \(dx), \(dy)")
        }
    }
    // Cabe na menor janela com peças legíveis: até doze peças de largura e oito de altura.
    #expect(spots.map(\.x).max()! - spots.map(\.x).min()! <= 22)
    #expect(spots.map(\.y).max()! - spots.map(\.y).min()! <= 14)
}

@Test(arguments: MahjongLayout.allCases) func everyDealCanBeCleared(layout: MahjongLayout) throws {
    for seed in 0..<60 as Range<UInt64> {
        let state = try MahjongRules.newGame(options: options(layout), seed: seed)
        check(state)
        #expect(state.remaining == layout.tileCount)
        #expect(Set(state.faces.compactMap { $0 }).count == layout.tileCount / 4)
        #expect(Set(state.solution) == Set(state.faces.indices))
        let end = try #require(finish(state, with: state.solution))
        #expect(MahjongRules.status(of: end) == .finished(.solved))
    }
}

@Test(arguments: MahjongLayout.allCases) func contract(layout: MahjongLayout) throws {
    for seed in 0..<3 as Range<UInt64> {
        try checkRules(
            MahjongRules.self, options: options(layout), seed: seed,
            choose: { state, random in random.element(of: MahjongRules.legalMoves(in: state)) },
            invariant: check)
    }
}

@Test func seedIsStableForever() throws {
    let state = try MahjongRules.newGame(options: options(.steps), seed: 7)
    #expect(state.faces.prefix(12).compactMap { $0 } == [23, 22, 14, 14, 16, 17, 29, 28, 28, 25, 17, 22])
    #expect(Array(state.solution.prefix(8)) == [54, 23, 60, 71, 70, 61, 7, 8])
}

@Test func onlyFreeAndEqualTilesLeave() throws {
    let state = try MahjongRules.newGame(options: options(.tortoise), seed: 1)
    let count = state.faces.count
    var legal: Set<[Int]> = []
    for a in -1...count {
        for b in -1...count {
            let after = MahjongRules.applying(.remove(a, b), to: state)
            let expected = (0..<count).contains(a) && (0..<count).contains(b) && a != b
                && isFree(a, state) && isFree(b, state) && state.faces[a] == state.faces[b]
            #expect((after != nil) == expected, "\(a), \(b)")
            if let after {
                #expect(after.remaining == count - 2 && after.faces[a] == nil && after.faces[b] == nil)
                legal.insert([min(a, b), max(a, b)])
            }
        }
    }
    let listed: [[Int]] = MahjongRules.legalMoves(in: state).map { move in
        switch move {
        case .remove(let a, let b): [min(a, b), max(a, b)]
        }
    }
    #expect(Set(listed) == legal && listed.count == legal.count)
}

@Test func impossiblePositionsAreRefused() {
    var faces = [Int?](repeating: nil, count: MahjongLayout.steps.tileCount)
    faces[0] = 1
    #expect(State(options: options(.steps), faces: faces) == nil)
    faces[1] = 2
    #expect(State(options: options(.steps), faces: faces) == nil)
    faces[1] = 1
    #expect(State(options: options(.steps), faces: faces) != nil)
    #expect(State(options: options(.steps), faces: [1, 1]) == nil)
}

/// Segue as dicas até a mesa ficar vazia.
private func follow(_ start: State, _ hints: MahjongRules.Hints) -> Bool {
    var state = start
    while state.remaining > 0 {
        guard let hint = hints.hint(for: state), let next = MahjongRules.applying(hint.move, to: state) else { return false }
        #expect(hint.tiles.count == 2)
        state = next
    }
    return MahjongRules.status(of: state) == .finished(.solved)
}

@Test(arguments: MahjongLayout.allCases) func followingHintsClearsTheTable(layout: MahjongLayout) throws {
    let state = try MahjongRules.newGame(options: options(layout), seed: 4)
    #expect(follow(state, MahjongRules.Hints()))
}

/// Depois de jogadas por conta própria, a dica ainda leva ao fim ou diz que não dá.
@Test func hintsAfterLeavingTheStoredSolution() throws {
    var solved = 0
    for seed in 0..<40 as Range<UInt64> {
        var state = try MahjongRules.newGame(options: options(.steps), seed: seed)
        var random = SeededGenerator(seed: seed)
        for _ in 0..<12 {
            guard let move = random.element(of: MahjongRules.legalMoves(in: state)) else { break }
            state = MahjongRules.applying(move, to: state)!
        }
        let hints = MahjongRules.Hints()
        guard let hint = hints.hint(for: state) else { continue }
        if hint.tiles.isEmpty {
            #expect(MahjongRules.applying(hint.move, to: state) == nil)
        } else {
            solved += 1
            #expect(follow(state, hints), "semente \(seed)")
        }
    }
    #expect(solved > 10)
}

/// Força bruta, sem os atalhos da busca.
private func canClear(_ state: State, _ memo: inout [[Int?]: Bool]) -> Bool {
    if state.remaining == 0 { return true }
    if let known = memo[state.faces] { return known }
    let result = MahjongRules.legalMoves(in: state).contains {
        canClear(MahjongRules.applying($0, to: state)!, &memo)
    }
    memo[state.faces] = result
    return result
}

/// Em finais pequenos, a dica acha saída exatamente quando a força bruta acha.
@Test func hintsAgreeWithBruteForce() throws {
    var (possible, impossible) = (0, 0)
    for seed in 0..<300 as Range<UInt64> {
        let full = try MahjongRules.newGame(options: options(.tortoise), seed: seed)
        var random = SeededGenerator(seed: seed)
        var state = full
        while state.remaining > 24 {
            guard let move = random.element(of: MahjongRules.legalMoves(in: state)) else { break }
            state = MahjongRules.applying(move, to: state)!
        }
        guard state.remaining > 0, state.remaining <= 24 else { continue }
        // Sem a solução guardada, a dica depende só da busca.
        let bare = State(options: state.options, faces: state.faces)!
        var memo: [[Int?]: Bool] = [:]
        let expected = canClear(bare, &memo)
        let hint = try #require(MahjongRules.Hints().hint(for: bare))
        #expect(!hint.tiles.isEmpty == expected, "semente \(seed)")
        if !expected { #expect(hint.explanation.contains("não dá mais")) }
        if expected { possible += 1 } else { impossible += 1 }
    }
    #expect(possible > 10 && impossible > 10, "\(possible) com saída, \(impossible) sem")
}

@Test func keyboardReachesEveryFreeTile() throws {
    for layout in MahjongLayout.allCases {
        let state = try MahjongRules.newGame(options: options(layout), seed: 2)
        for direction in [GridDirection.left, .right] {
            var seen: Set<Int> = []
            var cursor = state.freeTiles[0]
            for _ in state.freeTiles {
                cursor = MahjongRules.freeTile(from: cursor, toward: direction, in: state)
                seen.insert(cursor)
            }
            #expect(seen == Set(state.freeTiles))
        }
        for index in state.freeTiles {
            for direction in [GridDirection.up, .down] {
                #expect(state.isFree(MahjongRules.freeTile(from: index, toward: direction, in: state)))
            }
        }
    }
}
