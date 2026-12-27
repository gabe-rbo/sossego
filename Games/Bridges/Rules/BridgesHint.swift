import SuiteCore

/// O próximo passo justificado a partir das pontes atuais.
public struct BridgesHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Há pontes demais, ou um × onde passa uma ponte.
        case mistake
        case deduction(BridgesTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda alguma ligação e nunca afasta da solução.
    public let move: BridgesMove
    /// Ilhas a destacar como justificativa.
    public let islands: [GridPoint]
    /// Ligações, como índices em `BridgesBoard.links`, em que se provou caber no máximo uma ponte. O jogador não
    /// tem como anotar isso, então a dica mostra as que o raciocínio usa.
    public let limited: [Int]
    /// Explicação para o jogador. "Destacado" se refere a `islands`, e "tracejada", a `limited`.
    public let explanation: String
}

extension BridgesRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: BridgesState) -> BridgesHint? {
        guard !status(of: state).isFinished,
              case .unique(let solution) = BridgesSolver.solutions(of: state.board)
        else { return nil }
        return mistake(in: state, solution) ?? deduction(from: state) ?? revealed(in: state, solution)
    }

    private static func mistake(in state: BridgesState, _ solution: [Int]) -> BridgesHint? {
        for (link, mark) in state.marks.enumerated() {
            let isWrong = mark == .blocked ? solution[link] > 0 : mark.bridges > solution[link]
            guard isWrong else { continue }
            let explanation = switch (mark, solution[link]) {
            case (.blocked, _): "Por aqui passa alguma ponte. O × está errado."
            case (_, 0): "Por aqui não passa nenhuma ponte."
            default: "Aqui vai uma ponte só."
            }
            return BridgesHint(
                reason: .mistake, move: BridgesMove(mark == .blocked ? .empty : BridgesMark(bridges: solution[link]), at: link),
                islands: [], limited: [], explanation: explanation)
        }
        return nil
    }

    private static func revealed(in state: BridgesState, _ solution: [Int]) -> BridgesHint? {
        solution.indices.first { solution[$0] > state.marks[$0].bridges }.map { link in
            BridgesHint(
                reason: .revealed, move: BridgesMove(BridgesMark(bridges: solution[link]), at: link), islands: [], limited: [],
                explanation: "Na solução, esta ligação fica assim.")
        }
    }

    /// Raciocina até a primeira conclusão que o jogador possa marcar no tabuleiro: uma ponte certa ou um ×.
    ///
    /// Os limites tirados da conta de uma ilha se veem no próprio tabuleiro. Os que vêm de um argumento mais longo
    /// ficam guardados em `limited`, para a explicação citá-los se forem usados.
    private static func deduction(from state: BridgesState) -> BridgesHint? {
        var position = BridgesPosition(state)
        var limited: [(link: Int, technique: BridgesTechnique)] = []
        while let step = position.nextStep(upTo: .hard) {
            let changes = step.limits.compactMap { link, range -> BridgesMove.Change? in
                if range.lowerBound > state.marks[link].bridges {
                    return .init(link: link, mark: BridgesMark(bridges: range.lowerBound))
                }
                // Um × só vale a pena se o motivo não está à vista.
                return range.upperBound == 0 && step.technique.difficulty > .easy ? .init(link: link, mark: .blocked) : nil
            }
            if !changes.isEmpty {
                let used = limited.filter { limit in
                    switch step.technique {
                    // Uma suposição, aqui ou em um dos limites, pode ter usado qualquer um deles.
                    case .refuted: true
                    case .islandNeeds:
                        position.constraints.links[step.evidence[0]].contains(limit.link)
                            || limited.contains { other in
                                other.technique == .refuted
                                    && position.constraints.links[step.evidence[0]].contains(other.link)
                            }
                    default: false
                    }
                }
                return BridgesHint(
                    reason: .deduction(step.technique), move: BridgesMove(changes: changes),
                    islands: step.evidence.map { position.constraints.islands[$0] }, limited: used.map(\.link),
                    explanation: explanation(of: step, changes, position) + explanation(of: used.map(\.technique)))
            }
            if step.technique.difficulty > .easy { limited += step.limits.map { ($0.link, step.technique) } }
            position.apply(step)
        }
        return nil
    }

    private static func explanation(
        of step: BridgesStep, _ changes: [BridgesMove.Change], _ position: BridgesPosition
    ) -> String {
        let island = step.evidence[0]
        let number = position.constraints.counts[island]
        switch step.technique {
        case .islandNeeds:
            let links = position.constraints.links[island]
            let room = links.filter { position.high[$0] > 0 }
            // Descontos que vêm do que as vizinhas ainda aceitam.
            let note = room.contains { position.high[$0] < mostBridges } ? ", contando o que cada vizinha aceita" : ""
            if room.count == 1 { return "O \(number) destacado só pode se ligar por aqui." }
            if links.reduce(0, { $0 + position.high[$1] }) == number {
                return "O \(number) destacado precisa de todas as pontes que cabem em volta dele\(note)."
            }
            let place = changes.count == 1 ? "nesta" : "em cada uma destas"
            return "As outras ligações não bastam para o \(number) destacado\(note). Falta ponte \(place)."
        case .islandLimits:
            return "O \(number) destacado não aceita mais pontes."
        case .onlyExit:
            return step.evidence.count == 1
                ? "A ilha destacada só pode se ligar às outras por aqui."
                : "O grupo de ilhas destacado só pode se ligar às outras por aqui."
        case .wouldIsolate:
            return "Uma ponte aqui completaria as ilhas destacadas e as deixaria isoladas das outras."
        case .refuted:
            let absurdity = switch step.evidence.count {
            case 1: "o \(number) destacado não poderia ser cumprido"
            default: "as ilhas destacadas ficariam isoladas"
            }
            let (assumption, conclusion) = switch (changes[0].mark, position.low[changes[0].link]) {
            case (.blocked, _): ("Suponha uma ponte aqui", "não passa nenhuma")
            case (_, 0): ("Suponha que aqui não passe ponte", "passa ao menos uma")
            default: ("Suponha que aqui vá uma ponte só", "são duas")
            }
            return "\(assumption). Seguindo as consequências, \(absurdity). Logo, \(conclusion)."
        }
    }

    private static func explanation(of limits: [BridgesTechnique]) -> String {
        guard !limits.isEmpty else { return "" }
        let place = limits.count == 1 ? "Na ligação tracejada" : "Em cada ligação tracejada"
        let reason = Set(limits) == [.wouldIsolate] ? "isolariam um grupo de ilhas" : "levariam a um absurdo"
        return " \(place) cabe no máximo uma ponte, porque duas \(reason)."
    }
}
