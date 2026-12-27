import DefenseKit
import SuiteCore
@testable import XepaRules

/// Jogadores automáticos, para medir o equilíbrio sem tela.
struct Bot {
    enum Style: Equatable {
        /// Não sai do lugar. Escolhe qualquer carta.
        case still
        /// Vai atrás de sementes e só desvia em cima da hora. Escolhe qualquer carta.
        case novice
        /// Olha em volta antes de andar e monta um conjunto de armas.
        case careful
    }

    let style: Style
    /// Arma que ele tenta ter, para comparar umas com as outras.
    var favorite: Arm?
    /// Só usa a favorita, desde o começo.
    var isPurist = false
    var random: SeededGenerator

    static func play(
        _ options: XepaOptions, _ style: Style, seed: UInt64, favorite: Arm? = nil, isPurist: Bool = false, maxSeconds: Int = 1500,
        watch: (XepaState) -> Void = { _ in }
    ) -> XepaState {
        var state = XepaRules.newGame(options: options, seed: seed)
        var bot = Bot(style: style, favorite: favorite, isPurist: isPurist, random: SeededGenerator(seed: seed ^ 0xB07))
        if isPurist, let favorite { state.arms = [Owned(kind: favorite)] }
        while !XepaRules.status(of: state).isFinished, state.seconds < maxSeconds {
            if state.isChoosing {
                bot.choose(&state)
            } else if state.tick.isMultiple(of: style == .novice ? 18 : 9) {
                _ = XepaRules.apply(.steer(bot.way(state)), to: &state)
            }
            XepaRules.tick(&state)
            watch(state)
        }
        return state
    }

    // MARK: Cartas

    private mutating func choose(_ state: inout XepaState) {
        guard style == .careful else {
            _ = XepaRules.apply(.choose(random.int(below: state.offers.count)), to: &state)
            return
        }
        let values = state.offers.map { value($0, state) }
        let best = values.indices.max { values[$0] < values[$1] }!
        if values[best] < 4, XepaRules.apply(.swap, to: &state) { return choose(&state) }
        _ = XepaRules.apply(.choose(best), to: &state)
    }

    private func value(_ offer: Offer, _ state: XepaState) -> Double {
        switch offer {
        case .arm(let kind, let level):
            if isPurist, kind != favorite { return 0 }
            if level == 1 {
                if kind == favorite { return 20 }
                let hasPartner = state.gear.contains { $0.kind == kind.partner }
                return state.arms.count < 3 ? 7 : hasPartner ? 6 : 5
            }
            return 6 + Double(level) * 0.5 + (kind == favorite ? 3 : 0)
        case .gear(let kind, let level):
            let helps = state.arms.contains { $0.kind == kind.partner }
            if level == 1 { return helps ? 8 : kind == .lunch || kind == .coffee ? 5 : 2 }
            return kind == .lunch || kind == .coffee || kind == .umbrella ? 5 : 3.5
        case .snack: return state.hero.health < state.power.maxHealth / 2 ? 5 : 1
        case .coins: return 2
        }
    }

    // MARK: Pés

    private func way(_ state: XepaState) -> Place {
        let hero = state.hero.position
        if style == .still { return .zero }
        let threats = state.mobs.filter { $0.position.distance(to: hero) < 6 + $0.radius }
        if style == .novice {
            if let near = threats.min(by: { $0.position.distance(to: hero) - $0.radius < $1.position.distance(to: hero) - $1.radius }),
               near.position.distance(to: hero) - near.radius < 1.1 { return (hero - near.position).direction }
            return goal(state).map { ($0 - hero).direction } ?? Place(1, 0)
        }
        let target = goal(state)
        // Com armas de curto alcance ele joga colado: longe demais, elas não acertam ninguém.
        let close = state.arms.filter { [.broom, .shout, .coconut].contains($0.kind) }.reduce(0) { $0 + $1.level }
        let share = Double(close) / Double(state.arms.reduce(0) { $0 + $1.level })
        let fear = 1.2 - 0.6 * share
        let near = state.mobs.filter { !$0.kind.isBoss }.min { $0.position.distance(to: hero) < $1.position.distance(to: hero) }
        var best = (way: Place.zero, cost: Double.greatestFiniteMagnitude)
        for step in -1..<16 {
            let way = step < 0 ? Place.zero : Turn.direction(step * Turn.full / 16)
            var cost = 0.0
            for ahead in [0.35, 0.8] {
                let spot = state.options.venue.clamped(hero + way * (state.power.speed * ahead), margin: 0.5)
                for mob in threats {
                    let later = mob.dash != 0 ? mob.position + mob.heading * (mob.kind.stats.speed * 3.5 * ahead)
                        : mob.position.moved(toward: hero, by: mob.kind.stats.speed * ahead)
                    let gap = later.distance(to: spot) - mob.radius - 0.4
                    cost += gap < 0 ? 12 : fear / (gap * gap + 0.25)
                }
                for shot in state.missiles where shot.isHostile {
                    let later = shot.position + shot.velocity * (60 * ahead)
                    if later.distance(to: spot) < 0.9 { cost += 8 }
                }
                if let near, share > 0.3 { cost += max(0, near.position.distance(to: spot) - 2.5) * share }
                if let target { cost += spot.distance(to: target) * 0.55 }
                // Encurralar-se é o maior perigo de um lugar fechado.
                let edge = state.options.venue.bounds
                if let x = edge.x, abs(spot.x) > x - 3 { cost += (abs(spot.x) - x + 3) * 1.5 }
                if let y = edge.y, y > 10, abs(spot.y) > y - 3 { cost += (abs(spot.y) - y + 3) * 1.5 }
            }
            if cost < best.cost { best = (way, cost) }
        }
        return best.way
    }

    private func goal(_ state: XepaState) -> Place? {
        let hero = state.hero.position
        let hurt = state.hero.health < state.power.maxHealth * 0.7
        if let item = state.pickups.filter({ $0.kind != .coin && ($0.kind != .pastel || hurt) && $0.position.distance(to: hero) < 16 })
            .min(by: { $0.position.distance(to: hero) < $1.position.distance(to: hero) }) { return item.position }
        return state.seeds.filter { !$0.isPulled }.max { a, b in
            Double(a.value) / (1 + a.position.distance(to: hero)) < Double(b.value) / (1 + b.position.distance(to: hero))
        }?.position
    }
}
