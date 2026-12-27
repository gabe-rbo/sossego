import Foundation
import SuiteCore
import Testing
@testable import CoroaRules

/// Joga a aventura inteira sozinho: anda pelos mapas, conversa, compra, luta e descansa.
struct Bot {
    enum Style { case novice, careful }

    struct Report {
        var levels: [(Monster, Int, Int)] = []
        var moves = 0
        var fights = 0
        var commands = 0
        var chests = 0
        var state: CoroaState
        var longest = 0
        var isDone = false
        /// Onde caiu, contra quem e com que nível.
        var falls: [String] = []
        /// Ordens dadas e a menor vida do grupo, em centésimos, em cada chefe vencido.
        var bosses: [String] = []
    }

    private var orders = 0
    private var lowest = 100

    struct Stuck: Error { let text: String }

    let style: Style
    var state: CoroaState
    var report: Report
    var random = SeededGenerator(seed: 99)
    var budget = 60_000
    var watch: ((CoroaState) -> Void)?

    init(_ options: CoroaOptions, _ style: Style, seed: UInt64) throws {
        self.style = style
        state = try CoroaRules.newGame(options: options, seed: seed)
        report = Report(state: state)
    }

    // MARK: Jogar

    mutating func play(_ move: CoroaRules.Move) throws {
        budget -= 1
        guard budget > 0 else { throw Stuck(text: "sem fim em \(state.spot), níveis \(state.party.map(\.level)), ouro \(state.gold), quedas \(state.defeats)") }
        guard let next = CoroaRules.applying(move, to: state) else { throw Stuck(text: "recusou \(move) em \(state.spot) \(state.scene)") }
        state = next
        report.moves += 1
        watch?(state)
    }

    /// Resolve conversas e batalhas. Devolve `false` se o grupo caiu.
    mutating func clear() throws -> Bool {
        var stood = true
        while true {
            switch state.scene {
            case .message: try play(.proceed)
            case .battle(let battle):
                if battle.outcome != nil {
                    if battle.outcome == .lost {
                        stood = false
                        report.falls.append("\(state.spot.place)[\(battle.foes.map(\.kind.rawValue).joined(separator: "+"))]n\(state.party[0].level)")
                    }
                    if case .won = battle.outcome, battle.isBoss {
                        report.levels.append((battle.foes[0].kind, state.party[0].level, state.defeats))
                        report.bosses.append("\(battle.foes[0].kind.rawValue) n\(state.party[0].level) o\(orders) v\(lowest)")
                    }
                    (orders, lowest) = (0, 100)
                    report.fights += 1
                    try play(.collect)
                } else {
                    report.commands += 1
                    orders += 1
                    lowest = min(lowest, state.party.map(\.life).reduce(0, +) * 100 / state.party.map(\.stats.life).reduce(0, +))
                    try play(.fight(command(battle)))
                }
            case .field, .ended: return stood
            case .shop, .inn: try play(.leave)
            }
        }
    }

    // MARK: Andar

    /// Vai até a coisa e interage com ela, ou pisa nela se for passagem. `false` se caiu no caminho.
    mutating func visit(_ letter: Character) throws -> Bool {
        let place = state.spot.place
        let goal = state.chart.letters[letter]!
        var path: [GridDirection] = []
        while state.spot.place == place {
            let isPassage: Bool
            if case .passage = state.thing(at: goal) { isPassage = true } else { isPassage = false }
            if state.thing(at: goal) == nil { return true }
            if isPassage, state.spot.point == goal {
                try play(.interact)
                return true
            }
            if path.isEmpty {
                guard let route = state.route(to: goal) else { throw Stuck(text: "sem caminho até \(letter) em \(place)") }
                path = route
            }
            if path.count == 1, !isPassage {
                if state.facing != path[0] { try play(.walk(path[0])) }
                if case .chest = state.thing(at: goal), state.isSolved(goal) { return true }
                if case .lever = state.thing(at: goal), state.isSolved(goal) { return true }
                try play(.interact)
                return true
            }
            try play(.walk(path.removeFirst()))
            guard try clear() else { return false }
            if state.spot.place == place, !state.spot.place.isTown { try patchUp() }
        }
        return true
    }

    mutating func patchUp() throws {
        for hero in state.party where Double(hero.life) < Double(hero.stats.life) * (style == .careful ? 0.65 : 0.45) {
            if let bento = state.hero(.bento), bento.energy > bento.stats.energy / 3 { _ = try? play(.cast(.mend, by: .bento, on: hero.kind)) }
            else if state.count(.herb) > 3 { try play(.use(.herb, hero.kind)) }
            else if state.count(.potion) > 3 { try play(.use(.potion, hero.kind)) }
        }
    }

    /// Sem pena nem Regresso, sai a pé.
    mutating func walk(to town: Place) throws {
        while state.spot.place != town {
            let door: Character = switch state.spot.place {
            case .world: town == .village ? "1" : town == .harbor ? "2" : "3"
            case .village, .harbor, .mountain, .ruins1, .cave1, .tower1, .castle1, .lair: "X"
            default: "D"
            }
            _ = try visit(door)
        }
    }

    // MARK: Vila

    mutating func provision(_ town: Place) throws {
        if state.spot.place != town {
            if state.canTravel, state.towns.contains(town) { try play(.travel(town)) } else { try walk(to: town) }
        }
        // Vende o que ninguém usa.
        for letter in ["A", "M"] as [Character] {
            _ = try visit(letter)
            guard case .shop(let shop) = state.scene else { throw Stuck(text: "sem loja em \(town)") }
            try dress()
            for stack in state.bag where stack.item.slot != nil && stack.item.slot != .charm { try play(.sell(stack.item, stack.count)) }
            for item in shop.items where item.slot != nil && item.slot != .charm {
                for hero in state.party where item.fits(hero.kind) {
                    guard worth(item) > worth(hero[item.slot!]), state.gold >= item.price else { continue }
                    try play(.buy(item, 1))
                    try play(.equip(hero.kind, item.slot!, item))
                }
            }
            if letter == "M" {
                let heal: Item = shop.items.contains(.potion) && state.party[0].level > 7 ? .potion : .herb
                let wanted = style == .careful ? 8 : 4
                for (item, count) in [(heal, wanted), (.feather, 2), (.salts, style == .careful ? 3 : 1), (.clearWater, style == .careful ? 4 : 1)] {
                    while shop.items.contains(item), state.count(item) < count, state.gold >= item.price + 60 { try play(.buy(item, 1)) }
                }
            }
            try play(.leave)
        }
        try sleep()
    }

    mutating func sleep() throws {
        _ = try visit("I")
        guard case .inn(let inn) = state.scene else { throw Stuck(text: "sem pousada") }
        try play(state.gold >= inn.price ? .rest : .leave)
        _ = try clear()
    }

    func worth(_ item: Item?) -> Int {
        guard let item else { return 0 }
        let bonus = item.bonus
        return bonus.attack + bonus.defense + bonus.magic + bonus.agility + bonus.life / 3 + bonus.energy / 3 + bonus.spirit
    }

    mutating func dress() throws {
        for hero in state.party {
            for stack in state.bag {
                guard let slot = stack.item.slot, stack.item.fits(hero.kind), let now = state.hero(hero.kind),
                      worth(stack.item) > worth(now[slot]) else { continue }
                try play(.equip(hero.kind, slot, stack.item))
            }
        }
    }

    // MARK: Batalha

    func command(_ battle: Battle) -> Command {
        let index = battle.turn!, hero = state.party[index]
        let arena = Arena(state, battle)
        let foes = arena.standingFoes
        let weakest = foes.min { battle.foes[$0].life < battle.foes[$1].life }!
        let hurt = arena.standingHeroes.min { share($0) < share($1) }!
        let isLong = battle.isBoss
        func can(_ skill: Skill) -> Bool { hero.skills.contains(skill) && state.canUse(skill) }
        let fallen = state.party.indices.first { state.party[$0].isDown }
        if let fallen, isLong {
            if can(.rouse) { return .skill(.rouse, fallen) }
            if state.count(.salts) > 0 { return .item(.salts, fallen) }
        }
        let limit = style == .careful ? 0.5 : 0.33
        if share(hurt) < limit {
            let isWide = arena.standingHeroes.count { share($0) < 0.6 } > 1
            if can(.mendAll), isWide { return .skill(.mendAll, nil) }
            if can(.mend) { return .skill(.mend, hurt) }
            if share(hurt) < limit * 0.8 || state.hero(.bento) == nil {
                if state.count(.potion) > 0, state.party[hurt].stats.life > 70 { return .item(.potion, hurt) }
                if state.count(.herb) > 0 { return .item(.herb, hurt) }
            }
        }
        if style == .novice {
            // Bate quase sempre; às vezes lembra das técnicas.
            if hero.kind == .lia, can(.spark), battle.foes.count > 1 || isLong { return .skill(.spark, weakest) }
            if hero.kind == .tome, isLong, can(.heavyBlow) { return .skill(.heavyBlow, weakest) }
            return .attack(weakest)
        }
        if isLong {
            if can(.warCry), battle.heroes[index].might == 0 { return .skill(.warCry, nil) }
            if can(.ward), battle.heroes[index].guarded == 0 { return .skill(.ward, nil) }
            if hero.kind == .lia || hero.kind == .bento, hero.energy < 12, state.count(.clearWater) > 0 { return .item(.clearWater, index) }
        }
        let reserve = isLong || hero.energy * 2 > hero.stats.energy
        if reserve {
            let best = hero.skills.filter { can($0) && $0.spec.spell != nil || $0.spec.strike != nil && can($0) }.max { value($0, arena, foes) < value($1, arena, foes) }
            if let best, value(best, arena, foes) > value(nil, arena, foes) * 1.2 {
                let target = foes.max { affinity(best, battle.foes[$0].kind) < affinity(best, battle.foes[$1].kind) }!
                return .skill(best, best.spec.aim == .foe ? target : nil)
            }
        }
        return .attack(weakest)
    }

    private func share(_ index: Int) -> Double { Double(state.party[index].life) / Double(state.party[index].stats.life) }

    private func affinity(_ skill: Skill, _ kind: Monster) -> Double {
        guard let element = skill.spec.element else { return 1 }
        return kind.weakness == element ? 1.5 : kind.resistances.contains(element) ? 0.5 : 1
    }

    /// Dano esperado de uma técnica, em todos os alvos.
    private func value(_ skill: Skill?, _ arena: Arena, _ foes: [Int]) -> Double {
        let stats = state.party[arena.battle.turn!].stats
        func one(_ foe: Int) -> Double {
            let other = arena.battle.foes[foe].kind.stats
            let attack = Double(stats.attack), magic = Double(stats.magic)
            guard let spec = skill?.spec else { return attack * attack / (attack + Double(other.defense)) }
            if let power = spec.spell { return magic * magic / (magic + Double(other.spirit)) * power * affinity(skill!, arena.battle.foes[foe].kind) }
            return attack * attack / (attack + (spec.pierces ? 0 : Double(other.defense))) * (spec.strike ?? 0) * Double(spec.hits)
        }
        let values = foes.map(one)
        return skill?.spec.aim == .foes ? values.reduce(0, +) : values.max()!
    }

    // MARK: Aventura

    /// Luta perto da vila até o nível pedido.
    mutating func train(to level: Int, near town: Place) throws {
        while state.party[0].level < level {
            try provision(town)
            if state.spot.place.isTown { _ = try visit("X") }
            guard state.spot.place == .world else { continue }
            for _ in 0..<160 where state.party[0].level < level {
                let ways = GridDirection.allCases.filter { way in
                    let next = state.spot.point.moved(way)
                    if case .passage = state.thing(at: next) { return false }
                    return !state.isBlocked(next)
                }
                try play(.walk(random.element(of: ways)!))
                guard try clear() else { break }
                try patchUp()
                if state.party.contains(where: { $0.life * 4 < $0.stats.life }) { break }
            }
        }
    }

    /// Percorre uma masmorra: cada lista é um andar, na ordem em que se passa por eles.
    mutating func delve(from town: Place, door: Character, floors: [[Character]], done: String) throws {
        var tries = 0
        while !state.marks.contains(done), state.scene != .ended {
            tries += 1
            if tries > 1 { try train(to: state.party[0].level + 1, near: town) }
            guard tries < 12 else { throw Stuck(text: "não passa de \(floors), níveis \(state.party.map(\.level))") }
            try provision(town)
            if state.spot.place.isTown { _ = try visit("X") }
            guard try visit(door) else { continue }
            run: for floor in floors {
                for letter in floor {
                    try dress()
                    if let point = state.chart.letters[letter], state.thing(at: point) == nil { continue }
                    guard try visit(letter), try clear() else { break run }
                    if state.scene == .ended { break run }
                }
            }
            // Já venceu, mas ainda está lá dentro: volta para a vila.
            if state.scene != .ended, state.canTravel, state.spot.place != town { try play(.travel(town)) }
        }
    }

    static func adventure(_ options: CoroaOptions, _ style: Style, seed: UInt64, withDragon: Bool = false,
                          watch: ((CoroaState) -> Void)? = nil) throws -> Report {
        var bot = try Bot(options, style, seed: seed)
        bot.watch = watch
        _ = try bot.clear()
        _ = try bot.visit("E")
        _ = try bot.clear()
        let extra = style == .careful ? 1 : 0
        try bot.train(to: 3, near: .village)
        try bot.delve(from: .village, door: "4", floors: [["1", "3", "2", "U"], ["1", "2", "L", "F", "B"]], done: Mark.ruby)
        try bot.provision(.village)
        _ = try bot.visit("X")
        while bot.state.spot.place != .harbor { if try !bot.visit("2") { _ = try bot.visit("X") } }
        _ = try bot.visit("H"); _ = try bot.clear()
        _ = try bot.visit("K"); _ = try bot.clear()
        try bot.train(to: 7 + extra, near: .harbor)
        try bot.delve(from: .harbor, door: "5", floors: [["1", "2", "4", "3", "U"], ["1", "L", "F", "2", "B", "3"]], done: Mark.sapphire)
        try bot.provision(.harbor)
        _ = try bot.visit("X")
        while bot.state.spot.place != .mountain { if try !bot.visit("3") { _ = try bot.visit("X") } }
        _ = try bot.visit("T"); _ = try bot.clear()
        try bot.train(to: 12 + extra, near: .mountain)
        try bot.delve(from: .mountain, door: "6", floors: [["1", "2", "3", "U"], ["3", "L", "1", "2", "U"], ["1", "2", "F", "B"]], done: Mark.emerald)
        if withDragon {
            try bot.train(to: 20, near: .mountain)
            try bot.delve(from: .mountain, door: "8", floors: [["F", "B", "1", "2"]], done: Chart.mark(.lair, Atlas.chart(.lair).letters["B"]!))
        }
        // O castelo fica do lado da primeira vila, mas as compras são na Serra.
        try bot.provision(.mountain)
        try bot.play(.travel(.village))
        try bot.delve(from: .village, door: "7",
                      floors: [["L", "1", "2", "3", "U"], ["1", "2", "3", "L", "4", "B", "U"], ["1", "2", "3", "F", "B"]], done: "fim")
        bot.report.state = bot.state
        bot.report.isDone = bot.state.scene == .ended
        return bot.report
    }
}
