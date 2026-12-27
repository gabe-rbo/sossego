import SuiteCore

/// O próximo número justificado, ou um engano a apagar.
public struct SudokuHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Um número escrito não é o da solução.
        case mistake
        /// A técnica mais difícil necessária para chegar a este número.
        case deduction(SudokuTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Escreve o número certo ou apaga o errado.
    public let move: SudokuMove
    /// As casas que formam o argumento, para destacar.
    public let evidence: [Int]
    public let explanation: String
    /// O raciocínio inteiro, na ordem: cada eliminação necessária e, por último, o número. Vazio nos enganos.
    public var steps: [SudokuStep] = []

    public var target: Int {
        switch move {
        case .place(let cell, _), .erase(let cell), .toggleNote(let cell, _): cell
        case .fillNotes: 0
        }
    }
}

extension SudokuRules {
    /// Devolve `nil` se a partida está resolvida ou se o enunciado não tem solução única comprovada.
    /// Seguir as dicas uma após a outra sempre leva à solução. As anotações do jogador não entram.
    public static func hint(for state: SudokuState) -> SudokuHint? {
        let grid = state.grid
        guard !state.isSolved,
              case .unique(let solution) = SudokuSearch.solutions(grid: grid, values: state.givens)
        else { return nil }

        let wrong = state.values.indices.filter { state.values[$0] != 0 && state.values[$0] != solution[$0] }
        // Primeiro o erro que o jogador vê, em vermelho; depois os que só a solução denuncia.
        if let i = wrong.first(where: state.conflicts.contains) ?? wrong.first {
            return SudokuHint(
                reason: .mistake, move: .erase(cell: i), evidence: [i],
                explanation: "O \(state.values[i]) nesta casa não leva à solução. Apague-o.")
        }

        if let chain = chain(from: SudokuCandidates(grid: grid, values: state.values)),
           let final = chain.last, let (cell, digit) = final.placement {
            let key = chain.dropLast().max { $0.technique < $1.technique }
            var text = ""
            if let key {
                text = describe(key, grid: grid) + " "
                // O padrão pode depender das outras eliminações: o texto não deve dar a entender que não.
                if chain.count > 2 { text = "Junto com outras eliminações: " + text }
            }
            text += describe(final, grid: grid, after: key != nil)
            return SudokuHint(
                reason: .deduction(key?.technique ?? final.technique), move: .place(cell: cell, digit: digit),
                evidence: key.map { $0.pattern } ?? [cell], explanation: text, steps: chain)
        }
        return state.values.indices.first { state.values[$0] == 0 }.map { i in
            SudokuHint(
                reason: .revealed, move: .place(cell: i, digit: solution[i]), evidence: [i],
                explanation: "Na solução, aqui vai o \(solution[i]).")
        }
    }

    /// Os passos até o primeiro número, sem os que não fazem falta para chegar a ele.
    static func chain(from start: SudokuCandidates) -> [SudokuStep]? {
        var candidates = start
        var steps: [SudokuStep] = []
        while let step = candidates.nextStep(upTo: .hard) {
            candidates.apply(step)
            steps.append(step)
            if step.placement != nil { break }
        }
        guard steps.last?.placement != nil else { return nil }

        // Tira, do último para o primeiro, cada eliminação sem a qual os outros padrões continuam de pé e o
        // número continua forçado.
        var index = steps.count - 2
        while index >= 0 {
            var shorter = steps
            shorter.remove(at: index)
            if stands(shorter, from: start) { steps = shorter }
            index -= 1
        }
        return steps
    }

    private static func stands(_ steps: [SudokuStep], from start: SudokuCandidates) -> Bool {
        var candidates = start
        for step in steps {
            guard candidates.supports(step) else { return false }
            candidates.apply(step)
        }
        return true
    }

    // MARK: Textos

    private static func name(_ kind: SudokuHouse.Kind) -> String {
        switch kind {
        case .row(let i): "linha \(i + 1)"
        case .column(let i): "coluna \(i + 1)"
        case .box(let i): "bloco \(i + 1)"
        case .diagonal(let i): i == 0 ? "diagonal que desce" : "diagonal que sobe"
        }
    }

    /// "na linha 2", "no bloco 5".
    private static func inside(_ kind: SudokuHouse.Kind) -> String {
        if case .box = kind { return "no \(name(kind))" }
        return "na \(name(kind))"
    }

    /// "a linha 2", "o bloco 5".
    private static func article(_ kind: SudokuHouse.Kind) -> String {
        if case .box = kind { return "o \(name(kind))" }
        return "a \(name(kind))"
    }

    private static func list(_ items: [String]) -> String {
        guard let last = items.last, items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " e " + last
    }

    private static func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    private static func describe(_ step: SudokuStep, grid: SudokuGrid, after: Bool = false) -> String {
        let digits = list(step.digits.digits.map(String.init))
        let kinds = step.houses.map { grid.houses[$0].kind }
        switch step.technique {
        case .hiddenSingleInBox, .hiddenSingle:
            let place = after ? "Com isso, \(inside(kinds[0]))" : capitalized(inside(kinds[0]))
            return "\(place), o \(digits) só cabe nesta casa."
        case .nakedSingle:
            return after
                ? "Com isso, nesta casa só sobra o \(digits)."
                : "Nesta casa só cabe o \(digits): os outros números já estão nas casas que ela vê."
        case .lockedCandidate:
            return "\(capitalized(inside(kinds[0]))), o \(digits) só pode ficar onde ela cruza \(article(kinds[1])). Então ele sai do resto d\(article(kinds[1]))."
                .replacingOccurrences(of: "onde ela cruza", with: isBox(kinds[0]) ? "onde ele cruza" : "onde ela cruza")
        case .nakedPair, .nakedTriple:
            return "\(capitalized(inside(kinds[0]))), as casas destacadas só aceitam \(digits). Esses números saem das outras casas."
        case .hiddenPair, .hiddenTriple:
            return "\(capitalized(inside(kinds[0]))), os números \(digits) só cabem nas casas destacadas. Então elas não recebem outros."
        case .xWing, .swordfish:
            let size = step.technique == .xWing ? 2 : 3
            return "O \(digits) forma um padrão nas casas destacadas das \(lines(kinds.prefix(size))). Ele sai do resto das \(lines(kinds.suffix(size)))."
        case .xyWing:
            return "Nas três casas destacadas, uma das duas pontas terá de ser \(digits). Então o \(digits) sai de quem vê as duas."
        }
    }

    /// "linhas 2 e 7" ou "colunas 3 e 9".
    private static func lines(_ kinds: ArraySlice<SudokuHouse.Kind>) -> String {
        let numbers = kinds.compactMap { kind -> String? in
            switch kind {
            case .row(let i), .column(let i): "\(i + 1)"
            default: nil
            }
        }
        let word = if case .row = kinds.first { "linhas" } else { "colunas" }
        return "\(word) \(list(numbers))"
    }

    private static func isBox(_ kind: SudokuHouse.Kind) -> Bool {
        if case .box = kind { true } else { false }
    }
}
