/// Jogos que podem ser jogados em sala, cada pessoa no seu Mac.
///
/// O Mac que abriu a sala guarda a partida de verdade. Cada pessoa recebe um `State` próprio, feito por `view`, e a tela
/// do jogo o desenha como em uma partida contra o computador: **quem olha é sempre o lugar 0**, ou, nos jogos em que a
/// pessoa escolhe uma cor, a cor dela é a do jogador humano.
public protocol RoomRules: MultiplayerRules {
    /// Quantos lugares há à mesa com estas opções.
    static func seatCount(_ options: Options) -> Int

    /// Ajusta opções que só fazem sentido em um Mac. Todo lugar sem pessoa é do computador, então
    /// `.person` precisa virar `.computer`.
    static func roomOptions(_ options: Options) -> Options

    /// Começa uma partida em que qualquer lugar pode ser de uma pessoa. O padrão é `newGame`.
    static func newRoomGame(options: Options, seed: UInt64) throws -> State

    /// Anota na partida quais lugares são de pessoas, quando a regra depende disso: quem fala pela dupla, por exemplo.
    /// Chamado no começo e sempre que alguém entra ou sai. `nil`, o padrão, se não há nada a mudar.
    static func seating(_ people: Set<Int>, in state: State) -> State?

    /// Onde senta quem abriu a sala. Os outros seguem na ordem dos lugares. O padrão é o lugar 0.
    static func hostSeat(in state: State) -> Seat

    /// A partida vista de um lugar.
    ///
    /// Só pode depender do que `observation(of:for:)` contém: cartas escondidas são trocadas por outras possíveis, em
    /// uma ordem que não revele as verdadeiras, e o gerador é trocado por um fixo. É isto que vai para o outro Mac.
    static func view(of state: State, for seat: Seat) -> State

    /// A jogada feita em `view(of: state, for: seat)`, escrita como a mesa a entende. O padrão é a própria jogada.
    static func tableMove(_ move: Move, from seat: Seat, in state: State) -> Move

    /// A jogada de `author` como `viewer` a viu, para o histórico e as animações. O que ela tem de secreto deve ser
    /// trocado. O padrão é a própria jogada.
    static func shownMove(_ move: Move, by author: Seat, to viewer: Seat, in state: State) -> Move

    /// A vez é de todos: uma pausa entre rodadas, em que cada um lê o resultado, ou uma contagem a combinar.
    static func isIntermission(_ state: State) -> Bool

    /// Em uma pausa, se a jogada só vale quando todas as pessoas a pedirem. O padrão é sim: a próxima rodada não começa
    /// enquanto alguém ainda está lendo o placar.
    static func needsEveryone(_ move: Move, in state: State) -> Bool

    /// Em uma pausa, se a jogada só mexe no que é de quem a fez, como arrumar os próprios navios. Aí ela não desfaz o
    /// pedido de quem já quer seguir, e vale mesmo que os outros tenham mexido no deles ao mesmo tempo. O padrão é não.
    static func isIndependent(_ move: Move, in state: State) -> Bool

    /// Se o resultado da jogada não depende de nada escondido, a tela de quem jogou já a mostra antes da resposta.
    static func isPredictable(_ move: Move, in view: State) -> Bool
}

extension RoomRules {
    public static func newRoomGame(options: Options, seed: UInt64) throws -> State {
        try newGame(options: options, seed: seed)
    }
    public static func seating(_ people: Set<Int>, in state: State) -> State? { nil }
    public static func hostSeat(in state: State) -> Seat { Seat(0) }
    public static func tableMove(_ move: Move, from seat: Seat, in state: State) -> Move { move }
    public static func shownMove(_ move: Move, by author: Seat, to viewer: Seat, in state: State) -> Move { move }
    public static func isIntermission(_ state: State) -> Bool { false }
    public static func needsEveryone(_ move: Move, in state: State) -> Bool { true }
    public static func isIndependent(_ move: Move, in state: State) -> Bool { false }
    public static func isPredictable(_ move: Move, in view: State) -> Bool { false }
}

extension Opponent {
    /// O adversário em uma sala: o computador, que só joga se a pessoa sair.
    public var inRoom: Opponent { level == nil ? .computer(.casual) : self }
}

extension Array {
    /// A mesma lista contada a partir de `start`: gira as mãos, os placares e os nomes para outro lugar da mesa.
    public func rotated(from start: Int) -> [Element] {
        isEmpty ? self : indices.map { self[($0 + start) % count] }
    }
}
