/// O que aconteceu na partida. O jogo diz o fato, e o som sai igual em toda a suíte.
public enum Cue: Hashable, Sendable {
    /// Escolher uma peça ou uma casa.
    case select
    /// Pôr uma peça de madeira, ou marcar uma casa.
    case place
    /// Desmarcar, devolver, apagar.
    case lift
    /// Pedra sobre madeira, como no Go.
    case stone
    /// Uma carta na mesa.
    case card
    /// Embaralhar e distribuir.
    case shuffle
    /// Peça deslizando.
    case slide
    /// Dados rolando.
    case dice
    /// Tomar uma peça do outro.
    case capture
    /// Algo se completou: uma linha, um trio, uma região. `step` sobe a nota a cada um em sequência.
    case complete(step: Int)
    /// A jogada não vale. É baixo e surdo, não uma bronca.
    case refuse
    /// Sua vez, depois de esperar.
    case turn
    case win
    case loss
}

extension Cue {
    /// Para jogos de marcar casas: `count` é quantas marcas principais há antes e depois. Se não mudou, foi uma
    /// anotação ou uma troca, e o som é o mais discreto.
    public static func tally(_ old: Int, _ new: Int) -> Cue { new > old ? .place : new < old ? .lift : .select }
}

/// Quem toca os efeitos. O `Chimes`, do `ChimeKit`, é um.
@MainActor
public protocol CuePlayer: AnyObject {
    var isEnabled: Bool { get set }
    func play(_ cue: Cue)
    /// Para tudo e solta o áudio do Mac.
    func rest()
}

/// Quem toca a música. O `MusicPlayer`, do `ChimeKit`, é um.
@MainActor
public protocol TunePlayer: AnyObject {
    /// Entra e sai aos poucos. Ao voltar, continua de onde parou.
    var isPlaying: Bool { get set }
    /// Para de vez e solta o áudio e a memória.
    func rest()
}
