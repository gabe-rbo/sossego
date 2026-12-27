import SuiteCore

/// O próximo passo justificado: um número, algumas anotações ou um engano a apagar.
public struct LatinHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Um número escrito não é o da solução.
        case mistake
        case deduction(LatinTechnique)
        /// As técnicas não bastam. Nunca acontece em enunciados feitos pelos geradores.
        case revealed
    }

    public let reason: Reason
    public let move: LatinMove
    /// As casas que mudam.
    public let targets: [Int]
    /// As casas da linha, da coluna ou do grupo que justificam.
    public var evidence: [Int] = []
    /// As pistas que justificam.
    public var clues: [Int] = []
    public var explanation: String

    /// O próximo passo a partir do que o jogador escreveu, com `solution` já provada como única.
    ///
    /// As anotações que não descartam o número certo são levadas a sério; as outras são ignoradas. Seguir as dicas
    /// uma após a outra sempre leva à solução. `clueName` descreve uma pista no meio de uma frase, como "a pista 3".
    public static func next(
        for entries: LatinEntries, in puzzle: LatinPuzzle, solution: [Int], clueName: (Int) -> String
    ) -> LatinHint? {
        let cells = solution.indices
        let wrong = cells.filter { entries.values[$0] != 0 && entries.values[$0] != solution[$0] }
        let conflicts = entries.conflicts
        // Primeiro o erro que o jogador vê; depois os que só a solução denuncia.
        if let cell = wrong.first(where: conflicts.contains) ?? wrong.first {
            return LatinHint(
                reason: .mistake, move: .erase(cell: cell), targets: [cell],
                explanation: "O \(entries.values[cell]) desta casa não leva à solução.")
        }

        var position = LatinPosition(LatinPosition.Structure(puzzle))
        for cell in cells where entries.values[cell] != 0 { position.place(entries.values[cell], at: cell) }
        for cell in cells where entries.values[cell] == 0 && entries.notes[cell].contains(DigitSet(solution[cell])) {
            position.restrict(cell, to: entries.notes[cell])
        }
        guard let step = position.nextStep(upTo: .hard) else {
            return cells.first { entries.values[$0] == 0 }.map { cell in
                LatinHint(
                    reason: .revealed, move: .place(cell: cell, digit: solution[cell]), targets: [cell],
                    explanation: "Na solução, esta casa tem o \(solution[cell]).")
            }
        }

        let move: LatinMove = step.placement.map { .place(cell: $0.cell, digit: $0.digit) }
            ?? .setNotes(step.changes.map { .init(cell: $0.cell, digits: $0.digits) })
        var hint = LatinHint(
            reason: .deduction(step.technique), move: move, targets: step.changes.map(\.cell),
            explanation: explanation(of: step, side: puzzle.side, clueName))
        let lines = LatinPuzzle.lines(side: puzzle.side)
        hint.clues = [step.clue].compactMap(\.self)
        hint.evidence = step.technique == .sharedNumbers ? step.holders : step.line.map { lines[$0] } ?? []
        switch step.absurdity {
        case .cell(let cell): hint.evidence = [cell]
        case .line(let line, _): hint.evidence = lines[line]
        case .clue(let clue): hint.clues = [clue]
        case nil: break
        }
        if let clue = hint.clues.first { hint.evidence = puzzle.clues[clue].cells }
        return hint
    }

    private static func explanation(of step: LatinStep, side: Int, _ clueName: (Int) -> String) -> String {
        func name(line: Int) -> String { line < side ? "linha" : "coluna" }
        let clue = step.clue.map(clueName) ?? ""
        let digit = step.changes[0].digits.single ?? 0
        switch step.technique {
        case .lastNumber:
            return "Só o \(digit) cabe nesta casa. Os outros já estão na linha ou na coluna, ou foram descartados."
        case .onlyPlace:
            return "Nesta \(name(line: step.line!)), o \(digit) só cabe aqui."
        case .clueForces:
            return "Em todas as formas de cumprir \(clue), esta casa tem o \(digit)."
        case .clueNarrows:
            return step.changes.count == 1
                ? "Para cumprir \(clue), a casa marcada só pode ter \(list(step.changes[0].digits.digits, "ou")). A dica anota isso."
                : "Para cumprir \(clue), as casas marcadas só podem ter alguns números. A dica os anota."
        case .sharedNumbers:
            return "\(step.holders.count) casas desta \(name(line: step.line!)) dividem só \(step.holders.count) números. "
                + "As casas marcadas não podem ter nenhum deles."
        case .refuted:
            let absurdity = switch step.absurdity {
            case .line(let line, let digit): "o \(digit) não teria lugar na \(name(line: line)) destacada"
            case .clue(let index): "não daria para cumprir \(clueName(index))"
            case .cell, nil: "a casa destacada ficaria sem nenhum número"
            }
            return "Suponha o \(step.supposed!) aqui. Seguindo as consequências, \(absurdity). "
                + "A dica anota o que sobra."
        }
    }

    private static func list(_ digits: [Int], _ word: String) -> String {
        digits.count < 2 ? digits.map(String.init).joined()
            : digits.dropLast().map(String.init).joined(separator: ", ") + " \(word) \(digits.last!)"
    }
}
