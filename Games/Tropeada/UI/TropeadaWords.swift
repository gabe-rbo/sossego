import SuiteUI
import TropeadaRules

/// Os lugares 1 a 3 são do computador ou, em uma sala, de quem entrou.
@MainActor var tropeadaSeats: [String] { RoomNames.atTable(["Você", "Bento", "Rita", "Tião"]) }

@MainActor
enum TropeadaWords {
    static func towns(_ from: Int, _ to: Int) -> String {
        "\(TropeadaMap.towns[from].name) – \(TropeadaMap.towns[to].name)"
    }

    static func trail(_ index: Int) -> String { towns(TropeadaMap.trails[index].from, TropeadaMap.trails[index].to) }

    static func order(_ index: Int) -> String { towns(TropeadaMap.orders[index].from, TropeadaMap.orders[index].to) }

    static func count(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }

    static func facts(_ index: Int) -> String {
        let trail = TropeadaMap.trails[index]
        let cargo = trail.cargo.map { TropeadaMap.cargoNames[$0] } ?? "qualquer carga"
        return "\(cargo), \(count(trail.length, "mula", "mulas")), "
            + count(TropeadaMap.trailPoints[trail.length], "ponto", "pontos")
    }

    /// Com 4 tropeiros a dupla só se fecha para quem já abriu a outra.
    static func isClosed(_ index: Int, _ table: TropeadaTable) -> Bool {
        guard table.owners[index] == nil, let twin = TropeadaMap.trails[index].twin,
              let owner = table.owners[twin] else { return false }
        return table.players.count < 4 || owner == 0
    }

    /// Em que pé está a trilha para quem joga, e o que falta.
    static func status(_ index: Int, _ table: TropeadaTable) -> String {
        if let owner = table.owners[index] { return owner == 0 ? "É sua." : "É de \(tropeadaSeats[owner])." }
        if isClosed(index, table) {
            return table.players.count < 4 ? "Fechada: a outra trilha do par já foi aberta."
                : "Fechada: você já abriu a outra do par."
        }
        if table.isOver { return "Ficou livre." }
        if case .choosing = table.phase, table.turn == 0 { return "Primeiro escolha as encomendas." }
        let trail = TropeadaMap.trails[index], me = table.players[0]
        if trail.length > me.mules { return "Faltam mulas: você só tem \(me.mules)." }
        let hand = me.hand ?? Load()
        let best = (0..<Load.cargos).filter { trail.cargo == nil || trail.cargo == $0 }.map { hand[$0] }.max() ?? 0
        let missing = trail.length - best - hand[Load.lead]
        if missing > 0 {
            let what = trail.cargo.map { "de \(TropeadaMap.cargoNames[$0])" } ?? (missing == 1 ? "igual" : "iguais")
            return "\(missing == 1 ? "Falta 1 carta" : "Faltam \(missing) cartas") \(what) (ou madrinha)."
        }
        if table.turn != 0 { return "Você tem as cartas; espere a vez." }
        if table.phase == .secondDraw { return "Falta a segunda carta; abrir fica para a próxima vez." }
        return "Dá para abrir."
    }

    /// O que um tropeiro fez, para contar na mesa.
    static func deed(_ played: TropeadaState.Played) -> String {
        switch played.deed {
        case .drew(let cards):
            let open = cards.compactMap { $0 }.map(TropeadaArt.name), blind = cards.count - open.count
            if open.isEmpty { return blind == 1 ? "tirou uma do monte" : "tirou duas do monte" }
            return "pegou " + open.joined(separator: " e ") + (blind > 0 ? " e uma do monte" : "")
        case .opened(let trail, _): return "abriu \(self.trail(trail))"
        case .kept(let n): return "ficou com \(count(n, "encomenda", "encomendas"))"
        case .passed: return "passou"
        }
    }

    /// Aviso da última volta, ou `nil` antes dela.
    static func lastRound(_ table: TropeadaTable) -> String? {
        guard !table.isOver, let left = table.turnsLeft else { return nil }
        if table.turn == 0 { return "Esta é a sua última vez." }
        let wait = table.players.count - table.turn
        return wait < left ? "Você ainda joga uma vez." : "Você já jogou a sua última."
    }
}
