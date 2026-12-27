import ChimeKit
import HexRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum HexModule: GameModule {
    public static let info = GameInfo(
        id: "hex",
        title: "Hex",
        tagline: "Ligue as suas bordas antes que o adversário ligue as dele.",
        family: .board,
        rules: [
            "Cada cor liga as suas duas bordas com um caminho de pedras vizinhas. O **Vermelho** começa e liga a borda de cima à de baixo. O **Azul** liga a da esquerda à da direita.",
            "Cada um põe uma pedra por vez em uma casa vazia. Pedras nunca saem do lugar nem são capturadas.",
            "Não existe empate: bloquear o adversário até o fim é o mesmo que ligar as suas bordas.",
            "**Troca** (opcional): quem joga em segundo pode, só na primeira vez, ficar com a pedra do adversário em vez de pôr a sua. Ela vira azul e aparece espelhada pela diagonal, o que vale para o Azul o mesmo que valia para o Vermelho. Os jogadores continuam com as mesmas cores. Por isso começar no centro é arriscado.",
            "**Dica:** duas pedras da mesma cor separadas por uma \"ponte\", com duas casas vazias vizinhas de ambas, estão praticamente ligadas. Se o adversário ocupar uma dessas casas, jogue na outra.",
        ],
        controls: [
            "Clique em uma casa vazia para pôr a sua pedra.",
            "Use as **setas** para mover o cursor e **Espaço** ou **Return** para jogar.",
            "Quando a troca for possível, clique em **Trocar a pedra** ou aperte **T**.",
            "A pedra vermelha é lisa e a azul tem um anel, a mesma marca das bordas de cada cor.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { HexScreen(store: store) }
    public static func makeArtwork() -> some View { HexArtwork() }
}

private struct HexScreen: View {
    @State private var session: GameSession<HexRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: HexModule.info.id, store: store,
            computer: .players { state, _ in
                guard case .computer(let level) = state.opponent, let seat = state.computerSeat else { return [:] }
                return [seat: HexComputer(level: level)]
            }))
    }

    var body: some View {
        GameScaffold(
            HexModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                HexBoardView(state: state, session: session)
                    .id(session.match?.seed)
            },
            optionsForm: optionsForm)
            .sounds(chimes, music: music, in: session, seat: session.state?.computerSeat.map { Seat(1 - $0.index) }, cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: HexRules.State, _ new: HexRules.State) -> Cue? {
        new.board.stoneCount > old.board.stoneCount ? .stone : .slide
    }

    private func caption(_ state: HexState) -> String {
        if let winner = state.winner {
            guard state.computerSeat != nil else { return "Vitória do \(winner.name)" }
            return winner == state.humanColor ? "Você venceu" : "\(RoomNames.opponent ?? "O computador") venceu"
        }
        guard state.computerSeat != nil else {
            return "Vez do \(state.colorToMove.name)" + (state.canSwap ? " · pode trocar a pedra" : "")
        }
        guard state.colorToMove == state.humanColor else { return RoomNames.opponentTurn }
        // Depois de uma troca na vez da pessoa, quem trocou foi o computador.
        if state.hasSwapped, state.moveCount == 2 { return "\(RoomNames.opponent ?? "O computador") trocou: ficou com a sua pedra" }
        if state.canSwap { return "Sua vez (\(state.humanColor.name)) · você pode trocar a pedra" }
        return "Sua vez · " + (state.humanColor == .red ? "Vermelho, cima e baixo" : "Azul, esquerda e direita")
    }

    private func result(_ state: HexState, _: GameOutcome) -> GameResult {
        let winner = state.winner ?? .red
        let edges = winner == .red ? "a borda de cima à de baixo" : "a borda da esquerda à da direita"
        if state.computerSeat == nil {
            return GameResult("Vitória do \(winner.name)", "O \(winner.name) ligou \(edges).", symbol: "crown.fill")
        }
        return winner == state.humanColor
            ? GameResult("Você venceu", "Você ligou \(edges).", symbol: "crown.fill")
            : GameResult("Você perdeu", "\(RoomNames.opponent ?? "O computador") ligou \(edges).", symbol: "flag.fill")
    }

    @ViewBuilder private func optionsForm(_ options: Binding<HexRules.Options>) -> some View {
        Picker("Tamanho", selection: options.side) {
            ForEach(HexRules.sides, id: \.self) { Text("\($0) por \($0)").tag($0) }
        }
        Toggle("Permitir a troca", isOn: options.allowsSwap)
        OpponentPicker(options.opponent)
        if options.wrappedValue.opponent.level != nil {
            Picker("Quem começa", selection: options.starter) {
                ForEach(HexRules.Starter.allCases, id: \.self) {
                    Text($0 == .computer && RoomCenter.shared.isActive ? "Quem entrar" : $0.name).tag($0)
                }
            }
        }
    }
}
