import CardCore
import CardUI
import ChimeKit
import FreeCellRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum FreeCellModule: GameModule {
    public static let info = GameInfo(
        id: "freecell",
        title: "Paciência FreeCell",
        tagline: "Todas as cartas à vista e células livres para manobrar.",
        family: .solitaire,
        rules: [
            "Leve as 52 cartas para as **fundações**, uma por naipe, do ás ao rei.",
            "Nas colunas, empilhe em ordem decrescente e alternando vermelho e preto. Qualquer carta ocupa uma "
                + "coluna vazia.",
            "Cada **célula livre** guarda uma carta de qualquer valor.",
            "Uma sequência anda junta se houver células e colunas vazias suficientes para levar uma carta de cada vez.",
            "Toda distribuição daqui tem solução, conferida antes de aparecer. Menos células, mais difícil.",
        ],
        controls: [
            "Clique em uma carta para mandá-la ao melhor lugar, ou arraste para escolher.",
            "**Setas** movem o cursor, **Espaço** ou **Return** pega e solta, **Esc** larga.",
            "**Recolher** (tecla **R**) guarda de uma vez as cartas que com certeza não farão falta.",
            "**Dica** (tecla **H**) procura uma saída a partir da posição; peça de novo para jogar.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { FreeCellScreen(store: store) }
    public static func makeArtwork() -> some View { FreeCellArtwork() }
}

private struct FreeCellScreen: View {
    @State private var session: GameSession<FreeCellRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)
    @State private var assistant: HintAssistant<FreeCellRules, FreeCellRules.Hint>

    init(store: SaveStore) {
        let session = GameSession<FreeCellRules>(game: FreeCellModule.info.id, store: store)
        _session = State(initialValue: session)
        let hints = FreeCellRules.Hints()
        _assistant = State(initialValue: HintAssistant(session: session, find: { hints.hint(for: $0) }))
    }

    var body: some View {
        GameScaffold(
            FreeCellModule.info, session: session, backdrop: Theme.felt,
            caption: { state in
                let done = state.foundations.reduce(0) { $0 + $1.count }
                let cells = state.options.freeCells
                return "\(done) de 52 cartas guardadas · \(cells) \(cells == 1 ? "célula livre" : "células livres")"
            },
            result: { _, _ in
                GameResult("Paciência completa", "As 52 cartas estão nas fundações.", symbol: "suit.heart.fill")
            },
            board: { state in
                FreeCellTable(
                    state: state, hint: assistant.hint, canAct: session.acceptsInput,
                    play: { session.play($0) }, collect: collect, askHint: assistant.request)
                    .hints(assistant, goesBeside: false)
            },
            optionsForm: { options in
                Picker("Células livres", selection: options.freeCells) {
                    Text("4, o clássico").tag(4)
                    Text("3").tag(3)
                    Text("2, difícil").tag(2)
                    Text("1, muito difícil").tag(1)
                }
            })
            .toolbar {
                ToolbarItem {
                    Button("Recolher", systemImage: "tray.and.arrow.down", action: collect)
                        .help("Guardar as cartas que não farão falta (R)")
                        .disabled(!session.acceptsInput || collectable.isEmpty)
                }
            }
            .hintButton(assistant)
            .sounds(chimes, music: music, in: session) { old, new in
                // Cada carta guardada sobe um pouco a nota, do ás ao rei.
                if let suit = new.foundations.indices.first(where: { new.foundations[$0].count > old.foundations[$0].count }) {
                    return .complete(step: new.foundations[suit].count / 2)
                }
                return .card
            }
    }

    /// Cartas que podem ir para as fundações sem prejudicar o jogo, em ordem. Com as colunas em ordem, todas.
    private var collectable: [FreeCellRules.Move] {
        guard var state = session.state else { return [] }
        let finishing = FreeCellRules.finishingMoves(in: state)
        if !finishing.isEmpty { return finishing }
        var moves: [FreeCellRules.Move] = []
        while let move = FreeCellRules.safeAutoMove(in: state), let next = FreeCellRules.applying(move, to: state) {
            moves.append(move)
            state = next
        }
        return moves
    }

    private func collect() {
        // A primeira é do jogador e as outras vêm junto, então um só Desfazer volta todas.
        let moves = collectable
        guard let first = moves.first, session.play(first) else { return }
        session.playAutomatically(Array(moves.dropFirst()))
    }
}

private struct FreeCellArtwork: View {
    var body: some View {
        GeometryReader { proxy in
            let metrics = CardMetrics(width: min(proxy.size.width * 0.17, proxy.size.height * 0.26))
            ZStack {
                Theme.felt
                VStack(spacing: metrics.width * 0.22) {
                    HStack(spacing: metrics.width * 0.16) {
                        ForEach(0..<4, id: \.self) { index in
                            if index == 1 {
                                CardView(Card(.ace, .hearts), isFaceUp: true, metrics: metrics)
                            } else {
                                RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous)
                                    .strokeBorder(.primary.opacity(0.25), lineWidth: 1.5)
                                    .frame(width: metrics.width, height: metrics.height)
                            }
                        }
                    }
                    ZStack(alignment: .top) {
                        ForEach(Array([Card(.nine, .spades), Card(.eight, .diamonds), Card(.seven, .clubs)].enumerated()),
                                id: \.element) { index, card in
                            CardView(card, isFaceUp: true, metrics: metrics)
                                .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                                .offset(y: CGFloat(index) * metrics.openStep)
                        }
                    }
                    .padding(.bottom, 2 * metrics.openStep)
                }
            }
        }
    }
}
