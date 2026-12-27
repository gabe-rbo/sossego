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
            case .message(let message): name = message.next == .ending ? "ultima-conversa" : message.pages.count > 1 ? "conversa" : "aviso"
            case .shop: name = "loja-\(state.spot.place)"
            case .inn: name = "pousada"
            case .ended: name = "fim"
            case .battle(let battle):
                name = battle.outcome != nil ? (battle.outcome == .lost ? "derrota" : "vitoria-\(state.party.count)")
                    : battle.isBoss ? "chefe-\(battle.foes[0].kind)" : "luta-\(state.spot.place)-\(battle.foes.count)"
            }
            if found[name] == nil { found[name] = state }
        }
        // As telas mais cheias que podem aparecer.
        var full = try #require(found["mapa-castle3"])
        full.scene = .field
        for index in full.party.indices { full.party[index].restore() }
        for item in Item.allCases { full.add(item, 3) }
        found["cheia-mapa"] = full
        for index in full.party.indices {
            full.party[index].level = [14, 13, 14, 13][index]
            full.party[index].experience = Hero.needed(at: full.party[index].level) - 1
            full.party[index].restore()
        }
        var won = Arena.begin([.imp, .imp, .wraith, .blackKnight], bossAt: nil, in: full)
        while won.battle?.outcome == nil {
            let target = try #require(won.battle?.foes.firstIndex { $0.life > 0 })
            for index in won.party.indices { won.party[index].restore() }
            won = try #require(CoroaRules.applying(.fight(.attack(target)), to: won))
        }
        found["cheia-vitoria"] = won
        for index in full.party.indices {
            full.party[index].level = 30
            full.party[index].restore()
        }
        var turn = Arena.begin([.dragon], bossAt: GridPoint(1, 1), in: full)
        while turn.battle?.turn != 1 { turn = try #require(CoroaRules.applying(.fight(.defend), to: turn)) }
        found["cheia-luta"] = turn
        for (name, state) in found { try JSONEncoder().encode(state).write(to: folder.appending(path: "\(name).json")) }
    }
}
