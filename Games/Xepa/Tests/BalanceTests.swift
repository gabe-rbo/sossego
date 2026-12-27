import Foundation
import SuiteCore
import Testing
@testable import XepaRules

/// As faixas que o jogo promete. Se uma regra mudar o equilíbrio, algum destes testes avisa.
@Suite struct BalanceTests {
    private func ends(_ options: XepaOptions, _ style: Bot.Style, _ seeds: ClosedRange<UInt64>, maxSeconds: Int = 900) -> [XepaState] {
        seeds.map { Bot.play(options, style, seed: $0, maxSeconds: maxSeconds) }
    }

    @Test(arguments: HeroKind.allCases) func everyHeroCanWinNormal(hero: HeroKind) {
        #expect(ends(XepaOptions(hero: hero), .careful, 1...5).contains { $0.hasBeatenBoss })
    }

    @Test(arguments: Venue.allCases) func everyPlaceCanBeWon(venue: Venue) {
        #expect(ends(XepaOptions(venue: venue), .careful, 1...5).contains { $0.hasBeatenBoss })
    }

    @Test func hardCanBeWonWithAGoodStall() {
        let half = Talent.allCases.map { ($0.topLevel + 1) / 2 }
        #expect(ends(XepaOptions(difficulty: .hard, talents: half), .careful, 1...5).contains { $0.hasBeatenBoss })
    }

    @Test func standingStillLosesButNotAtOnce() {
        #expect(ends(XepaOptions(), .still, 1...3).allSatisfy { (30..<180).contains($0.seconds) })
    }

    @Test func aBeginnerHasTimeToLearn() {
        #expect(ends(XepaOptions(difficulty: .easy), .novice, 1...4).allSatisfy { $0.seconds > 150 })
        #expect(ends(XepaOptions(), .novice, 1...4).allSatisfy { $0.seconds > 100 })
    }

    @Test func theStallMakesABeginnerLastLonger() {
        let half = Talent.allCases.map { ($0.topLevel + 1) / 2 }
        let without = ends(XepaOptions(), .novice, 1...5).reduce(0) { $0 + $1.seconds }
        #expect(ends(XepaOptions(talents: half), .novice, 1...5).reduce(0) { $0 + $1.seconds } > without)
    }

    @Test func theEndlessEnds() {
        let end = Bot.play(XepaOptions(mode: .endless), .careful, seed: 1, maxSeconds: 3600)
        #expect(end.hero.health <= 0 && end.seconds > 600)
    }
}

@Suite struct Report {
    /// `RELATORIO=1 scripts/jogos rules Xepa Report`
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RELATORIO"] == "1"))
    func table() async {
        let half = Talent.allCases.map { ($0.topLevel + 1) / 2 }
        var jobs: [(String, XepaOptions, Bot.Style, Arm?)] = []
        let pure = ProcessInfo.processInfo.environment["PURO"] == "1"
        for difficulty in Difficulty.allCases where !pure {
            for (name, style) in [("parado", Bot.Style.still), ("novato", .novice), ("cuidadoso", .careful)] {
                jobs.append(("1 \(difficulty.name) \(name)", XepaOptions(difficulty: difficulty), style, nil))
            }
            jobs.append(("2 \(difficulty.name) cuidadoso, meia barraca", XepaOptions(difficulty: difficulty, talents: half), .careful, nil))
            jobs.append(("2 \(difficulty.name) novato, meia barraca", XepaOptions(difficulty: difficulty, talents: half), .novice, nil))
        }
        for hero in HeroKind.allCases { jobs.append(("3 herói \(hero.name)", XepaOptions(hero: hero), .careful, nil)) }
        for venue in Venue.allCases { jobs.append(("4 lugar \(venue.name)", XepaOptions(venue: venue), .careful, nil)) }
        for arm in Arm.allCases { jobs.append(("5 arma \(arm.name)", XepaOptions(), .careful, arm)) }
        var lines: [String] = []
        let began = Date()
        await withTaskGroup(of: String.self) { group in
            for (name, options, style, favorite) in jobs {
                group.addTask {
                    let ends = (1...5).map { Bot.play(options, style, seed: UInt64($0), favorite: favorite, isPurist: pure, maxSeconds: 900) }
                    let cells = ends.map { ($0.hasBeatenBoss ? "V" : "") + String(format: "%d:%02d", $0.seconds / 60, $0.seconds % 60) }
                    let mean = { (f: (XepaState) -> Double) in ends.reduce(0) { $0 + f($1) } / Double(ends.count) }
                    var tail = String(format: " nv %.0f, %.0f quedas, %.0f trocados", mean { Double($0.level) }, mean { Double($0.kills) }, mean { Double($0.payout) })
                    if let favorite {
                        tail += String(format: ", %.0f%% do dano", 100 * mean { $0.tally[XepaState.slot[favorite]!] / max(1, $0.tally.reduce(0, +)) })
                    }
                    return "\(name): \(cells.joined(separator: " "))\(tail)"
                }
            }
            for await line in group { lines.append(line) }
        }
        for line in lines.sorted() { print("#", line) }
        print("# em \(Int(Date().timeIntervalSince(began))) s")
    }

    /// Uma partida minuto a minuto.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RELATORIO"] == "1"))
    func diary() {
        var last = -1
        var peak = 0
        let end = Bot.play(XepaOptions(), .careful, seed: 1, maxSeconds: 900) { state in
            peak = max(peak, state.mobs.count)
            guard state.seconds / 30 != last else { return }
            last = state.seconds / 30
            let kit = state.arms.map { "\($0.kind.rawValue)\($0.level)" } + state.gear.map { "\($0.kind.rawValue)\($0.level)" }
            print("~", String(format: "%d:%02d", state.minute, state.seconds % 60), "vida", Int(state.hero.health), "nv", state.level, "quedas", state.kills,
                  "campo", state.mobs.count, "sementes", state.seeds.count, kit.joined(separator: " "))
        }
        print("~ fim", end.seconds, end.hasBeatenBoss, "pico", peak)
    }
}
