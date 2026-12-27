import Foundation
import SuiteCore
import Testing
@testable import QuintalRules

/// As faixas que o jogo promete. Se uma regra mudar o equilíbrio, algum destes testes avisa.
@Suite struct BalanceTests {
    private func play(_ difficulty: Difficulty, _ style: Bot.Style, yard: Yard = .open, seed: UInt64 = 1) -> QuintalState {
        Bot.play(QuintalOptions(difficulty: difficulty, yard: yard), style, seed: seed)
    }

    @Test(arguments: Yard.allCases) func aGoodMazeWinsEasyWithRoom(yard: Yard) {
        #expect(play(.easy, .sensible, yard: yard).lives >= 5)
    }

    @Test(arguments: Yard.allCases) func aGoodMazeWinsNormal(yard: Yard) {
        // Uma partida em três ainda pode escapar por pouco: o Normal é apertado de propósito.
        #expect([1, 2, 3].count { play(.normal, .sensible, yard: yard, seed: $0).lives > 0 } >= 2)
    }

    @Test func hardGoesFarButIsNotGiven() {
        let ends = [1, 2].map { play(.hard, .sensible, seed: $0) }
        #expect(ends.allSatisfy { $0.wave >= 38 && $0.lives < 12 })
    }

    /// O Difícil é duro, mas não impossível: quem planeja bem vence em todos os quintais.
    @Test(arguments: Yard.allCases) func hardCanBeWon(yard: Yard) {
        let options = QuintalOptions(difficulty: .hard, yard: yard)
        #expect([1, 2].contains { Bot.play(options, .sensible, seed: $0, plan: .expert).lives > 0 })
    }

    /// Uma arruda paga o próprio preço quando encosta em duas torres boas.
    @Test func herbsPayOffBesideStrongTowers() {
        let boost = TowerKind.herb.stats(level: 1).boost
        let strong = (1...3).reduce(0) { $0 + TowerKind.jackfruit.price(level: $1) }
        #expect(boost * Double(2 * strong) > Double(TowerKind.herb.price))
        #expect(boost * Double(2 * TowerKind.jackfruit.price) < Double(TowerKind.herb.price))
    }

    @Test func withoutAMazeNormalIsLost() {
        #expect([1, 2].allSatisfy { play(.normal, .noMaze, seed: $0).lives == 0 })
    }

    @Test func easyForgivesWhoIgnoresTheMaze() {
        #expect([1, 2].allSatisfy { play(.easy, .noMaze, seed: $0).lives > 0 })
    }

    @Test func aBeginnerLearnsBeforeLosing() {
        // Torres ao acaso perdem, mas só depois de ver vários tipos de bicho.
        #expect([1, 2, 3].allSatisfy { play(.easy, .naive, seed: $0).wave >= 8 })
        #expect(play(.normal, .naive).lives == 0)
    }

    /// Mesmo com um labirinto perfeito, um tipo só de torre sai pior que a mistura.
    @Test(arguments: [TowerKind.slingshot, .sprinkler, .slipper, .jackfruit, .popsicle])
    func mixingBeatsAnySingleTower(kind: TowerKind) {
        #expect(play(.normal, .only(kind)).lives < play(.normal, .sensible).lives)
    }
}

@Suite struct BalanceReport {
    /// Cada combinação de opções como o jogador a encontra: `RELATORIO=1 scripts/jogos rules Quintal BalanceReport`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RELATORIO"] == "1"))
    func report() async {
        var lines: [String: String] = [:]
        await withTaskGroup(of: (String, String).self) { group in
            for mode in [Mode.classic, .treasure] {
                for yard in Yard.allCases {
                    for (index, difficulty) in Difficulty.allCases.enumerated() {
                        for (name, style) in [("sensato", Bot.Style.sensible), ("ingênuo", .naive)] {
                            group.addTask {
                                let options = QuintalOptions(difficulty: difficulty, mode: mode, yard: yard)
                                let cells = [UInt64(1), 2].map { seed in
                                    let end = Bot.play(options, style, seed: seed)
                                    return (end.lives > 0 ? "\(end.lives)" : "x\(end.wave)") + String(format: " (%.0f min)", Double(end.tick) / 3600)
                                }
                                return ("\(mode)\(yard)\(name)\(index)", "\(mode.name) · \(yard.name) · \(difficulty.name) · \(name): \(cells.joined(separator: "  "))")
                            }
                        }
                    }
                }
            }
            for await (key, line) in group { lines[key] = line }
        }
        for key in lines.keys.sorted() { print("#", lines[key]!) }
    }
}

@Suite struct Tuning {
    /// Só para ajustar: `AJUSTE=1 scripts/jogos rules Quintal Tuning`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["AJUSTE"] == "1"))
    func scales() async {
        let styles: [(String, Bot.Style)] = [
            ("sensato", .sensible), ("ingênuo", .naive), ("sem labirinto", .noMaze), ("só estilingue", .only(.slingshot)),
            ("só esguicho", .only(.sprinkler)), ("só jaqueira", .only(.jackfruit)), ("só chinelo", .only(.slipper)),
            ("só geladinho", .only(.popsicle)),
        ]
        let began = Date()
        for yard in Yard.allCases { print("# plano", yard.name, Maze.plan(yard, [.across]).count, Maze.plan(yard, [.across, .down]).count, Maze.lengths(yard)) }
        print("# planos em \(Date().timeIntervalSince(began)) s")
        var lines: [String: String] = [:]
        await withTaskGroup(of: (String, String).self) { group in
            for (index, (name, style)) in styles.enumerated() {
                for difficulty in Difficulty.allCases where index < 2 || difficulty == .normal {
                    for scale in index == 0 ? [0.7, 0.75] : [0.7] {
                        group.addTask {
                            let ends = [1, 2].map { Bot.play(QuintalOptions(difficulty: difficulty), style, seed: $0, scale: scale) }
                            let text = ends.map { end in
                                let route = end.options.difficulty.crossings.map { c in
                                    end.field.bestEntrance(c).map { String(end.field.remaining[c.rawValue][$0] / 10) } ?? "-" }
                                return (end.lives > 0 ? "\(end.lives) vidas" : "x\(end.wave)") + " [\(end.towers.count) torres, \(route.joined(separator: "+")) casas]"
                            }.joined(separator: " | ")
                            return ("\(index)\(difficulty.crossings.count)\(difficulty.waves)\(scale)", "\(name) · \(difficulty.name) · \(scale): \(text)")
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
