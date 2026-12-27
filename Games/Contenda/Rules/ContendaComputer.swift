import SuiteCore

/// Um adversário. Todos os níveis veem a mesma mesa; os mais fortes pensam mais ataques à frente e erram
/// menos ao comparar.
public struct ContendaComputer: ComputerPlayer {
    public typealias Rules = ContendaRules

    struct Settings: Sendable {
        /// Quantos ataques comparar em cada passo da sequência.
        var widths: [Int]
        /// Erro ao comparar, na escala do valor de uma posição.
        var noise: Float
        var weights = Weights.standard
    }

    let settings: Settings

    public init(level: ComputerLevel) {
        settings = switch level {
        case .iniciante: Settings(widths: [1], noise: 4)
        case .casual: Settings(widths: [2], noise: 2)
        case .intermediario: Settings(widths: [3, 1], noise: 1.4)
        case .forte: Settings(widths: [4, 2, 1], noise: 0.85)
        case .mestre: Settings(widths: [6, 4, 2, 2, 1, 1], noise: 0)
        }
    }

    init(settings: Settings) { self.settings = settings }

    public func chooseMove(from view: ContendaRules.Observation, seat: Seat, random: inout SeededGenerator) throws -> ContendaMove {
        let table = view.table, world = table.world, me = Int8(view.seat)
        let judge = Judge(view, weights: settings.weights)
        let planner = Planner(judge: judge, widths: settings.widths)
        let board = Board(owner: table.owner, troops: table.troops, hasConquered: table.hasConquered)
        func noise() -> Float { settings.noise == 0 ? 0 : settings.noise * (Float(random.int(below: 2001)) / 1000 - 1) }

        if table.canExchange, let cards = bestSet(view) { return .exchange(cards) }

        switch table.phase {
        case .place:
            // Primeiro as que só podem ficar em uma região.
            if let region = world.regions.indices.first(where: { table.regional[$0] > 0 }) {
                let places = world.regions[region].territories
                let edge = places.filter { world.neighbors[$0].contains { board.owner[$0] != me } }
                let choice = planner.placement(of: table.regional[region], among: edge.isEmpty ? places : edge, on: board, attacks: !table.isPeace, noise: noise)
                return .place(at: choice.place, count: choice.count)
            }
            let mine = board.owner.indices.filter { board.owner[$0] == me }
            let edge = mine.filter { world.neighbors[$0].contains { board.owner[$0] != me } }
            let choice = planner.placement(of: table.reserve, among: edge.isEmpty ? mine : edge, on: board, attacks: !table.isPeace, noise: noise)
            return .place(at: choice.place, count: choice.count)

        case .occupy(let from, let to, let extra):
            // Compara levar tudo, a metade ou nada, contando os ataques que ainda dá para fazer.
            var best = 0, top = -Float.infinity
            for count in Set([0, extra / 2, extra]).sorted() {
                var next = board
                next.troops[from] -= Int16(count)
                next.troops[to] += Int16(count)
                let value = planner.attack(on: next).value + noise() * 0.5
                if value >= top { (best, top) = (count, value) }
            }
            return .occupy(best)

        case .attack:
            if !table.isPeace {
                try Task.checkCancellation()
                let stay = judge.value(board)
                var best: Planner.Attack?, top = stay + noise() * 0.5
                for option in planner.options(on: board, limit: settings.widths[0]) {
                    let value = option.value + noise()
                    if value > top { (best, top) = (option.attack, value) }
                }
                if let best {
                    // Um exército grande para na metade e pensa de novo.
                    let troops = Int(board.troops[best.from])
                    return .assault(from: best.from, to: best.to, keep: troops > 7 ? troops / 2 : 1)
                }
            }
            return planner.redeployment(on: board, table: table, noise: { noise() * 0.2 }) ?? .endTurn

        case .redeploy: return planner.redeployment(on: board, table: table, noise: { noise() * 0.2 }) ?? .endTurn
        case .over: throw CancellationError()
        }
    }

    /// A troca que rende mais: primeiro o valor, depois as terras próprias, e curingas só se preciso.
    private func bestSet(_ view: ContendaRules.Observation) -> [Int]? {
        let table = view.table, world = table.world
        func worth(_ cards: [Int]) -> Int {
            ContendaCards.value(cards, options: table.options, exchanges: table.exchanges) * 2
                + cards.count { $0 < world.count && table.owner[$0] == view.seat } * 3 - cards.count { $0 >= world.count } * 4
        }
        return ContendaCards.sets(in: view.hand, world: world).max { worth($0) < worth($1) }
    }
}
