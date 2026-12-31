import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import VeredasRules

public enum VeredasModule: GameModule {
    public static let info = GameInfo(
        id: "veredas",
        title: "Veredas",
        tagline: "Monte a paisagem e dispute trilhas, matas e campos.",
        family: .board,
        rules: [
            "Na sua vez, encaixe a peça sorteada ao lado de outra. Todas as bordas que se tocam precisam combinar: trilha com trilha, mata com mata, campo com campo, rio com rio. Se a peça não cabe em lugar nenhum, sai do jogo e vem outra.",
            "Depois de encaixar, você pode pôr **uma bandeirinha** em um trecho daquela peça: trilha, mata, mirante ou campo. Não vale se a região inteira já tem bandeirinha de alguém. Duas regiões com dono podem se juntar depois.",
            "**Trilha** fechada nas duas pontas: **1 ponto** por peça. Ela acaba em um rancho, um mirante, um cruzeiro ou uma mata. Na pinguela, uma trilha passa por cima da outra sem se ligar a ela.",
            "**Mata** fechada, sem nenhum buraco: **2 pontos** por peça e mais 2 por **ipê** amarelo.",
            "**Mirante**: 1 ponto por peça nas oito casas em volta, mais a dele. Cercado, vale **9**.",
            "**Campo**: no fim, **3 pontos** por mata fechada que encosta nele. A bandeirinha de um campo não volta até o fim.",
            "Quando uma região se fecha, quem tem **mais bandeirinhas** nela leva todos os pontos. No empate, cada um leva o total. As bandeirinhas voltam para a mão.",
            "**Beija-flor**: cada um tem um, além das bandeirinhas. Ele pousa no **mirante** ou no **jardim** da peça que você acabou de pôr, no lugar de uma bandeirinha, e só ele pode ficar em um jardim. Os dois valem igual: 1 ponto por peça em volta, mais a dele.",
            "Em uma jogada sem bandeirinha, você pode **chamar o beija-flor de volta** e marcar na hora o que o lugar vale. Cercado pelas oito peças, ele volta sozinho com **9**.",
            "**Rio**: a partida começa na nascente, e as peças do rio saem primeiro, até a lagoa. Cada curva vira para o lado contrário da anterior. O rio não é de ninguém, mas separa os campos, que se juntam em volta da nascente e da lagoa.",
            "A partida acaba com a última peça. O que ficou aberto ainda vale 1 ponto por peça, por ipê e por vizinha de mirante ou jardim.",
            "Em Novo jogo você liga ou desliga o rio, o beija-flor e mais peças só de mata, e escolhe o tamanho, os lugares e outras mudanças.",
        ],
        controls: [
            "Clique em uma casa marcada para encaixar a peça e clique de novo para girá-la.",
            "Para pôr a bandeirinha, clique em um dos números na peça grande ao lado, ou na própria paisagem. **Confirmar** termina a jogada. O botão com o beija-flor o pousa ou o chama de volta.",
            "Teclado: **setas** levam a peça de casa em casa, **R** ou **Espaço** gira, **1 a 9** põe a bandeirinha, **B** pousa ou chama o beija-flor, **Return** confirma e **Esc** desiste.",
            "Arraste para mover a paisagem e use a pinça, os botões de lupa ou **+** e **−** para aproximar.",
            "Clique em **Faltam peças** para ver quais ainda não saíram.",
        ])

    public static func makeScreen(store: SaveStore) -> some View {
        VeredasSaves.renumber(in: store, game: info.id)
        return VeredasScreen(store: store)
    }
    public static func makeArtwork() -> some View { VeredasArtwork() }
}

private struct VeredasScreen: View {
    @State private var session: GameSession<VeredasRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: VeredasModule.info.id, store: store,
            computer: .players(pause: .milliseconds(1100)) { state, _ in
                guard let level = state.options.opponent.level else { return [:] }
                return Dictionary(uniqueKeysWithValues: (1..<state.options.players).map {
                    (Seat($0), VeredasComputer(level: level) as any ComputerPlayer<VeredasRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            VeredasModule.info, session: session, backdrop: VeredasStyle.backdrop,
            caption: caption, result: result,
            board: { state in
                VeredasTableView(
                    state: state,
                    canPlay: session.acceptsInput && VeredasNames(state).isHuman(state.turn),
                    play: { session.play($0) })
                    .id(session.match?.seed)
            },
            optionsForm: { VeredasOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: session.state.flatMap { $0.options.opponent.level == nil ? nil : Seat($0.personSeat) }, cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: VeredasRules.State, _ new: VeredasRules.State) -> Cue? {
        new.table.events.isEmpty ? .place : .complete(step: min(7, new.table.events.reduce(0) { $0 + $1.points } / 3))
    }

    private func caption(_ state: VeredasRules.State) -> String {
        guard state.current != nil else { return "Fim da partida" }
        let names = VeredasNames(state)
        let turn = names.isHuman(state.turn) && state.options.opponent.level != nil ? "Sua vez" : "Vez de \(names.name(state.turn))"
        return "\(turn) · " + (state.remaining == 0 ? "última peça" : state.remaining == 1 ? "falta 1 peça" : "faltam \(state.remaining) peças")
    }

    private func result(_ state: VeredasRules.State, _: GameOutcome) -> GameResult {
        let names = VeredasNames(state), winners = state.winners
        let ranking = state.table.scores.indices.sorted { state.table.scores[$0] > state.table.scores[$1] }
            .map { "\(names.name($0)) \(state.table.scores[$0])" }.joined(separator: ", ")
        if winners.count > 1 { return GameResult("Empate", "\(ranking).", symbol: "equal.circle.fill") }
        guard state.options.opponent.level != nil else {
            return GameResult("\(names.name(winners[0])) venceu", "\(ranking).", symbol: "crown.fill")
        }
        return winners[0] == state.personSeat
            ? GameResult("Você venceu", "\(ranking).", symbol: "crown.fill")
            : GameResult("\(names.name(winners[0])) venceu", "\(ranking).", symbol: "flag.fill")
    }
}
