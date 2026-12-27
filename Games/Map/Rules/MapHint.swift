import SuiteCore

/// O próximo passo justificado: uma cor, algumas anotações ou um engano a apagar.
public struct MapHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Uma cor pintada não é a da solução.
        case mistake
        case deduction(MapTechnique)
        /// As técnicas não bastam. Nunca acontece em mapas criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    public let move: MapMove
    /// As regiões que mudam.
    public let targets: [Int]
    /// As regiões que justificam.
    public var evidence: [Int] = []
    public let explanation: String
}

extension MapColor {
    /// Para o meio de uma frase.
    public var name: String {
        switch self {
        case .first: "terracota"
        case .second: "amarelo"
        case .third: "verde"
        case .fourth: "azul"
        }
    }
}

extension MapRules {
    /// Devolve `nil` se a partida está resolvida ou se o mapa não tem solução única comprovada.
    ///
    /// As anotações que não descartam a cor certa são levadas a sério; as outras são ignoradas. Seguir as dicas uma
    /// após a outra sempre leva à solução.
    public static func hint(for state: MapState) -> MapHint? {
        guard !state.isSolved, case .unique(let solution) = MapSolver.solutions(of: state.board) else { return nil }
        let regions = solution.indices
        let wrong = regions.filter { state.colors[$0] != nil && state.colors[$0] != solution[$0] }
        let clashes = state.clashes
        // Primeiro o erro que o jogador vê; depois os que só a solução denuncia.
        if let region = wrong.first(where: clashes.contains) ?? wrong.first {
            return MapHint(
                reason: .mistake, move: .erase(region: region), targets: [region],
                explanation: "O \(state.colors[region]!.name) desta região não leva à solução.")
        }

        var position = MapPosition(state.board)
        for region in regions { if let color = state.colors[region] { position.paint(color, at: region) } }
        for region in regions where state.colors[region] == nil && state.notes[region].contains(MapColors(solution[region])) {
            position.restrict(region, to: state.notes[region])
        }
        guard let step = position.nextStep(upTo: .hard) else {
            return regions.first { state.colors[$0] == nil }.map { region in
                MapHint(
                    reason: .revealed, move: .paint(region: region, color: solution[region]), targets: [region],
                    explanation: "Na solução, esta região tem o \(solution[region].name).")
            }
        }
        let first = step.changes[0]
        let move: MapMove = step.technique == .lastColor
            ? .paint(region: first.region, color: first.colors.single!) : .setNotes(step.changes)
        return MapHint(
            reason: .deduction(step.technique), move: move, targets: step.changes.map(\.region), evidence: step.evidence,
            explanation: explanation(of: step, position))
    }

    private static func explanation(of step: MapDeduction, _ position: MapPosition) -> String {
        let first = step.changes[0]
        switch step.technique {
        case .lastColor:
            let color = first.colors.single!
            let around = Set(position.neighbors[first.region].compactMap { position.colors[$0] })
            return "Só o \(color.name) cabe nesta região. "
                + (around.count == 3 ? "As vizinhas já têm as outras três cores." : "As outras cores estão nas vizinhas ou já foram descartadas.")
        case .sharedColors:
            let union = step.evidence.reduce(into: MapColors()) { $0.formUnion(position.candidates[$1]) }
            let names = union.colors.map(\.name)
            return "As \(names.count == 2 ? "duas" : "três") regiões tracejadas são vizinhas entre si e dividem só "
                + names.dropLast().joined(separator: ", ") + " e \(names.last!). Quem encosta em todas elas não pode ter essas cores. "
                + "A dica anota o que sobra."
        case .refuted:
            return "Suponha o \(step.supposed!.name) aqui. Seguindo as consequências, "
                + (step.evidence == [first.region] ? "esta mesma região" : "a região tracejada")
                + " ficaria sem nenhuma cor. A dica anota o que sobra."
        }
    }
}
