import SuiteCore
import VeredasRules

/// Nomes dos lugares. Contra o computador, os outros têm nome de fruta.
struct VeredasNames {
    let options: VeredasOptions

    func name(_ player: Int) -> String {
        guard options.opponent.level != nil else { return "Jogador \(player + 1)" }
        return ["Você", "Caju", "Umbu", "Pequi", "Jatobá"][player]
    }

    func isHuman(_ player: Int) -> Bool { player == 0 || options.opponent.level == nil }

    func list(_ players: [Int]) -> String {
        players.map(name).formatted(.list(type: .and).locale(.init(identifier: "pt_BR")))
    }
}

extension Landmark {
    var name: String {
        switch self {
        case .trail: "Trilha"
        case .forest: "Mata"
        case .lookout: "Mirante"
        case .meadow: "Campo"
        }
    }

    var symbol: String {
        switch self {
        case .trail: "point.topleft.down.to.point.bottomright.curvepath"
        case .forest: "tree.fill"
        case .lookout: "binoculars.fill"
        case .meadow: "leaf.fill"
        }
    }
}

extension VeredasRules.State {
    /// O que a última jogada pontuou.
    var news: String? {
        guard !table.events.isEmpty, current != nil else { return nil }
        let names = VeredasNames(options: options)
        return table.events.map { event in
            let who = names.list(event.winners)
            return "\(who): \(event.landmark.name.lowercased()), \(points(event.points))"
        }.joined(separator: "\n")
    }
}

func points(_ count: Int) -> String { count == 1 ? "1 ponto" : "\(count) pontos" }
