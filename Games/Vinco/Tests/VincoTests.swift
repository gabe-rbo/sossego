import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import VincoRules

/// Todas as combinações de opções, sem repetir as que só mudam o limite.
private let boards = VincoGoal.allCases.flatMap { goal in
    VincoLevel.allCases.flatMap { level in VincoOptions.foldCounts.map { VincoOptions(goal: goal, folds: $0, level: level, spare: .none) } }
}

// MARK: Juiz independente: triângulos como pontos, sem bits nem atalhos

/// O centro de um triângulo, em sextos de casa: sempre inteiro.
private struct Spot: Hashable { let x, y: Int }

private func spots(_ paper: Silhouette) -> Set<Spot> {
    Set(paper.triangles.map { part, row, column in
        let corners = Silhouette.corners(part, row: row, column: column)
        return Spot(x: corners.reduce(0) { $0 + $1.x }, y: corners.reduce(0) { $0 + $1.y })
    })
}

private func measure(_ spot: Spot, _ axis: Crease.Axis) -> Int {
    switch axis {
    case .vertical: spot.x
    case .horizontal: spot.y
    case .rising: spot.x + spot.y
    case .falling: spot.x - spot.y
    }
}

/// A dobra feita ponto a ponto. `nil` se a reta não corta o papel ou se ele sai da mesa.
private func slowFold(_ paper: Set<Spot>, _ fold: Fold, table: Set<Spot>) -> Set<Spot>? {
    let line = fold.crease.offset * 6, axis = fold.crease.axis
    let moving = paper.filter { fold.movesLow ? measure($0, axis) < line : measure($0, axis) > line }
    guard !moving.isEmpty, moving.count < paper.count else { return nil }
    let landed = Set(moving.map { spot -> Spot in
        // Anda na perpendicular o dobro da distância até a reta.
        let gap = measure(spot, axis) - line
        switch axis {
        case .vertical: return Spot(x: spot.x - 2 * gap, y: spot.y)
        case .horizontal: return Spot(x: spot.x, y: spot.y - 2 * gap)
        case .rising: return Spot(x: spot.x - gap, y: spot.y - gap)
        case .falling: return Spot(x: spot.x - gap, y: spot.y + gap)
        }
    })
    return landed.isSubset(of: table) ? paper.subtracting(moving).union(landed) : nil
}

private func allFolds() -> [Fold] { Crease.all.flatMap { [Fold($0, movesLow: true), Fold($0, movesLow: false)] } }

private func isInside(_ x: Double, _ y: Double, _ corners: [HalfPoint]) -> Bool {
    var signs: Set<Bool> = []
    for (index, a) in corners.enumerated() {
        let b = corners[(index + 1) % corners.count]
        signs.insert(Double(b.x - a.x) * (y - Double(a.y)) - Double(b.y - a.y) * (x - Double(a.x)) > 0)
    }
    return signs.count == 1
}

@Suite struct VincoGeometryTests {
    /// Partidas ao acaso: os bits, os pontos e os polígonos desenhados contam a mesma história.
    @Test(arguments: [4, 6]) func bitsPointsAndPolygonsAgree(side: Int) {
        var random = SeededGenerator(seed: 11)
        let table = VincoState.table(side), tableSpots = spots(table), folds = allFolds()
        for _ in 0..<150 {
            var paper = VincoState.sheet(side), slow = spots(paper), stack = PaperStack(square: side, at: VincoState.origin(side))
            for _ in 0..<6 {
                for _ in 0..<12 {
                    let fold = random.element(of: folds)!
                    let next = fold.ready!(paper, table: table)
                    #expect(next.map(spots) == slowFold(slow, fold, table: tableSpots))
                    guard let next else { continue }
                    (paper, slow, stack) = (next, spots(next), stack.folded(by: fold))
                    break
                }
                let drawn = tableSpots.filter { spot in stack.layers.contains { isInside(Double(spot.x) / 3, Double(spot.y) / 3, $0.corners) } }
                #expect(drawn == slow)
            }
            // Nenhum papel some: as camadas somam sempre a área da folha (aqui, em dobro e em quartos de casa).
            let area = stack.layers.reduce(0) { sum, layer in
                sum + abs(layer.corners.indices.reduce(0) { $0 + layer.corners[$1].cross(layer.corners[($1 + 1) % layer.corners.count]) })
            }
            #expect(area == side * side * 8)
        }
    }

    @Test func foldingTurnsThePaperOver() {
        let stack = PaperStack(square: 4, at: 2).folded(by: Fold(Crease(.vertical, 3), movesLow: true))
        #expect(stack.layers.map(\.showsFront) == [true, false])
        let twice = stack.folded(by: Fold(Crease(.vertical, 5), movesLow: true))
        // As duas camadas que viraram trocaram de ordem: a que estava em cima ficou por baixo.
        #expect(twice.layers.map(\.showsFront) == [true, true, false])
    }

    @Test func outlinesFollowTheEdge() {
        #expect(Silhouette(square: 4, at: 2).outline == [[HalfPoint(4, 4), HalfPoint(12, 4), HalfPoint(12, 12), HalfPoint(4, 12)]])
        #expect(Silhouette(square: 4, at: 2).visibleCreases == [
            Crease(.vertical, 2), Crease(.vertical, 6), Crease(.horizontal, 2), Crease(.horizontal, 6)])
        var random = SeededGenerator(seed: 5)
        for _ in 0..<200 {
            var paper = VincoState.sheet(6)
            for _ in 0..<5 { if let next = random.element(of: Fold.ready)!(paper, table: VincoState.table(6)) { paper = next } }
            let area = paper.outline.reduce(0) { sum, loop in
                sum + loop.indices.reduce(0) { $0 + loop[$1].cross(loop[($1 + 1) % loop.count]) }
            }
            // Em meias casas, o dobro da área de um triângulo é 2.
            #expect(area == paper.area * 2)
        }
    }

    @Test func aDragFindsTheNearestCrease() {
        // O canto de cima à esquerda vai até o centro da folha.
        #expect(Fold.carrying(fromX: 2, fromY: 2, toX: 4, toY: 4) == Fold(Crease(.rising, 6), movesLow: true))
        #expect(Fold.carrying(fromX: 6, fromY: 4, toX: 2.2, toY: 4.3) == Fold(Crease(.vertical, 4), movesLow: false))
        #expect(Fold.carrying(fromX: 4, fromY: 6, toX: 4.1, toY: 4) == Fold(Crease(.horizontal, 5), movesLow: false))
        #expect(Fold.carrying(fromX: 6, fromY: 2, toX: 4, toY: 4) == Fold(Crease(.falling, 2), movesLow: false))
        #expect(Fold.carrying(fromX: 3, fromY: 3, toX: 3.2, toY: 3.1) == nil)
    }
}

@Suite struct VincoSolverTests {
    /// Tudo o que se alcança com poucas dobras, sem podas, contra a resposta do solucionador.
    @Test(arguments: VincoGoal.allCases) func agreesWithBruteForce(goal: VincoGoal) {
        let table = VincoState.table(4), tableSpots = spots(table), folds = allFolds()
        var depth: [Set<Spot>: Int] = [spots(VincoState.sheet(4)): 0], front = Array(depth.keys)
        for step in 1...2 {
            var next: [Set<Spot>] = []
            for paper in front { for fold in folds { if let new = slowFold(paper, fold, table: tableSpots), depth[new] == nil { depth[new] = step; next.append(new) } } }
            front = next
        }
        var random = SeededGenerator(seed: 3), counts = [0, 0, 0, 0]
        for _ in 0..<400 {
            var target = VincoState.sheet(4)
            for _ in 0..<random.int(below: 16) + 1 { if let next = random.element(of: Fold.ready)!(target, table: table) { target = next } }
            let goalSpots = spots(target)
            let expected = depth.filter { goal == .shape ? $0.key == goalSpots : $0.key.isSubset(of: goalSpots) }.map(\.value).min()
            switch VincoSolver(target: target, table: table, goal: goal).solve(from: VincoState.sheet(4), within: 2) {
            case .found(let path):
                #expect(path.count == expected)
                var paper = spots(VincoState.sheet(4))
                for fold in path { paper = slowFold(paper, fold, table: tableSpots)! }
                #expect(goal == .shape ? paper == goalSpots : paper.isSubset(of: goalSpots))
                counts[path.count] += 1
            case .none:
                #expect(expected == nil)
                counts[3] += 1
            case .cancelled: Issue.record("cancelado")
            }
        }
        #expect(counts[1] > 10 && counts[2] > 10 && counts[3] > 10)
    }

    /// A mesma conferência com três dobras, sobre uma amostra de tracejados e uma busca crua, sem podas nem repetidos.
    @Test func agreesWithBruteForceOnThreeFolds() {
        let table = VincoState.table(4), sheet = VincoState.sheet(4)
        var reached: [Silhouette: Int] = [sheet: 0], front = [sheet]
        for step in 1...3 {
            var next: [Silhouette] = []
            for paper in front { for fold in Fold.ready { if let new = fold(paper, table: table), reached[new] == nil { reached[new] = step; next.append(new) } } }
            front = next
        }
        var random = SeededGenerator(seed: 8), found = 0
        for _ in 0..<150 {
            var target = sheet
            for _ in 0..<4 { if let next = random.element(of: Fold.ready)!(target, table: table) { target = next } }
            for goal in VincoGoal.allCases {
                let expected = goal == .shape ? reached[target] : reached.filter { $0.key.isSubset(of: target) }.map(\.value).min()
                let answer = VincoSolver(target: target, table: table, goal: goal).solve(from: sheet, within: 3)
                if case .found(let path) = answer { #expect(path.count == expected); found += 1 } else { #expect(expected == nil) }
            }
        }
        #expect(found > 50)
    }
}

@Suite struct VincoRulesTests {
    /// Todo desenho tem solução dentro do limite, não sai com menos dobras, e o nível cumpre o que promete.
    @Test(arguments: boards) func everyBoardKeepsItsPromise(options: VincoOptions) throws {
        for seed in 0..<(options.folds == 5 ? 3 : 12) as Range<UInt64> {
            let state = try VincoRules.newGame(options: options, seed: seed)
            #expect(state.minimum == options.folds && state.limit == options.folds && state.goal == options.goal && state.trail.isEmpty)
            #expect(!state.isDone)
            let solver = VincoSolver(target: state.target, table: state.table, goal: state.goal)
            #expect(solver.solve(from: state.paper, within: options.folds - 1) == .none)
            guard case .found(let path) = solver.solve(from: state.paper, within: options.folds) else { Issue.record("sem solução"); continue }
            let end = try path.reduce(state) { try #require(VincoRules.applying(.fold($1), to: $0)) }
            #expect(VincoRules.status(of: end) == .finished(.solved) && end.trail.count == options.folds)
            #expect(options.goal == .shape ? end.paper == state.target : end.paper.isSubset(of: state.target))
            let creases = state.target.visibleCreases
            let plain = VincoSolver(target: state.target, table: state.table, goal: state.goal, folds: Fold.ready.filter { creases.contains($0.fold.crease) })
            #expect((plain.solve(from: state.paper, within: options.folds) == .none) == (options.level == .hard))
        }
    }

    @Test func followsTheContract() throws {
        for (index, board) in boards.filter({ $0.folds < 5 }).enumerated() {
            for spare in VincoSpare.allCases {
                var options = board
                options.spare = spare
                try checkRules(VincoRules.self, options: options, seed: UInt64(index), maxMoves: 14, choose: { state, random in
                    if !state.trail.isEmpty, random.chance(1, in: 5) { return .back(1 + random.int(below: state.trail.count)) }
                    return random.element(of: allFolds().filter { state.refusal(of: $0) == nil }).map(VincoMove.fold)
                }, invariant: { state in
                    #expect(state.paper.isSubset(of: state.table) && !state.paper.isEmpty)
                    #expect(state.limit.map { state.trail.count <= $0 } ?? true)
                })
            }
        }
    }

    /// Quem segue as dicas termina, do começo ou depois de dobras ruins.
    @Test(arguments: VincoGoal.allCases, VincoSpare.allCases) func hintsAlwaysLeadOut(goal: VincoGoal, spare: VincoSpare) throws {
        for level in VincoLevel.allCases {
            for seed in 0..<3 as Range<UInt64> {
                var state = try VincoRules.newGame(options: .init(goal: goal, folds: 3, level: level, spare: spare), seed: seed)
                var random = SeededGenerator(seed: seed)
                for _ in 0..<(seed == 0 ? 0 : 2) {
                    guard let fold = random.element(of: allFolds().filter { state.refusal(of: $0) == nil }) else { break }
                    let next = try #require(VincoRules.applying(.fold(fold), to: state))
                    if !VincoRules.status(of: next).isFinished { state = next }
                }
                var steps = 0
                while !VincoRules.status(of: state).isFinished {
                    let hint = try #require(VincoRules.hint(for: state))
                    if case .back = hint.move { #expect(steps == 0) }
                    if spare != .unlimited, case .back = hint.move { #expect(hint.reason == .tooLate) }
                    state = try #require(VincoRules.applying(hint.move, to: state))
                    steps += 1
                    try #require(steps < 9)
                }
                #expect(state.isDone)
            }
        }
    }

    /// Uma posição de folha dobrada a mais, com a busca mais funda que a dica faz.
    @Test func hintsAnswerSoonOnTheBiggestSearch() throws {
        var state = try VincoRules.newGame(options: .init(goal: .shape, folds: 5, level: .hard, spare: .unlimited), seed: 1)
        for fold in [Fold(Crease(.rising, 3), movesLow: true), Fold(Crease(.falling, 5), movesLow: false)] {
            state = try #require(VincoRules.applying(.fold(fold), to: state))
        }
        let clock = ContinuousClock(), start = clock.now
        #expect(VincoRules.hint(for: state) != nil)
        #expect(clock.now - start < .seconds(20))
    }

    @Test func runningOutOfFoldsLoses() throws {
        var state = try VincoRules.newGame(options: .init(folds: 2, spare: .none), seed: 4)
        for _ in 0..<2 {
            let fold = try #require(allFolds().first { fold in
                state.refusal(of: fold) == nil && !(VincoRules.applying(.fold(fold), to: state)!.isDone)
            })
            state = VincoRules.applying(.fold(fold), to: state)!
        }
        #expect(VincoRules.status(of: state) == .finished(.lost))
        #expect(VincoRules.applying(.back(1), to: state) == nil)
    }

    @Test func refusesWhatCannotBeFolded() throws {
        let state = try VincoRules.newGame(options: .init(), seed: 1)
        // A folha vai da casa 2 à 6, e a mesa da 1 à 7.
        #expect(state.refusal(of: Fold(Crease(.vertical, 2), movesLow: true)) == .missesPaper)
        #expect(state.refusal(of: Fold(Crease(.vertical, 3), movesLow: false)) == .leavesTable)
        #expect(state.refusal(of: Fold(Crease(.vertical, 3), movesLow: true)) == nil)
        #expect(state.refusal(of: Fold(Crease(.vertical, 90), movesLow: true)) == .missesPaper)
        #expect(VincoRules.applying(.fold(Fold(Crease(.vertical, 3), movesLow: false)), to: state) == nil)
        #expect(VincoRules.applying(.back(1), to: state) == nil)
    }

    @Test func savedFilesWithImpossibleFoldsAreRefused() throws {
        let state = try VincoRules.newGame(options: .init(), seed: 1)
        let text = String(decoding: try JSONEncoder().encode(state), as: UTF8.self)
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(VincoState.self, from: Data(text.replacing(#""side":4"#, with: #""side":5"#).utf8))
        }
        let bad = text.replacing(#""trail":[]"#, with: #""trail":[{"crease":{"axis":0,"offset":2},"movesLow":true}]"#)
        #expect(bad != text)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(VincoState.self, from: Data(bad.utf8)) }
    }

    @Test func seedIsStableForever() throws {
        let state = try VincoRules.newGame(options: .init(), seed: 2027)
        #expect(state.drawing.map { "\($0.crease.axis) \($0.crease.offset) \($0.movesLow)" } == [
            "horizontal 4 false", "rising 7 true", "rising 9 true",
        ])
    }
}
