import StainedGlassRules
import SuiteCore
import SuiteTestSupport
import Testing

private typealias Rules = StainedGlassRules

private let size = StainedGlassState.size

/// Um campo sem nenhum trio, com cinco cores em diagonal; o teste muda as casas que quiser.
private func quiet(_ changes: [Int: Int] = [:], specials: [Int: Pane.Special] = [:], movesLeft: Int? = 30)
    -> StainedGlassState
{
    var colors = (0..<size.count).map { (size.point($0).column + 2 * size.point($0).row) % 5 }
    for (index, color) in changes { colors[index] = color }
    return StainedGlassState(colors: colors, specials: specials, movesLeft: movesLeft)!
}

private func at(_ row: Int, _ column: Int) -> Int { row * size.columns + column }

private func hasRun(_ panes: [Pane]) -> Bool {
    (0..<size.count).contains { index in
        let point = size.point(index)
        let color = panes[index].color
        guard color >= 0 else { return false }
        if point.column + 2 < size.columns, panes[index + 1].color == color, panes[index + 2].color == color {
            return true
        }
        return point.row + 2 < size.rows && panes[index + size.columns].color == color
            && panes[index + 2 * size.columns].color == color
    }
}

/// Em repouso: campo cheio, sem trios, com troca possível e sem cacos repetidos.
private func check(_ state: StainedGlassState) {
    #expect(state.panes.count == size.count)
    #expect(!hasRun(state.panes))
    #expect(Rules.anyMove(in: state) != nil || state.movesLeft == 0)
    #expect(Set(state.panes.map(\.id)).count == size.count)
    #expect(state.panes.allSatisfy { $0.special == .rose ? $0.color == -1 : (0..<state.colors).contains($0.color) })
}

@Suite struct StainedGlassTests {
    @Test func seedIsStableForever() throws {
        let state = try Rules.newGame(options: StainedGlassOptions(), seed: 7)
        #expect(state.panes.prefix(9).map(\.color) == [4, 1, 5, 5, 0, 0, 2, 0, 3])
    }

    @Test func followsTheContract() throws {
        for seed in 0..<12 as Range<UInt64> {
            for options in [StainedGlassOptions(), StainedGlassOptions(mode: .calm, colors: 5),
                            StainedGlassOptions(colors: 7)] {
                try checkRules(Rules.self, options: options, seed: seed, maxMoves: 40,
                               choose: { state, random in random.element(of: Rules.legalMoves(in: state)) },
                               invariant: check)
            }
        }
    }

    @Test func aSwapMustLineUpThree() {
        let state = quiet([at(0, 0): 4, at(0, 1): 4, at(1, 2): 4])
        #expect(Rules.applying(PaneSwap(at(3, 0), at(3, 1)), to: state) == nil)
        #expect(Rules.applying(PaneSwap(at(0, 0), at(1, 1)), to: state) == nil)
        let next = Rules.applying(PaneSwap(at(0, 2), at(1, 2)), to: state)
        #expect(next != nil && next!.score >= 30 && next!.movesLeft == 29 && next!.lastSwap != nil)
    }

    @Test func framesGoFromTheSwapToTheFinalField() {
        let state = quiet([at(6, 0): 4, at(6, 1): 4, at(5, 2): 4])
        let result = Rules.resolve(PaneSwap(at(5, 2), at(6, 2)), in: state)!
        #expect(result.frames.count >= 3)
        #expect(result.frames[1].filter { $0 == nil }.count == 3)
        #expect(result.frames.last! == result.state.panes.map(Optional.some))
    }

    @Test func fourInARowLeavesABeamThatClearsTheRow() {
        let state = quiet([at(6, 0): 4, at(6, 1): 4, at(6, 3): 4, at(5, 2): 4])
        let result = Rules.resolve(PaneSwap(at(5, 2), at(6, 2)), in: state)!
        #expect(result.frames[1].compactMap { $0 }.contains { $0.special == .row })
        #expect(result.frames[1].filter { $0 == nil }.count == 3)
        // Uma faixa apanhada numa fileira leva a fileira toda.
        let beam = quiet([at(6, 0): 4, at(6, 1): 4, at(5, 2): 4], specials: [at(6, 0): .row])
        let cleared = Rules.resolve(PaneSwap(at(5, 2), at(6, 2)), in: beam)!
        #expect(cleared.frames[1][at(6, 0)..<at(6, 0) + size.columns].allSatisfy { $0 == nil })
    }

    @Test func fiveInARowLeavesARoseThatTakesAColor() {
        let state = quiet([at(6, 0): 4, at(6, 1): 4, at(6, 3): 4, at(6, 4): 4, at(5, 2): 4])
        let result = Rules.resolve(PaneSwap(at(5, 2), at(6, 2)), in: state)!
        #expect(result.frames[1].compactMap { $0 }.contains { $0.special == .rose })
        let rose = quiet(specials: [at(3, 3): .rose])
        let neighbor = rose.panes[at(3, 4)].color
        let before = rose.panes.count { $0.color == neighbor }
        let taken = Rules.resolve(PaneSwap(at(3, 3), at(3, 4)), in: rose)!
        #expect(taken.frames[1].filter { $0 == nil }.count == before + 1)
    }

    @Test func crossingRunsLeaveABurst() {
        let crossed = quiet([at(6, 0): 4, at(6, 1): 4, at(5, 2): 4, at(4, 2): 4, at(6, 3): 4, at(6, 2): 3])
        let result = Rules.resolve(PaneSwap(at(6, 2), at(6, 3)), in: crossed)!
        #expect(result.frames[1].compactMap { $0 }.contains { $0.special == .burst })
    }

    @Test func thirtyMovesEndTheGame() {
        var state = quiet([at(0, 0): 4, at(0, 1): 4, at(1, 2): 4], movesLeft: 1)
        state = Rules.applying(PaneSwap(at(0, 2), at(1, 2)), to: state)!
        #expect(state.movesLeft == 0 && Rules.status(of: state) == .finished(.lost))
        #expect(Rules.legalMoves(in: state).isEmpty)
    }

    @Test func theCalmModeNeverEnds() throws {
        var state = try Rules.newGame(options: StainedGlassOptions(mode: .calm, colors: 7), seed: 5)
        for _ in 0..<150 { state = try #require(Rules.applying(Rules.anyMove(in: state)!, to: state)) }
        #expect(state.movesLeft == nil && Rules.status(of: state) == .playing && state.score > 4_000)
        check(state)
    }
}
