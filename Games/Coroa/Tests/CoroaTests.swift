import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import CoroaRules

@Suite struct ReportTests {
    /// `RELATORIO=1 scripts/jogos rules Coroa Report`; as linhas vão para o arquivo em `SAIDA`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RELATORIO"] == "1"))
    func table() async {
        let file = ProcessInfo.processInfo.environment["SAIDA"] ?? "/dev/stdout"
        var jobs: [(CoroaOptions.Difficulty, Bot.Style, UInt64)] = []
        for difficulty in CoroaOptions.Difficulty.allCases {
            for style in [Bot.Style.novice, .careful] { for seed in 1...3 as ClosedRange<UInt64> { jobs.append((difficulty, style, seed)) } }
        }
        await withTaskGroup(of: String.self) { group in
            var next = 0
            func add() {
                guard next < jobs.count else { return }
                let (difficulty, style, seed) = jobs[next]
                next += 1
                group.addTask {
                    do {
                        let report = try Bot.adventure(CoroaOptions(difficulty: difficulty), style, seed: seed, withDragon: seed == 3)
                        return "# \(difficulty.name) \(style) \(seed) fim \(report.isDone) lutas \(report.fights) ordens \(report.commands) passos \(report.state.steps) ouro \(report.state.gold)\n    chefes: \(report.bosses.joined(separator: ", "))\n    quedas: \(report.falls.joined(separator: " "))"
                    } catch { return "# \(difficulty.name) \(style) \(seed) ERRO \(error)" }
                }
            }
            for _ in 0..<3 { add() }
            for await line in group {
                if let output = FileHandle(forWritingAtPath: file) {
                    output.seekToEndOfFile()
                    output.write(Data((line + "\n").utf8))
                }
                add()
            }
        }
    }

    /// `CENAS=pasta scripts/jogos rules Coroa Report`: grava uma posição de cada tipo, para conferir as telas.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CENAS"] != nil))
    func scenes() throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["CENAS"]!, directoryHint: .isDirectory)
        var found: [String: CoroaState] = [:]
        _ = try Bot.adventure(CoroaOptions(), .careful, seed: 3, withDragon: true) { state in
            let name: String
            switch state.scene {
            case .field: name = "mapa-\(state.spot.place)"
            case .message(let message): name = message.pages.count > 1 ? "conversa" : "aviso"
            case .shop: name = "loja-\(state.spot.place)"
            case .inn: name = "pousada"
            case .ended: name = "fim"
            case .battle(let battle):
                name = battle.outcome != nil ? (battle.outcome == .lost ? "derrota" : "vitoria-\(state.party.count)")
                    : battle.isBoss ? "chefe-\(battle.foes[0].kind)" : "luta-\(state.spot.place)-\(battle.foes.count)"
            }
            if found[name] == nil { found[name] = state }
        }
        for (name, state) in found { try JSONEncoder().encode(state).write(to: folder.appending(path: "\(name).json")) }
    }
}
