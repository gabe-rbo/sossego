import SuiteCore

/// O que o caderno diz de uma carta e de quem pode tê-la.
public enum NoteMark: Int, Codable, Sendable {
    case none, no, yes
    /// Este lugar mostrou uma carta de uma pergunta que incluía esta.
    case maybe
}

extension CasaraoRules.State {
    /// As anotações que o caderno faz sozinho para o lugar 0, por carta (`Clue.rawValue`) e por lugar. A última coluna,
    /// `players`, é a resposta.
    ///
    /// Só usa o que quem está no lugar 0 viu, mesmo que a posição guarde mais do que isso.
    public func notes(_ mode: CasaraoOptions.Notebook) -> [[NoteMark]] {
        let view = redacted(for: 0)
        var marks = Array(repeating: Array(repeating: NoteMark.none, count: players + 1), count: Clue.count)
        func belongs(_ clue: Clue, to owner: Int) {
            for column in marks[clue.rawValue].indices { marks[clue.rawValue][column] = column == owner ? .yes : .no }
        }
        for clue in view.hand(of: 0) { belongs(clue, to: 0) }
        for card in 0..<Clue.count where marks[card][0] == .none { marks[card][0] = .no }
        guard mode != .blank else { return marks }
        if let solution = view.solution { for clue in solution.clues { belongs(clue, to: players) } }
        if mode == .deductions {
            let file = CaseFile(view, seat: 0)
            for clue in Clue.all {
                for owner in 0...players {
                    let isSure = owner == players ? file.isSolution(clue) : file.isOwned(clue, by: owner)
                    let isOpen = owner == players ? file.canBeSolution(clue) : file.canOwn(clue, owner)
                    marks[clue.rawValue][owner] = isSure ? .yes : isOpen ? .none : .no
                }
            }
        } else {
            for inquiry in view.inquiries {
                for seat in inquiry.passed(players: players) { for clue in inquiry.theory.clues { marks[clue.rawValue][seat] = .no } }
                if let seat = inquiry.answerer, seat != 0, let shown = inquiry.shown { belongs(shown, to: seat) }
            }
        }
        for inquiry in view.inquiries {
            guard let seat = inquiry.answerer, seat != 0, inquiry.shown == nil else { continue }
            // Se já se sabe o que ele tem, a resposta não diz mais nada.
            guard !inquiry.theory.clues.contains(where: { marks[$0.rawValue][seat] == .yes }) else { continue }
            for clue in inquiry.theory.clues where marks[clue.rawValue][seat] == .none { marks[clue.rawValue][seat] = .maybe }
        }
        return marks
    }
}
