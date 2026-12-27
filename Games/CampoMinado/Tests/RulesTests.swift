import CampoMinadoRules
import Foundation
import SuiteCore
import SuiteTestSupport
import Testing

/// 4 × 4 com duas minas, nos cantos da direita.
private func field(opened: [Int] = [], flags: [Int] = []) -> MineState {
    MineState(field: MineField(rows: 4, columns: 4), mines: [3, 15], opened: opened, flags: flags)!
}

@Suite struct MineRulesTests {
    @Test func followsTheContract() throws {
        for seed in UInt64(0)..<12 {
            let options = MineOptions(size: seed % 3 == 0 ? .medium : .small)
            try checkRules(CampoMinadoRules.self, options: options, seed: seed, choose: { state, random in
                while true {
                    let i = random.int(below: state.field.count)
                    let move: MineMove = switch random.int(below: 4) {
                    case 0: .flag(i)
                    case 1: .chord(i)
                    // Quase sempre abre casas seguras, para a partida durar.
                    default: state.mines[i] && random.chance(9, in: 10) ? .flag(i) : .open(i)
                    }
                    if CampoMinadoRules.applying(move, to: state) != nil { return move }
                }
            }, invariant: { state in
                #expect(state.mineCount == options.mineCount)
                #expect(state.opened.indices.allSatisfy { !(state.opened[$0] && state.flags[$0]) })
            })
        }
    }

    @Test func openingAnEmptyCellOpensTheRegion() throws {
        let state = try #require(CampoMinadoRules.applying(.open(0), to: field()))
        #expect(state.opened.indices.filter { state.opened[$0] } == [0, 1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14])
        #expect(CampoMinadoRules.status(of: state) == .playing)
    }

    @Test func openingAMineLosesAndEndsTheGame() throws {
        let lost = try #require(CampoMinadoRules.applying(.open(3), to: field()))
        #expect(CampoMinadoRules.status(of: lost) == .finished(.lost))
        #expect(CampoMinadoRules.applying(.open(0), to: lost) == nil)
        #expect(CampoMinadoRules.applying(.flag(0), to: lost) == nil)
    }

    @Test func openingEveryOtherCellWins() throws {
        var state = field()
        for i in [0, 7, 11] where !state.opened[i] { state = try #require(CampoMinadoRules.applying(.open(i), to: state)) }
        #expect(CampoMinadoRules.status(of: state) == .finished(.solved))
    }

    @Test func flaggedCellsDoNotOpen() throws {
        let flagged = try #require(CampoMinadoRules.applying(.flag(0), to: field()))
        #expect(CampoMinadoRules.applying(.open(0), to: flagged) == nil)
        #expect(CampoMinadoRules.applying(.flag(0), to: flagged) == field())
        let opened = field(opened: [1])
        #expect(CampoMinadoRules.applying(.flag(1), to: opened) == nil)
        #expect(CampoMinadoRules.applying(.open(1), to: opened) == nil)
        #expect(CampoMinadoRules.applying(.open(-1), to: opened) == nil)
        #expect(CampoMinadoRules.applying(.open(16), to: opened) == nil)
    }

    @Test func chordNeedsTheRightNumberOfFlags() throws {
        // A casa 6 vê só a mina 3.
        let start = field(opened: [6])
        #expect(CampoMinadoRules.applying(.chord(6), to: start) == nil, "sem bandeira")
        let right = field(opened: [6], flags: [3])
        let done = try #require(CampoMinadoRules.applying(.chord(6), to: right))
        #expect(CampoMinadoRules.status(of: done) != .finished(.lost))
        #expect(done.opened[2] && done.opened[7])
        // Bandeira no lugar errado: o acorde abre a mina.
        let wrong = field(opened: [6], flags: [2])
        let lost = try #require(CampoMinadoRules.applying(.chord(6), to: wrong))
        #expect(CampoMinadoRules.status(of: lost) == .finished(.lost))
    }

    @Test func onlyOpeningRevealsSomething() {
        let state = field()
        #expect(CampoMinadoRules.reveals(.open(0), from: state, to: state))
        #expect(CampoMinadoRules.reveals(.chord(0), from: state, to: state))
        #expect(!CampoMinadoRules.reveals(.flag(0), from: state, to: state))
    }

    /// A vista e a dica saem só do que está à mostra: mudar as minas escondidas sem mudar os números
    /// visíveis não muda nada.
    @Test func hintsDoNotPeek() {
        let size = MineField(rows: 3, columns: 6)
        let a = MineState(field: size, mines: [5, 16], opened: [0, 1, 2, 6, 7, 8, 12, 13, 14])!
        let b = MineState(field: size, mines: [11, 16], opened: [0, 1, 2, 6, 7, 8, 12, 13, 14])!
        #expect(a.view == b.view)
        #expect(CampoMinadoRules.hint(for: a) == CampoMinadoRules.hint(for: b))
    }

    @Test func hintRemovesAWrongFlag() throws {
        // O 0 da casa 0 prova que a 1 é segura.
        let state = field(opened: [0], flags: [1])
        let hint = try #require(CampoMinadoRules.hint(for: state))
        #expect(hint.reason == .wrongFlag)
        #expect(hint.move == .flag(1))
    }

    @Test func refusesCorruptedSaves() throws {
        let state = field(opened: [6], flags: [3])
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(MineState.self, from: data) == state)
        let json = String(decoding: data, as: UTF8.self)
        let broken = json.replacingOccurrences(of: "\"mines\":[3,15]", with: "\"mines\":[3,99]")
        #expect(broken != json)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(MineState.self, from: Data(broken.utf8)) }
    }
}
