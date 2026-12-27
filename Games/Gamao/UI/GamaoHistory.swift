import GamaoRules
import SuiteCore

/// Uma linha das jogadas recentes: a vez de um lado.
struct GamaoTurnRecord: Identifiable {
    let id: Int
    let player: GamaoPlayer
    var dice: [Int] = []
    var moves: [String] = []

    var text: String {
        let rolled = dice.isEmpty ? "" : "\(dice.map(String.init).joined(separator: "-")):  "
        return rolled + (moves.isEmpty ? (dice.isEmpty ? "" : "…") : moves.joined(separator: "  "))
    }
}

/// As jogadas do jogo atual. Cada atualização só lê o que há de novo.
struct GamaoHistory {
    private(set) var turns: [GamaoTurnRecord] = []
    private var state: GamaoState?
    private var cursor = 0
    /// A última linha ainda recebe jogadas.
    private var isOpen = false

    /// As casas usam os números desenhados, os das claras.
    mutating func update(_ match: Match<GamaoRules>) {
        // Desfazer e recomeçar voltam atrás: refaz do início.
        if state == nil || match.cursor < cursor { self = GamaoHistory(starting: match.initialState) }
        guard var state else { return }
        var list = turns
        var isOpen = isOpen

        func add(_ player: GamaoPlayer, _ body: (inout GamaoTurnRecord) -> Void) {
            if !isOpen || list.last?.player != player {
                list.append(GamaoTurnRecord(id: list.count, player: player))
                isOpen = true
            }
            body(&list[list.count - 1])
        }

        func name(_ own: Int, _ player: GamaoPlayer) -> String {
            switch GamaoPlace(own: own, of: player) {
            case .point(let point): "\(point)"
            case .bar: "barra"
            case .off: "fora"
            }
        }

        // As posições vêm da partida: em uma sala, os dados saem no Mac que a abriu.
        for index in cursor..<match.cursor {
            let entry = match.entries[index], next = match.state(after: index + 1)
            switch entry.move {
            case .roll: add(state.turn) { $0.dice = next.dice }
            case .step(let step):
                let hit = next.trace.last?.isHit == true ? "*" : ""
                add(state.turn) { $0.moves.append("\(name(step.from, state.turn))/\(name(step.to, state.turn))\(hit)") }
            case .endTurn:
                if list.last?.player == state.turn, list.last?.moves.isEmpty == true {
                    list[list.count - 1].moves = ["sem jogada"]
                }
                isOpen = false
            case .double:
                add(state.turn) { $0.moves.append("dobra para \(state.cube * 2)") }
                isOpen = false
            case .accept:
                add(state.turn.opposite) { $0.moves.append("aceita") }
                isOpen = false
            case .decline:
                add(state.turn.opposite) { $0.moves.append("desiste") }
                isOpen = false
            case .nextGame:
                list.removeAll()
                isOpen = false
                add(next.turn) { $0.dice = next.dice }
            }
            state = next
        }
        (turns, self.state, cursor, self.isOpen) = (list, state, match.cursor, isOpen)
    }
}

extension GamaoHistory {
    private init(starting state: GamaoState) {
        self.state = state
        // Os dados de abertura já estão na mesa.
        if !state.dice.isEmpty {
            turns = [GamaoTurnRecord(id: 0, player: state.turn, dice: state.dice)]
            isOpen = true
        }
    }
}
