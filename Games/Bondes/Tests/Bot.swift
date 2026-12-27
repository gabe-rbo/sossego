import ArcadeKit
import BondesRules
import SuiteCore

/// Um jogador simples: liga cada ponto novo pelo menor caminho e gasta as passagens onde a fila aperta.
struct Bot {
    /// Passos entre duas decisões.
    var patience = 90

    func input(_ state: BondesState) -> BondesInput? {
        guard state.clock % patience == 0 else { return nil }
        if let join = connect(state) { return join }
        return spend(state)
    }

    private func connect(_ state: BondesState) -> BondesInput? {
        let reached = Set(state.lines.flatMap(\.stops))
        guard let lost = state.stops.indices.first(where: { !reached.contains($0) }) else { return nil }
        var best: (cost: Double, input: BondesInput)?
        func offer(_ line: Int, _ stops: [Int], _ isLoop: Bool, _ cost: Double) {
            guard best == nil || cost < best!.cost,
                  BondesRules.problem(line: line, stops: stops, isLoop: isLoop, in: state) == nil else { return }
            best = (cost, .setRoute(line: line, stops: stops, isLoop: isLoop))
        }
        func gap(_ a: Int, _ b: Int) -> Double { (state.stops[a].position - state.stops[b].position).length }
        for (number, line) in state.lines.enumerated() {
            if !line.isDrawn {
                // Uma linha nova começa pelo ponto mais cheio por perto e passa por outro.
                let near = state.stops.indices.filter { $0 != lost }.sorted { gap($0, lost) < gap($1, lost) }
                for a in near.prefix(3) {
                    offer(number, [lost, a], false, gap(lost, a) - 1)
                    for b in near.prefix(5) where a != b && state.spareTrams > 0 {
                        offer(number, [lost, a, b], false, gap(lost, a) + gap(a, b) * 0.3 - 2)
                    }
                }
                continue
            }
            let crowd = Double(line.stops.count) * 0.35
            for slot in 0...line.stops.count {
                var stops = line.stops
                stops.insert(lost, at: slot)
                let before = slot > 0 ? line.stops[slot - 1] : (line.isLoop ? line.stops.last! : nil)
                let after = slot < line.stops.count ? line.stops[slot] : (line.isLoop ? line.stops[0] : nil)
                var cost = crowd
                if let before { cost += gap(before, lost) }
                if let after { cost += gap(after, lost) }
                if let before, let after { cost -= gap(before, after) }
                offer(number, stops, line.isLoop, cost)
            }
        }
        if let best { return best.input }
        return state.coins >= state.price(of: .bridge) ? .buyBridge : nil
    }

    private func spend(_ state: BondesState) -> BondesInput? {
        if let empty = state.lines.firstIndex(where: { !$0.isDrawn }) {
            // Com linha sobrando, liga os dois pontos mais cheios que ainda não são vizinhos.
            let busy = state.stops.indices.sorted { state.stops[$0].waiting.count > state.stops[$1].waiting.count }
            if state.spareTrams > 0, busy.count >= 3 {
                return .setRoute(line: empty, stops: Array(busy.prefix(3)), isLoop: false)
            }
        }
        let load = state.lines.indices.filter { state.lines[$0].isDrawn }.map { line -> (line: Int, need: Double) in
            let waiting = state.lines[line].stops.reduce(0) { $0 + state.stops[$1].waiting.count }
            let seats = state.trams.filter { $0.line == line }.reduce(0) { $0 + $1.capacity }
            return (line, Double(waiting) / Double(max(seats, 3)))
        }.sorted { $0.need > $1.need }
        guard let worst = load.first else { return nil }
        if state.spareTrams > 0 { return .addTram(line: worst.line) }
        if state.lines.count < 5, state.lines.count < 3 + state.stops.count / 7 {
            return state.coins >= state.price(of: .line) ? .buyLine : nil
        }
        if state.trams(on: worst.line) > state.trailers(on: worst.line) + 1,
           state.coins >= state.price(of: .trailer) { return .addTrailer(line: worst.line) }
        if state.price(of: .shelter) < state.price(of: .tram), state.coins >= state.price(of: .shelter),
           let stop = state.stops.indices.max(by: { state.stops[$0].crowding < state.stops[$1].crowding }),
           state.stops[stop].crowding > 0.3 { return .buyShelter(stop: stop) }
        return state.coins >= state.price(of: .tram) ? .addTram(line: worst.line) : nil
    }

    static func play(_ options: BondesOptions, seed: UInt64, patience: Int = 90, limit: Int = 60 * 60 * 40) throws -> BondesState {
        let bot = Bot(patience: patience)
        var state = try BondesRules.newGame(options: options, seed: seed)
        while state.closedStop == nil, state.clock < limit {
            if let input = bot.input(state) { _ = BondesRules.apply(input, to: &state) }
            BondesRules.tick(&state)
        }
        return state
    }
}
