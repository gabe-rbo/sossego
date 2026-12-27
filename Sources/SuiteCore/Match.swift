import Foundation

/// Quem fez uma jogada. Define até onde vai o comando Desfazer.
public enum MoveAuthor: String, Codable, Sendable {
    case human
    case computer
    /// Consequência automática de uma jogada, como completar a paciência sozinho.
    case automatic
}

/// Uma partida com todo o seu histórico. É um valor: não conhece interface nem tarefas.
public struct Match<R: GameRules>: Sendable {
    public struct Entry: Codable, Sendable {
        public let move: R.Move
        public let author: MoveAuthor
    }

    public let options: R.Options
    public let seed: UInt64
    /// Todas as jogadas, inclusive as desfeitas que ainda podem ser refeitas.
    public private(set) var entries: [Entry] = []
    /// Quantas jogadas de `entries` estão em vigor.
    public private(set) var cursor = 0
    /// `states[i]` é a posição depois de `i` jogadas.
    private var states: [R.State]

    public init(options: R.Options, seed: UInt64) throws {
        self.init(options: options, seed: seed, initial: try R.newGame(options: options, seed: seed))
    }

    /// Uma partida que começa em uma posição já pronta.
    public init(options: R.Options, seed: UInt64, initial: R.State) {
        self.options = options
        self.seed = seed
        states = [initial]
    }

    public var state: R.State { states[cursor] }
    public var initialState: R.State { states[0] }
    /// A posição depois de `count` jogadas, até `cursor`.
    public func state(after count: Int) -> R.State { states[count] }
    public var status: GameStatus { R.status(of: state) }
    public var lastMove: Entry? { cursor > 0 ? entries[cursor - 1] : nil }

    /// Aplica a jogada se ela for legal e apaga o que estava desfeito. Partida terminada não aceita
    /// jogadas, mas pode ser desfeita.
    @discardableResult
    public mutating func play(_ move: R.Move, by author: MoveAuthor = .human) -> Bool {
        guard !status.isFinished, let next = R.applying(move, to: state) else { return false }
        entries.removeSubrange(cursor...)
        states.removeSubrange((cursor + 1)...)
        entries.append(Entry(move: move, author: author))
        states.append(next)
        cursor += 1
        return true
    }

    /// Acrescenta uma posição que veio pronta de quem conduz a partida, sem conferir a jogada.
    ///
    /// É como uma sala mostra a mesa a cada lugar: `state` já vem sem o que ele não pode ver, e por isso aplicar a
    /// jogada aqui não daria no mesmo.
    public mutating func adopt(_ move: R.Move, by author: MoveAuthor, leadingTo state: R.State) {
        entries.removeSubrange(cursor...)
        states.removeSubrange((cursor + 1)...)
        entries.append(Entry(move: move, author: author))
        states.append(state)
        cursor += 1
    }

    /// Troca a posição atual por outra, sem ser uma jogada: em uma sala, quando alguém entra ou sai.
    public mutating func revise(_ state: R.State) {
        entries.removeSubrange(cursor...)
        states.removeSubrange(cursor...)
        states.append(state)
    }

    /// Volta a uma posição anterior e esquece as seguintes, sem os limites de Desfazer.
    public mutating func rewind(to count: Int) {
        guard (0..<cursor).contains(count) else { return }
        entries.removeSubrange(count...)
        states.removeSubrange((count + 1)...)
        cursor = count
    }

    /// A última jogada humana, se nada escondido apareceu a partir dela.
    private var undoTarget: Int? {
        guard let index = entries[..<cursor].lastIndex(where: { $0.author == .human }),
              !hasReveal(since: index) else { return nil }
        return index
    }

    private func hasReveal(since start: Int) -> Bool {
        (start..<cursor).contains { R.reveals(entries[$0].move, from: states[$0], to: states[$0 + 1]) }
    }

    public var canUndo: Bool { undoTarget != nil }
    /// Recomeçar repete as mesmas cartas, então também espera que nada escondido tenha aparecido.
    public var canRestart: Bool {
        entries[..<cursor].contains { $0.author == .human } && !hasReveal(since: 0)
    }
    public var canRedo: Bool { cursor < entries.count }

    /// Volta para antes da última jogada humana, junto com as respostas que vieram depois dela. Não passa de
    /// uma jogada que revelou algo escondido.
    @discardableResult
    public mutating func undo() -> Bool {
        guard let undoTarget else { return false }
        cursor = undoTarget
        return true
    }

    /// Refaz uma jogada humana e todas as respostas que vieram depois dela.
    @discardableResult
    public mutating func redo() -> Bool {
        guard canRedo else { return false }
        repeat { cursor += 1 } while cursor < entries.count && entries[cursor].author != .human
        return true
    }

    /// Volta ao início com as mesmas opções e o mesmo tabuleiro.
    public func restarted() -> Match {
        Match(options: options, seed: seed, initial: initialState)
    }
}

// MARK: Salvar

extension Match {
    /// O histórico é refeito pelas regras ao abrir, então um arquivo corrompido ou impossível nunca
    /// vira uma posição ilegal.
    private struct Record: Codable {
        var options: R.Options
        var seed: UInt64
        var initial: R.State
        var entries: [Entry]
        var cursor: Int
    }

    public func encoded(game: String) throws -> Data {
        try SaveEnvelope.encode(
            Record(options: options, seed: seed, initial: initialState, entries: entries, cursor: cursor),
            game: game, rulesVersion: R.rulesVersion)
    }

    public init(decoding data: Data, game: String) throws {
        let record = try SaveEnvelope.decode(Record.self, from: data, game: game, rulesVersion: R.rulesVersion)
        self.init(options: record.options, seed: record.seed, initial: record.initial)
        for entry in record.entries {
            guard play(entry.move, by: entry.author) else { throw SaveDecodingError.illegalHistory }
        }
        guard (0...entries.count).contains(record.cursor) else { throw SaveDecodingError.illegalHistory }
        cursor = record.cursor
    }
}
