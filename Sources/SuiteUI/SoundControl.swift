import SuiteCore
import SwiftUI

/// Os dois ajustes de som, iguais para a suíte inteira. Os efeitos começam ligados, baixos; a música, só a pedido.
public enum SoundSettings {
    public static let effects = "som-efeitos"
    public static let music = "som-musica"
}

extension View {
    /// Efeitos e música de um jogo por jogadas, com os botões na barra.
    ///
    /// Vitória e derrota tocam sozinhas. Abrir, começar, recomeçar e desfazer ficam em silêncio.
    /// - Parameters:
    ///   - seat: o lugar de quem está neste Mac, se há adversário. Sem ele, o fim de uma partida ganha por
    ///     alguém soa como vitória.
    ///   - ending: o som do fim, qualquer que seja ele. Serve a jogos de pontos, que nunca terminam em derrota.
    ///   - cue: o som de uma jogada, a partir da posição de antes e da de depois. Não pode denunciar algo que a
    ///     tela esconde, como um erro que ela não mostra.
    public func sounds<R: GameRules>(
        _ player: any CuePlayer, music: (any TunePlayer)? = nil, in session: GameSession<R>, seat: Seat? = nil,
        ending: Cue? = nil, cue: @escaping (_ old: R.State, _ new: R.State) -> Cue?
    ) -> some View {
        modifier(MoveSounds(player: player, session: session, seat: seat, ending: ending, cue: cue))
            .modifier(SoundControls(player: player, music: music, isMusicWanted: true))
    }

    /// Os botões de som de um jogo em tempo real, que toca os próprios efeitos. A música acompanha a pausa.
    public func sounds<R: RealtimeRules>(
        _ player: any CuePlayer, music: (any TunePlayer)? = nil, in session: RealtimeSession<R>
    ) -> some View {
        modifier(SoundControls(player: player, music: music, isMusicWanted: session.isRunning))
    }

    /// O mesmo, com efeitos tirados dos números da partida. Vitória e derrota tocam sozinhas.
    /// - Parameters:
    ///   - watch: os números que importam. É chamado a cada quadro, então deve ser barato.
    ///   - cue: o som de uma mudança neles. Recomeçar também muda os números, com a mesma semente: devolva `nil`.
    public func sounds<R: RealtimeRules, Values: Equatable>(
        _ player: any CuePlayer, music: (any TunePlayer)? = nil, in session: RealtimeSession<R>,
        watch: @escaping (R.State) -> Values, cue: @escaping (_ old: Values, _ new: Values) -> Cue?
    ) -> some View {
        background { WhenAudible { RealtimeSounds(player: player, session: session, watch: watch, cue: cue) } }
            .sounds(player, music: music, in: session)
    }
}

/// Sem efeitos, nem os números da partida são olhados.
private struct WhenAudible<Content: View>: View {
    @AppStorage(SoundSettings.effects) private var hasEffects = true
    @ViewBuilder let content: () -> Content

    var body: some View { if hasEffects { content() } }
}

/// Fica à parte para que só ela, vazia, seja refeita a cada quadro.
private struct RealtimeSounds<R: RealtimeRules, Values: Equatable>: View {
    struct Watched: Equatable {
        let seed: UInt64
        let values: Values
    }

    let player: any CuePlayer
    let session: RealtimeSession<R>
    let watch: (R.State) -> Values
    let cue: (Values, Values) -> Cue?

    var body: some View {
        let watched = session.run.map { Watched(seed: $0.seed, values: watch($0.state)) }
        Color.clear
            .onChange(of: watched) { old, new in
                guard let old, let new, old.seed == new.seed, let cue = cue(old.values, new.values) else { return }
                player.play(cue)
            }
            .onChange(of: session.status) { old, new in
                guard old == .playing, case .finished(let outcome) = new else { return }
                player.play(outcome == .lost ? .loss : .win)
            }
    }
}

/// Um ponto da partida. Dois pontos são o mesmo se têm a mesma semente e o mesmo número de jogadas; a posição só
/// vai junto.
struct Moment<State>: Equatable {
    let seed: UInt64
    let cursor: Int
    let state: State

    static func == (a: Self, b: Self) -> Bool { a.seed == b.seed && a.cursor == b.cursor }

    /// Exatamente uma jogada a mais na mesma partida. Desfazer e recomeçar voltam `cursor`; quem retorna a uma sala
    /// recebe várias jogadas de uma vez, que já passaram.
    func isPlayed(after old: Self) -> Bool { seed == old.seed && cursor == old.cursor + 1 }
}

private struct MoveSounds<R: GameRules>: ViewModifier {
    let player: any CuePlayer
    let session: GameSession<R>
    let seat: Seat?
    let ending: Cue?
    let cue: (R.State, R.State) -> Cue?

    func body(content: Content) -> some View {
        let moment = session.match.map { Moment(seed: $0.seed, cursor: $0.cursor, state: $0.state) }
        content.onChange(of: moment) { old, new in
            guard let old, let new, new.isPlayed(after: old), player.isEnabled else { return }
            if case .finished(let outcome) = R.status(of: new.state) { return player.play(ending ?? sound(of: outcome)) }
            if let cue = cue(old.state, new.state) { player.play(cue) }
        }
    }

    private func sound(of outcome: GameOutcome) -> Cue {
        switch outcome {
        case .solved: .win
        case .lost: .loss
        case .won(let seats): seat.map(seats.contains) ?? true ? .win : .loss
        case .draw: .turn
        }
    }
}

private struct SoundControls: ViewModifier {
    let player: any CuePlayer
    let music: (any TunePlayer)?
    /// A partida está andando.
    let isMusicWanted: Bool

    @AppStorage(SoundSettings.effects) private var hasEffects = true
    @AppStorage(SoundSettings.music) private var hasMusic = false
    @Environment(\.appearsActive) private var appearsActive

    func body(content: Content) -> some View {
        let isPlaying = hasMusic && isMusicWanted && appearsActive
        content
            .toolbar {
                ToolbarItemGroup {
                    if music != nil {
                        Toggle("Música", systemImage: hasMusic ? "music.note" : "music.note.slash", isOn: $hasMusic)
                            .help(hasMusic ? "Desligar a música" : "Ligar a música")
                    }
                    Toggle("Efeitos sonoros", systemImage: hasEffects ? "speaker.wave.2" : "speaker.slash", isOn: $hasEffects)
                        .help(hasEffects ? "Desligar os efeitos sonoros" : "Ligar os efeitos sonoros")
                }
            }
            .onChange(of: hasEffects, initial: true) { player.isEnabled = hasEffects }
            .onChange(of: isPlaying, initial: true) { music?.isPlaying = isPlaying }
            .onDisappear {
                player.rest()
                music?.rest()
            }
    }
}
