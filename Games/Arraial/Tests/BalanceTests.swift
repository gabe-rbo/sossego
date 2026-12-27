import Foundation
import SuiteCore
import Testing
@testable import ArraialRules

/// Talentos de quem chegou à fase com cerca de duas estrelas e meia em cada anterior.
func typicalTalents(stage: Int) -> Talents {
    var talents = Talents()
    var stars = stage * 5 / 2
    let order: [Talents.Track] = [.watch, .healer, .mortar, .storm, .barracks, .militia]
    for grade in 1...3 {
        for track in order where talents[track] == grade - 1 && stars >= grade {
            talents[track] = grade
            stars -= grade
        }
    }
    return talents
}

@Suite struct BalanceReport {
    /// Só para ajustar: `RELATORIO=1 scripts/jogos rules Arraial BalanceReport`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RELATORIO"] == "1"))
    func report() async {
        let styles: [(String, Bot.Style)] = [
            ("ingênuo", .naive), ("sensato", .sensible), ("forte", .strong), ("só atalaia", .only(.watch)),
            ("só quartel", .only(.barracks)), ("só benzedeira", .only(.healer)), ("só bombarda", .only(.mortar)),
        ]
        let seeds: [UInt64] = [1, 2, 3, 4]
        let began = Date()
        var lines: [String: String] = [:]
        await withTaskGroup(of: (String, String).self) { group in
            for stage in Stage.all.indices {
                for difficulty in Difficulty.allCases {
                    for (index, (name, style)) in styles.enumerated() {
                        if index > 2, difficulty != .normal { continue }
                        group.addTask {
                            var cells: [String] = []
                            var minutes = 0.0
                            var level = 0
                            for seed in seeds {
                                let end = Bot.play(
                                    ArraialOptions(stage: stage, difficulty: difficulty, talents: typicalTalents(stage: stage)),
                                    style, seed: seed)
                                cells.append(end.lives > 0 ? "\(end.lives)" : "x\(end.wave)")
                                minutes += Double(end.tick) / 3600 / Double(seeds.count)
                                level = max(level, end.hero.level)
                            }
                            let key = "\(stage)\(Difficulty.allCases.firstIndex(of: difficulty)!)\(index)"
                            return (key, "\(Stage.all[stage].name) · \(difficulty.name) · \(name): "
                                + cells.joined(separator: " ") + String(format: "  (%.1f min, herói %d)", minutes, level))
                        }
                    }
                }
            }
            for await (key, line) in group { lines[key] = line }
        }
        for key in lines.keys.sorted() { print("#", lines[key]!) }
        print("# em \(Date().timeIntervalSince(began)) s")
    }
}

/// Faixas que o ajuste precisa respeitar. São jogadores automáticos: medem a dificuldade, e não a graça.
@Suite struct BalanceTests {
    private func lives(_ stage: Int, _ difficulty: Difficulty, _ style: Bot.Style, seeds: ClosedRange<UInt64> = 1...4) async -> [Int] {
        await withTaskGroup(of: Int.self) { group in
            for seed in seeds {
                group.addTask {
                    Bot.play(
                        ArraialOptions(stage: stage, difficulty: difficulty, talents: typicalTalents(stage: stage)),
                        style, seed: seed).lives
                }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
    }

    @Test func anyoneCanWinTheFirstStageOnEasy() async {
        #expect(await lives(0, .easy, .naive).allSatisfy { $0 > 0 })
    }

    @Test(arguments: Stage.all.indices) func normalRewardsSensiblePlay(stage: Int) async {
        #expect(await lives(stage, .normal, .sensible).allSatisfy { $0 > 0 }, "sensato vence")
        if stage > 0 { #expect(await lives(stage, .normal, .naive).allSatisfy { $0 == 0 }, "ao acaso perde") }
    }

    @Test(arguments: Stage.all.indices) func hardIsHardButPossible(stage: Int) async {
        #expect(await lives(stage, .hard, .strong, seeds: 1...8).contains { $0 > 0 })
        if stage > 0 { #expect(await lives(stage, .hard, .naive).allSatisfy { $0 == 0 }) }
    }

    /// Nenhuma torre sozinha resolve as fases seguintes: precisa misturar.
    @Test(arguments: TowerKind.allCases) func noSingleTowerIsEnough(kind: TowerKind) async {
        for stage in 1..<Stage.all.count {
            let wins = await lives(stage, .normal, .only(kind)).count { $0 > 0 }
            #expect(wins <= 1, "só \(kind.name) em \(Stage.all[stage].name)")
        }
    }
}

@Suite struct Tuning {
    /// Vidas médias para cada escala de vida, e em que onda elas se perdem na escala escolhida.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["AJUSTE"] == "1"))
    func scales() async {
        let scales = stride(from: 0.4, through: 2.4, by: 0.2).map { $0 }
        var lines: [Int: String] = [:]
        await withTaskGroup(of: (Int, String).self) { group in
            for stage in Stage.all.indices {
                group.addTask {
                    var text = "\(Stage.all[stage].name)\n"
                    for (name, style) in [("forte", Bot.Style.strong), ("sensato", .sensible), ("ingênuo", .naive)] {
                        var row = "#   \(name): "
                        var chosen: Double?
                        for scale in scales {
                            let (lives, _) = average(stage, style, scale)
                            row += String(format: "%.1f=%.0f ", scale, lives)
                            if lives >= 15 { chosen = scale }
                        }
                        let (_, losses) = average(stage, style, (chosen ?? 0.4) + 0.2)
                        text += row + "\n#      perdas em \((chosen ?? 0.4) + 0.2): "
                            + losses.map { String(format: "%.0f", $0) }.joined(separator: " ") + "\n"
                    }
                    return (stage, text)
                }
            }
            for await (key, line) in group { lines[key] = line }
        }
        for key in lines.keys.sorted() { print("# \(lines[key]!)") }
    }

    private func average(_ stage: Int, _ style: Bot.Style, _ scale: Double) -> (Double, [Double]) {
        let seeds: [UInt64] = [1, 2, 3, 4]
        var total = 0.0
        var losses = Array(repeating: 0.0, count: Stage.all[stage].waves.count + 1)
        for seed in seeds {
            var before = 20
            let end = Bot.play(
                ArraialOptions(stage: stage, talents: typicalTalents(stage: stage)), style, seed: seed, scale: scale
            ) { state in
                if state.lives < before {
                    losses[state.wave] += Double(before - state.lives) / 4
                    before = state.lives
                }
            }
            total += Double(end.lives)
        }
        return (total / Double(seeds.count), losses)
    }
}
