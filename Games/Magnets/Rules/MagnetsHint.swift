import SuiteCore

/// O próximo passo justificado a partir das marcas atuais.
public struct MagnetsHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Uma marca que contradiz a solução e deve ser apagada.
        case mistake
        case deduction(MagnetsTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda alguma peça e nunca afasta da solução.
    public let move: MagnetsMove
    /// As fileiras a destacar: primeiro as linhas, depois as colunas.
    public var lines: [Int] = []
    /// O polo da conta a destacar, ou `nil` para as duas.
    public var pole: MagnetsPole?
    /// As casas a destacar.
    public var evidence: [Int] = []
    /// Explicação para o jogador. "Destacado" se refere a `lines` e `evidence`.
    public let explanation: String
}

extension MagnetsRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: MagnetsState) -> MagnetsHint? {
        let board = state.board
        guard !status(of: state).isFinished, let solution = MagnetsSolver.uniqueSolution(of: board) else { return nil }
        let analysis = MagnetsAnalysis(of: state)
        let wrong = state.marks.indices.filter { tile in
            state.marks[tile] != .empty && state.marks[tile] != solution[tile]
                && (state.marks[tile] != .charged || solution[tile] == .neutral)
        }
        // Primeiro o erro que o jogador vê; depois os que só a solução denuncia.
        if let tile = wrong.first(where: { board.tiles[$0].cells.contains(where: analysis.touching.contains) }) ?? wrong.first {
            let explanation = switch state.marks[tile] {
            case .neutral: "Esta peça não é neutra."
            case _ where solution[tile] == .neutral: "Esta peça não é um ímã."
            default: "Este ímã está virado ao contrário."
            }
            return MagnetsHint(reason: .mistake, move: MagnetsMove(.empty, on: tile), explanation: explanation)
        }

        var position = MagnetsPosition(MagnetsPosition.Structure(board), state.marks)
        guard let step = position.nextStep(upTo: .hard) else {
            return solution.indices.first { state.marks[$0] != solution[$0] }.map { tile in
                MagnetsHint(reason: .revealed, move: MagnetsMove(solution[tile], on: tile), explanation: "Na solução, esta peça fica assim.")
            }
        }
        var evidence = step.evidence, lines = step.lines, pole = step.pole
        // Com uma suposição só, mostra o que ela quebraria.
        if step.rejectedCount == 1 {
            switch step.absurdity {
            case .poles(let cells): evidence = cells
            case .tooMany(let line, let kind), .notEnough(let line, let kind): (lines, pole) = ([line], kind)
            case .line(let line): lines = [line]
            case .tile(let cell): evidence = board.tiles[board.tileOf[cell]].cells
            case nil: break
            }
        }
        return MagnetsHint(
            reason: .deduction(step.technique), move: MagnetsMove(changes: step.changes), lines: lines, pole: pole, evidence: evidence,
            explanation: explanation(of: step, on: state))
    }

    private static func name(_ line: Int, _ board: MagnetsBoard) -> String { line < board.size.rows ? "linha" : "coluna" }

    private static func explanation(of step: MagnetsStep, on state: MagnetsState) -> String {
        let board = state.board, change = step.changes[0], isSingle = step.changes.count == 1
        switch step.technique {
        case .onlyChoice:
            let reasons = [
                step.evidence.isEmpty ? nil : "encostaria em um polo igual",
                step.lines.isEmpty ? nil : "passaria da conta de uma fileira",
            ].compactMap { $0 }.joined(separator: " ou ")
            return change.mark == .neutral
                ? "Um ímã aqui, de um lado ou do outro, \(reasons). A peça é neutra."
                : "Aqui há um ímã, e do outro lado ele \(reasons). Só pode ser assim."
        case .allNeeded:
            let pole = step.pole!, name = name(step.lines[0], board)
            return isSingle ? "Esta \(name) ainda precisa de um \(pole.symbol), e só esta peça pode dar."
                : "Esta \(name) ainda precisa de polos \(pole.symbol), e só estas peças podem dar. Todas são ímãs."
        case .lineChoices:
            return "Experimente todas as formas de completar esta \(name(step.lines[0], board)). "
                + (isSingle ? "Em todas, esta peça \(change.mark == .charged ? "é um ímã." : "fica igual.")"
                    : "Em todas, estas peças \(step.changes.allSatisfy { $0.mark == .charged } ? "são ímãs." : "ficam iguais.")")
        case .refuted:
            let absurdity = switch step.absurdity {
            case .poles: "dois polos iguais acabariam encostados"
            case .tooMany(let line, let pole): "a \(name(line, board)) destacada teria \(pole.symbol) demais"
            case .notEnough(let line, let pole): "faltaria \(pole.symbol) na \(name(line, board)) destacada"
            case .line(let line): "não haveria como completar a \(name(line, board)) destacada"
            case .tile, nil: "um ímã não caberia de nenhum dos dois lados"
            }
            if step.rejectedCount > 1 {
                return change.mark == .neutral
                    ? "Experimente um ímã aqui, primeiro de um lado e depois do outro. Seguindo as consequências, os dois casos quebram uma regra. "
                        + "A peça é neutra."
                    : "Experimente esta peça neutra e, depois, o ímã do outro lado. Seguindo as consequências, os dois casos quebram uma regra. "
                        + "Só pode ser assim."
            }
            switch change.mark {
            case .charged:
                return "Suponha que esta peça é neutra. Seguindo as consequências, \(absurdity). Logo, aqui há um ímã, ainda sem saber o lado."
            case .neutral:
                return "Um ímã aqui só caberia de um lado. Suponha esse, siga as consequências, e \(absurdity). A peça é neutra."
            default:
                return "Suponha a outra possibilidade para esta peça. Seguindo as consequências, \(absurdity). Só pode ser assim."
            }
        }
    }
}
