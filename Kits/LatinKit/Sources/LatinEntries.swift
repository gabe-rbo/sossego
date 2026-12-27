/// O que o jogador escreveu em um quadrado latino: números e anotações.
public struct LatinEntries: Codable, Equatable, Sendable {
    public let side: Int
    /// Linha por linha, com os números impressos. 0 é casa vazia.
    public private(set) var values: [Int]
    public private(set) var notes: [DigitSet]

    public init(side: Int, givens: [Int]) {
        precondition(givens.count == side * side)
        self.side = side
        values = givens
        notes = Array(repeating: [], count: givens.count)
    }

    /// Para montar posições e para conferir arquivos: `nil` se algo não combina com o enunciado.
    public init?(side: Int, givens: [Int], values: [Int], notes: [DigitSet]? = nil) {
        let notes = notes ?? Array(repeating: [], count: values.count)
        guard givens.count == side * side, values.count == givens.count, notes.count == givens.count,
              values.allSatisfy({ (0...side).contains($0) }),
              notes.allSatisfy(DigitSet.all(side).isSuperset),
              zip(values, notes).allSatisfy({ $0 == 0 || $1.isEmpty }),
              zip(givens, values).allSatisfy({ $0 == 0 || $0 == $1 })
        else { return nil }
        self.side = side
        self.values = values
        self.notes = notes
    }

    /// Os números que ainda não aparecem na linha nem na coluna da casa.
    public func candidates(at cell: Int) -> DigitSet {
        LatinPuzzle.peers(of: cell, side: side).reduce(into: .all(side)) { digits, peer in
            if values[peer] != 0 { digits.remove(DigitSet(values[peer])) }
        }
    }

    /// Casas cujo número se repete na mesma linha ou coluna.
    public var conflicts: Set<Int> {
        Set(values.indices.filter { cell in
            values[cell] != 0 && LatinPuzzle.peers(of: cell, side: side).contains { values[$0] == values[cell] }
        })
    }

    public var isFull: Bool { !values.contains(0) }

    /// Quantas vezes cada número ainda pode entrar, na ordem de 1 a `side`.
    public var remaining: [Int] { (1...side).map { digit in max(0, side - values.count { $0 == digit }) } }

    /// Recusa gestos que não mudam nada e mudanças nas casas impressas. Números em conflito são aceitos.
    public func applying(_ move: LatinMove, givens: [Int]) -> LatinEntries? {
        func isEditable(_ cell: Int) -> Bool { values.indices.contains(cell) && givens[cell] == 0 }
        var next = self
        switch move {
        case .place(let cell, let digit):
            guard isEditable(cell), (1...side).contains(digit) else { return nil }
            next.values[cell] = digit
            next.notes[cell] = []
            let peers = LatinPuzzle.peers(of: cell, side: side)
            // Um número que não bate com nada apaga a própria anotação das vizinhas.
            if peers.allSatisfy({ values[$0] != digit }) {
                for peer in peers { next.notes[peer].remove(DigitSet(digit)) }
            }
        case .erase(let cell):
            guard isEditable(cell) else { return nil }
            next.values[cell] = 0
            next.notes[cell] = []
        case .toggleNote(let cell, let digit):
            guard isEditable(cell), (1...side).contains(digit), values[cell] == 0 else { return nil }
            next.notes[cell].formSymmetricDifference(DigitSet(digit))
        case .fillNotes:
            for cell in values.indices where values[cell] == 0 { next.notes[cell] = candidates(at: cell) }
        case .setNotes(let changes):
            guard Set(changes.map(\.cell)).count == changes.count else { return nil }
            for change in changes {
                guard isEditable(change.cell), values[change.cell] == 0,
                      DigitSet.all(side).isSuperset(of: change.digits)
                else { return nil }
                next.notes[change.cell] = change.digits
            }
        }
        return next == self ? nil : next
    }
}

public enum LatinMove: Codable, Equatable, Sendable {
    public struct Note: Codable, Equatable, Sendable {
        public let cell: Int
        public let digits: DigitSet

        public init(cell: Int, digits: DigitSet) {
            self.cell = cell
            self.digits = digits
        }
    }

    case place(cell: Int, digit: Int)
    /// Apaga o número e as anotações da casa.
    case erase(cell: Int)
    case toggleNote(cell: Int, digit: Int)
    /// Anota em todas as casas vazias o que ainda não aparece na linha nem na coluna.
    case fillNotes
    /// Troca as anotações de algumas casas vazias. É como a dica mostra o que uma pista descarta.
    case setNotes([Note])
}
