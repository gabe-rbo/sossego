import SuiteCore

/// Falha de uma propriedade que todo jogo em tempo real precisa cumprir.
public struct RealtimeViolation: Error, CustomStringConvertible {
    public let description: String
}

/// O `checkRules` dos jogos em tempo real: joga `ticks` passos com ações sorteadas e confere que a
/// partida é determinística e que salvar no meio e continuar termina igual.
///
/// - Parameters:
///   - input: a ação antes deste passo, se houver.
///   - invariant: conferido depois de cada passo.
/// - Returns: a posição final.
@discardableResult
public func checkRealtime<R: RealtimeRules>(
    _ rules: R.Type,
    options: R.Options = R.defaultOptions,
    seed: UInt64,
    ticks: Int,
    input: (R.State, inout SeededGenerator) -> R.Input?,
    invariant: (R.State) throws -> Void = { _ in }
) throws -> R.State {
    var whole = try RealtimeRun<R>(options: options, seed: seed)
    var reopened = whole
    var random = SeededGenerator(seed: seed ^ 0x5A5A_A5A5)
    for tick in 0..<ticks {
        if tick == ticks / 2 {
            reopened = try RealtimeRun<R>(decoding: reopened.encoded(game: "teste"), game: "teste")
            guard reopened.state == whole.state else {
                throw RealtimeViolation(description: "a partida salva não voltou igual (semente \(seed))")
            }
        }
        if let action = input(whole.state, &random) {
            let accepted = whole.apply(action)
            guard reopened.apply(action) == accepted else {
                throw RealtimeViolation(description: "a mesma ação deu respostas diferentes: \(action)")
            }
        }
        whole.advance(by: RealtimeRun<R>.step)
        reopened.advance(by: RealtimeRun<R>.step)
        guard whole.state == reopened.state else {
            throw RealtimeViolation(description: "as partidas divergiram no passo \(tick) (semente \(seed))")
        }
        try invariant(whole.state)
    }
    return whole.state
}
