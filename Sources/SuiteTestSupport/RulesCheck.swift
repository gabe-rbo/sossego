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
    while states.count <= maxMoves, !match.status.isFinished, let move = choose(match.state, &random) {
        guard match.play(move) else { throw RulesViolation("choose devolveu uma jogada ilegal: \(move)") }
        try invariant(match.state)
        states.append(match.state)
    }

    let data = try match.encoded(game: "teste")
    let restored = try Match<R>(decoding: data, game: "teste")
    guard restored.state == match.state, restored.initialState == match.initialState else {
        throw RulesViolation("a partida salva não voltou igual")
    }
    for expected in states.dropLast().reversed() {
        guard match.undo(), match.state == expected else { throw RulesViolation("desfazer não restaurou a posição") }
    }
    for expected in states.dropFirst() {
        guard match.redo(), match.state == expected else { throw RulesViolation("refazer não restaurou a posição") }
    }
    return match
}
