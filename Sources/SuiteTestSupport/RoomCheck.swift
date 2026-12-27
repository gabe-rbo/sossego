import Foundation
import SuiteCore

/// Joga uma partida de sala ao acaso, com uma pessoa em cada lugar, e confere o que cada uma vê.
///
/// A jogada é sempre escolhida na vista de quem joga, traduzida para a mesa e aplicada lá, como em uma sala de verdade.
///
/// - Parameters:
///   - rotates: quem olha é o lugar 0 da sua vista. Falso nos jogos em que a vista só troca a cor do jogador.
///   - imagine: outra partida possível para quem está em um lugar, com tudo o que ele não vê sorteado de novo. A vista
///     dele tem de ser a mesma nas duas: é a prova de que nada escondido vai para o outro Mac. Só pode faltar em jogos
///     sem nada escondido.
///   - choose: sorteia uma jogada legal na vista de quem joga, ou devolve `nil` para parar.
///   - inspect: conferido em cada vista: a posição de verdade, o lugar e o que ele vê.
@discardableResult
public func checkRoom<R: RoomRules>(
    _ rules: R.Type,
    options: R.Options = R.defaultOptions,
    seed: UInt64,
    rotates: Bool,
    maxMoves: Int = 200,
    imagine: ((R.State, Seat, inout SeededGenerator) -> R.State)? = nil,
    choose: (R.State, inout SeededGenerator) -> R.Move?,
    inspect: (_ table: R.State, _ seat: Seat, _ view: R.State) throws -> Void = { _, _, _ in }
) throws -> R.State {
    let options = R.roomOptions(options)
    guard R.roomOptions(options) == options else { throw RulesViolation("roomOptions não se repete") }
    let count = R.seatCount(options)
    var state = try R.newRoomGame(options: options, seed: seed)
    var random = SeededGenerator(seed: seed ^ 0x5A5A_A5A5)
    func seen(_ seat: Seat, by viewer: Seat) -> Seat {
        rotates ? Seat((seat.index - viewer.index + count) % count) : seat
    }

    for turn in 0...maxMoves {
        // As pessoas entram e saem a qualquer hora.
        if let seated = R.seating(Set((0..<count).filter { _ in random.int(below: 2) == 0 }), in: state) { state = seated }
        let mover = R.seatToMove(in: state)
        for viewer in (0..<count).map(Seat.init) {
            let view = R.view(of: state, for: viewer)
            func fail(_ text: String) -> RulesViolation {
                RulesViolation("\(text) (semente \(seed), jogada \(turn), lugar \(viewer.index))")
            }
            let copy = try JSONDecoder().decode(R.State.self, from: JSONEncoder().encode(view))
            guard copy == view else { throw fail("a vista não chegou igual ao outro Mac") }
            guard R.view(of: view, for: seen(viewer, by: viewer)) == view else {
                throw fail("a vista da vista é outra: ela depende de algo que o lugar não vê")
            }
            if !R.isIntermission(state) {
                guard R.seatToMove(in: view) == mover.map({ seen($0, by: viewer) }) else {
                    throw fail("a vista diz que a vez é de outro lugar")
                }
            }
            guard R.isIntermission(view) == R.isIntermission(state) else { throw fail("a vista erra a pausa") }
            let expected: GameStatus = switch R.status(of: state) {
            case .finished(.won(let seats)): .finished(.won(by: seats.map { seen($0, by: viewer) }.sorted { $0.index < $1.index }))
            case let other: other
            }
            var found = R.status(of: view)
            if case .finished(.won(let seats)) = found { found = .finished(.won(by: seats.sorted { $0.index < $1.index })) }
            guard found == expected else { throw fail("a vista erra o fim da partida: \(found), era \(expected)") }
            if let imagine {
                guard R.view(of: imagine(state, viewer, &random), for: viewer) == view else {
                    throw fail("a vista muda com o que está escondido")
                }
            }
            try inspect(state, viewer, view)
        }
        guard let mover else { break }
        // Na pausa qualquer pessoa pode pedir para seguir.
        let player = R.isIntermission(state) ? Seat(random.int(below: count)) : mover
        let view = R.view(of: state, for: player)
        guard let move = choose(view, &random) else { break }
        guard let shown = R.applying(move, to: view) else { throw RulesViolation("choose devolveu uma jogada ilegal: \(move)") }
        let real = R.tableMove(move, from: player, in: state)
        guard let next = R.applying(real, to: state) else {
            throw RulesViolation("a mesa recusou \(real), que a vista do lugar \(player.index) permitia (semente \(seed), jogada \(turn))")
        }
        if R.isPredictable(move, in: view) {
            guard R.view(of: next, for: player) == shown else {
                throw RulesViolation("a jogada prevista não deu no que a mesa mostrou: \(move) (semente \(seed), jogada \(turn))")
            }
        }
        state = next
    }
    return state
}
