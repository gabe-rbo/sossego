import Foundation
import SuiteCore

/// Falha de uma propriedade que toda implementação de `GameRules` precisa cumprir.
public struct RulesViolation: Error, CustomStringConvertible {
    public let description: String
    init(_ text: String) { description = text }
}

/// Joga uma partida legal ao acaso e confere as propriedades gerais do contrato:
/// partida determinística, histórico reversível e ida e volta exata pelo arquivo salvo.
///
/// - Parameters:
///   - choose: sorteia uma jogada legal, ou devolve `nil` para parar.
///   - invariant: conferido em toda posição, por exemplo a conservação das 52 cartas.
@discardableResult
public func checkRules<R: GameRules>(
    _ rules: R.Type,
    options: R.Options = R.defaultOptions,
    seed: UInt64,
    maxMoves: Int = 200,
    choose: (R.State, inout SeededGenerator) -> R.Move?,
    invariant: (R.State) throws -> Void = { _ in }
) throws -> Match<R> {
    var match = try Match<R>(options: options, seed: seed)
    guard try R.newGame(options: options, seed: seed) == match.state else {
        throw RulesViolation("newGame não é determinístico (semente \(seed))")
    }
    try invariant(match.state)

    var random = SeededGenerator(seed: seed ^ 0xA5A5_5A5A)
    var states = [match.state]
    var moves: [R.Move] = []
    while states.count <= maxMoves, !match.status.isFinished, let move = choose(match.state, &random) {
        guard match.play(move) else { throw RulesViolation("choose devolveu uma jogada ilegal: \(move)") }
        try invariant(match.state)
        moves.append(move)
        states.append(match.state)
    }

    let data = try match.encoded(game: "teste")
    let restored = try Match<R>(decoding: data, game: "teste")
    guard restored.state == match.state, restored.initialState == match.initialState else {
        throw RulesViolation("a partida salva não voltou igual")
    }
    // Desfazer para na última jogada que revelou algo escondido.
    let limit = moves.indices.last { R.reveals(moves[$0], from: states[$0], to: states[$0 + 1]) }.map { $0 + 1 } ?? 0
    for expected in states[limit...].dropLast().reversed() {
        guard match.undo(), match.state == expected else { throw RulesViolation("desfazer não restaurou a posição") }
    }
    guard !match.canUndo else { throw RulesViolation("desfazer passou de uma informação revelada") }
    for expected in states[limit...].dropFirst() {
        guard match.redo(), match.state == expected else { throw RulesViolation("refazer não restaurou a posição") }
    }
    return match
}
