import SuiteCore
import SuiteTestSupport
import Testing
import __NAME__Rules

@Suite struct __NAME__Tests {
    /// Determinismo, desfazer, refazer e salvar em partidas legais ao acaso.
    @Test func followsTheContract() throws {
        for seed in 0..<20 as Range<UInt64> {
            try checkRules(__NAME__Rules.self, seed: seed, maxMoves: 60, choose: { state, random in
                state.size.point(random.int(below: state.size.count))
            })
        }
    }

    @Test func pressingTwiceChangesNothing() throws {
        let state = try __NAME__Rules.newGame(options: .init(), seed: 1)
        let once = try #require(__NAME__Rules.applying(GridPoint(2, 2), to: state))
        #expect(once != state)
        #expect(__NAME__Rules.applying(GridPoint(2, 2), to: once) == state)
    }

    @Test func rejectsPointsOutsideTheBoard() throws {
        let state = try __NAME__Rules.newGame(options: .init(), seed: 1)
        #expect(__NAME__Rules.applying(GridPoint(-1, 0), to: state) == nil)
    }
}
