import DominoRules
import SuiteCore
import SuiteUI

/// Como chamar cada lugar e cada lado. A pessoa é o lugar 0 e a mesa gira para a direita dela.
@MainActor
struct DominoNames {
    let table: DominoOptions.Table

    init(_ options: DominoOptions) { table = options.table }

    func seat(_ seat: Int) -> String {
        if seat == 0 { return "Você" }
        if let name = RoomNames.name(seat) { return name }
        if table == .duel { return "Computador" }
        return ["Você", "À direita", table == .solo ? "À frente" : "Parceiro", "À esquerda"][seat]
    }

    func turn(of seat: Int) -> String {
        if seat == 0 { return "Sua vez" }
        if let name = RoomNames.name(seat) { return "Vez de \(name)" }
        if table == .duel { return "Vez do computador" }
        return ["Sua vez", "Vez de quem está à direita", table == .solo ? "Vez de quem está à frente" : "Vez do parceiro", "Vez de quem está à esquerda"][seat]
    }

    /// Sujeito de uma frase.
    func subject(_ seat: Int) -> String {
        if seat == 0 { return "Você" }
        if let name = RoomNames.name(seat) { return name }
        if table == .duel { return "O computador" }
        return ["Você", "Quem está à direita", table == .solo ? "Quem está à frente" : "Seu parceiro", "Quem está à esquerda"][seat]
    }

    func team(_ team: Int) -> String {
        if table == .solo { return seat(team) }
        if table == .duel { return team == 0 ? "Você" : RoomNames.opponent ?? "Computador" }
        return team == 0 ? "Nós" : "Eles"
    }

    /// Cada um por si, os pontos dos outros ficam ao lado do nome deles.
    func scores(_ scores: [Int]) -> String {
        table == .solo ? "Você: \(points(scores[0]))" : "\(team(0)) \(scores[0]) × \(scores[1]) \(team(1))"
    }

    /// "Vocês marcam 2 pontos".
    func scoring(_ team: Int, _ count: Int) -> String {
        if table == .solo { return "\(subject(team)) marca \(points(count))" }
        if table == .duel { return team == 0 ? "Você marca \(points(count))" : "\(RoomNames.opponent ?? "O computador") marca \(points(count))" }
        return team == 0 ? "Vocês marcam \(points(count))" : "Eles marcam \(points(count))"
    }
}

func points(_ count: Int) -> String { count == 1 ? "1 ponto" : "\(count) pontos" }
func tileCount(_ count: Int) -> String { count == 1 ? "1 peça" : "\(count) peças" }

extension DominoTile {
    /// "6 e 4", "carroça de 5".
    var spokenName: String { isDouble ? "carroça de \(high)" : "\(high) e \(low)" }
}

extension DominoResult.Kind {
    var name: String {
        switch self {
        case .simple: "Batida simples"
        case .double: "Batida de carroça"
        case .bothEnds: "Lá e lô"
        case .crossed: "Cruzada"
        case .blocked: "Jogo trancado"
        }
    }
}

@MainActor
extension DominoState {
    /// O que o lugar fez na última vez dele, se foi passar ou comprar.
    func notice(of seat: Int) -> String? {
        guard let last = events.lastIndex(where: { $0.seat == seat }) else { return nil }
        var drawn = 0
        var index = last
        while index >= 0, events[index].seat == seat {
            switch events[index].action {
            case .passed: return "Passou"
            case .drew: drawn += 1
            // Depois de comprar e jogar, o aviso da compra continua.
            case .played:
                if index != last { return drawn > 0 ? "Comprou \(drawn)" : nil }
                if events[index].points > 0 { return "Marcou \(events[index].points)" }
            }
            index -= 1
        }
        return drawn > 0 ? "Comprou \(drawn)" : nil
    }

    /// Quem pôs a última peça e qual foi.
    var lastPlayed: (seat: Int, tile: DominoTile)? {
        for event in events.reversed() {
            if case .played(let tile, _) = event.action { return (event.seat, tile) }
        }
        return nil
    }

    /// O fim da rodada em uma frase.
    var summary: String {
        guard let result else { return "" }
        let names = DominoNames(options)
        let head = result.kind == .blocked ? result.kind.name
            : "\(names.subject(result.seat)) bateu: \(result.kind.name)"
        guard let team = result.team else { return "\(head) · empate, ninguém marca" }
        // O nome de quem bateu já está na frase.
        if options.table == .solo, result.kind != .blocked { return "\(head) · marca \(points(result.points))" }
        return "\(head) · \(names.scoring(team, result.points))"
    }
}
