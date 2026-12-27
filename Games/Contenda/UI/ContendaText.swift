import ContendaRules
import SuiteCore
import SuiteUI

/// Nomes e frases.
@MainActor
enum ContendaText {
    static var names: [String] { RoomNames.atTable(["Você", "Quitéria", "Anselmo", "Leocádia", "Tibúrcio", "Filó"]) }

    /// -1 é uma terra sem dono.
    static func name(_ seat: Int) -> String { seat < 0 ? "ninguém" : names[seat] }
    static func troops(_ count: Int) -> String { quantity(count, "tropa", "tropas") }
    static func lands(_ count: Int) -> String { quantity(count, "terra", "terras") }

    static func list(_ words: [String]) -> String { words.formatted(.list(type: .and).locale(.init(identifier: "pt_BR"))) }

    static func goal(_ goal: Goal, _ table: ContendaTable) -> String {
        let regions = table.world.regions
        switch goal {
        case .last: return "Eliminar todos os outros"
        case .lands(let count): return "Ter \(count) terras"
        case .garrisons(let count): return "Ter \(count) terras com 2 tropas ou mais em cada"
        case .regions(let wanted, let plusOne):
            return "Ter inteiras " + list(wanted.map { regions[$0].name } + (plusOne ? ["mais uma região"] : []))
        case .eliminate(let seat): return seat == 0 ? "Eliminar você" : "Eliminar \(name(seat))"
        case .hidden: return "Objetivo secreto"
        }
    }

    /// Quanto falta para o objetivo de um lugar.
    static func progress(_ goal: Goal, _ table: ContendaTable, seat: Int) -> String {
        func missing(_ region: Int) -> Int { table.world.regions[region].territories.count { table.owner[$0] != seat } }
        switch goal {
        case .last: return "restam \(table.seats.count { $0 != seat && table.isAlive[$0] })"
        case .lands(let count): return "\(table.lands(seat)) de \(count)"
        case .garrisons(let count): return "\(table.owner.indices.count { table.owner[$0] == seat && table.troops[$0] >= 2 }) de \(count)"
        case .regions(let wanted, let plusOne):
            var left = wanted.map(missing).reduce(0, +)
            if plusOne { left += table.world.regions.indices.filter { !wanted.contains($0) }.map(missing).min() ?? 0 }
            return left == 1 ? "falta 1 terra" : "faltam \(left) terras"
        case .eliminate(let target): return table.isAlive[target] ? "restam \(lands(table.lands(target)))" : "feito"
        case .hidden: return ""
        }
    }

    static func region(_ region: Region) -> String { "\(region.name), +\(region.bonus)" }

    /// Uma linha do que aconteceu.
    static func line(_ event: News, _ table: ContendaTable) -> String {
        let places = table.world.names
        switch event {
        case .began(let seat, let count): return "\(name(seat)) \(seat == 0 ? "recebeu" : "recebeu") \(troops(count))."
        case .placed(let seat, let place, let count): return "\(name(seat)) pôs \(troops(count)) em \(places[place])."
        case .exchanged(let seat, let count): return "\(name(seat)) trocou cartas por \(troops(count))."
        case .fought(let battle):
            let who = name(battle.attacker), of = battle.defender < 0 ? "" : battle.defender == 0 ? ", sua" : ", de \(name(battle.defender))"
            let losses = "Perdas: \(battle.attackLosses) no ataque, \(battle.defenseLosses) na defesa."
            return battle.isConquest ? "\(who) tomou \(places[battle.to])\(of). \(losses)" : "\(who) atacou \(places[battle.to])\(of), sem conquistar. \(losses)"
        case .eliminated(let seat, let by): return seat == 0 ? "\(name(by)) eliminou você." : "\(name(by)) eliminou \(name(seat))."
        case .moved(let seat, let from, let to, let count): return "\(name(seat)) levou \(troops(count)) de \(places[from]) para \(places[to])."
        case .drew(let seat): return "\(name(seat)) ganhou uma carta."
        case .won(let seat): return "\(name(seat)) venceu."
        }
    }
}
