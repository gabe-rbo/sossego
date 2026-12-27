import CardCore
import CardUI
import ChimeKit
import KlondikeRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum KlondikeModule: GameModule {
    public static let info = GameInfo(
        id: "klondike",
        title: "Klondike",
        tagline: "A paciência clássica, com sete colunas e quatro fundações.",
        family: .solitaire,
        rules: [
            "Leve as 52 cartas para as **fundações**, uma por naipe, do ás ao rei.",
            "Nas colunas, empilhe em ordem decrescente e alternando vermelho e preto.",
            "Só um rei, sozinho ou com a sequência dele, ocupa uma coluna vazia.",
            "Compre do monte uma ou três cartas por vez. Quando ele acaba, o descarte volta na mesma ordem.",
            "Nem toda distribuição tem solução.",
        ],
        controls: [
            "Clique em uma carta para mandá-la ao melhor lugar, ou arraste para escolher.",
            "Clique no monte ou aperte **Espaço** para comprar.",
            "**Recolher** (tecla **R**) guarda de uma vez as cartas que com certeza não farão falta.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { KlondikeScreen(store: store) }
    public static func makeArtwork() -> some View { KlondikeArtwork() }
}

private struct KlondikeScreen: View {
    @State private var session: GameSession<KlondikeRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(game: KlondikeModule.info.id, store: store))
    }

    var body: some View {
        GameScaffold(
            KlondikeModule.info, session: session, backdrop: Theme.felt,
            caption: { state in
                let done = state.foundations.reduce(0) { $0 + $1.count }
                return "\(done) de 52 cartas guardadas"
            },
            result: { _, _ in
                GameResult("Paciência completa", "As 52 cartas estão nas fundações.", symbol: "suit.spade.fill")
            },
            board: { state in KlondikeTable(state: state, session: session, collect: collect) },
            optionsForm: { options in
                Picker("Comprar", selection: options.draw) {
                    Text("Uma carta").tag(KlondikeRules.DrawCount.one)
                    Text("Três cartas").tag(KlondikeRules.DrawCount.three)
                }
                Picker("Passadas pelo monte", selection: options.passLimit) {
                    Text("Sem limite").tag(KlondikeRules.PassLimit.unlimited)
                    Text("Uma").tag(KlondikeRules.PassLimit.one)
                    Text("Três").tag(KlondikeRules.PassLimit.three)
                }
            })
            .toolbar {
                ToolbarItem {
                    Button("Recolher", systemImage: "tray.and.arrow.down", action: collect)
                        .help("Guardar as cartas que não farão falta (R)")
                        .disabled(!session.acceptsInput || collectable.isEmpty)
                }
            }
            .sounds(chimes, music: music, in: session) { old, new in
                // Cada carta guardada sobe um pouco a nota, do ás ao rei.
                if let suit = new.foundations.indices.first(where: { new.foundations[$0].count > old.foundations[$0].count }) {
                    return .complete(step: new.foundations[suit].count / 2)
                }
                return new.passesUsed > old.passesUsed || new.stock.count > old.stock.count ? .shuffle : .card
            }
    }

    /// Cartas que podem ir para as fundações sem prejudicar o jogo, em ordem. Com tudo aberto, todas.
    private var collectable: [KlondikeRules.Move] {
        guard var state = session.state else { return [] }
        let finishing = KlondikeRules.finishingMoves(in: state)
        if !finishing.isEmpty { return finishing }
        var moves: [KlondikeRules.Move] = []
        while let move = KlondikeRules.safeAutoMove(in: state),
              let next = KlondikeRules.applying(move, to: state) {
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

private struct KlondikeTable: View {
    let state: KlondikeRules.State
    let session: GameSession<KlondikeRules>
    let collect: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            let layout = KlondikeLayout(state: state, available: proxy.size)
            CardTable(
                metrics: layout.metrics,
                placements: layout.placements,
                zones: layout.zones,
                lift: { card in
                    guard let run = KlondikeRules.run(startingAt: card, in: state) else { return [] }
                    return Array(state.cards(in: run.source).suffix(run.count))
                },
                canDrop: { cards, pile in
                    cards.first.map { KlondikeRules.destinations(forRunAt: $0, in: state).contains(pile) } ?? false
                },
                onDrop: { cards, pile in
                    guard let lead = cards.first, let run = KlondikeRules.run(startingAt: lead, in: state) else { return }
                    session.play(.move(from: run.source, to: pile, count: run.count))
                },
                onTapCard: tap,
                onTapZone: { if $0 == .stock { drawOrRecycle() } })
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(.space) { drawOrRecycle(); return .handled }
        .onKeyPress("r") { collect(); return .handled }
    }

    private func drawOrRecycle() {
        session.play(state.stock.isEmpty ? .recycle : .draw)
    }

    private func tap(_ card: Card) {
        if state.stock.contains(card) { return drawOrRecycle() }
        // Carta já guardada só volta se for arrastada.
        guard let run = KlondikeRules.run(startingAt: card, in: state) else { return }
        if case .foundation = run.source { return }
        if let move = KlondikeRules.bestMove(forRunAt: card, in: state) { session.play(move) }
    }
}

/// Geometria da mesa: monte, descarte e fundações em cima; sete colunas embaixo.
struct KlondikeLayout {
    private(set) var metrics: CardMetrics
    private(set) var placements: [CardPlacement] = []
    private(set) var zones: [CardZone<KlondikeRules.Pile>] = []

    init(state: KlondikeRules.State, available: CGSize) {
        let columns = CGFloat(KlondikeRules.columnCount)
        let gapRatio: CGFloat = 0.22
        // A altura reserva espaço para uma coluna de tamanho comum; as maiores se apertam.
        metrics = CardMetrics(width: min(
            available.width / (columns + (columns - 1) * gapRatio), available.height / 5.7, 132))
        let gap = metrics.width * gapRatio
        let left = (available.width - columns * metrics.width - (columns - 1) * gap) / 2
        func x(_ column: Int) -> CGFloat { left + CGFloat(column) * (metrics.width + gap) }
        func slot(_ x: CGFloat, _ y: CGFloat) -> CGRect { CGRect(origin: CGPoint(x: x, y: y), size: metrics.size) }

        let canRecycle = !state.waste.isEmpty && KlondikeRules.applying(.recycle, to: state) != nil
        zones.append(CardZone(
            .stock, frame: slot(x(0), 0),
            symbol: state.stock.isEmpty ? (canRecycle ? "arrow.counterclockwise" : "xmark") : nil,
            label: canRecycle ? "Monte vazio, virar o descarte" : "Monte"))
        placements += state.stock.map { CardPlacement($0, at: CGPoint(x: x(0), y: 0), isFaceUp: false) }

        let fanned = state.options.draw == .three ? min(3, state.waste.count) : min(1, state.waste.count)
        for (index, card) in state.waste.enumerated() {
            let step = max(0, index - (state.waste.count - fanned))
            placements.append(CardPlacement(card, at: CGPoint(x: x(1) + CGFloat(step) * metrics.openStep, y: 0)))
        }

        for suit in Suit.allCases {
            let origin = CGPoint(x: x(3 + suit.rawValue), y: 0)
            zones.append(CardZone(
                .foundation(suit), frame: slot(origin.x, 0), symbol: suit.symbolName,
                label: "Fundação de \(suit.name)"))
            placements += state.foundation(suit).map { CardPlacement($0, at: origin) }
        }

        let top = metrics.height + gap * 1.4
        for (index, column) in state.tableau.enumerated() {
            let steps = CGFloat(column.faceDown.count) * metrics.closedStep
                + CGFloat(max(0, column.faceUp.count - 1)) * metrics.openStep
            let room = available.height - top - metrics.height
            let squeeze = steps > room && steps > 0 ? max(0.2, room / steps) : 1
            var y = top
            for card in column.faceDown {
                placements.append(CardPlacement(card, at: CGPoint(x: x(index), y: y), isFaceUp: false))
                y += metrics.closedStep * squeeze
            }
            for card in column.faceUp {
                placements.append(CardPlacement(card, at: CGPoint(x: x(index), y: y)))
                y += metrics.openStep * squeeze
            }
            zones.append(CardZone(
                .tableau(index),
                frame: CGRect(x: x(index), y: top, width: metrics.width, height: max(metrics.height, available.height - top)),
                label: "Coluna \(index + 1)"))
        }
    }
}

private struct KlondikeArtwork: View {
    var body: some View {
        GeometryReader { proxy in
            let metrics = CardMetrics(width: proxy.size.width * 0.24)
            ZStack {
                Theme.felt
                ForEach(Array([Card(.king, .spades), Card(.queen, .hearts), Card(.jack, .clubs)].enumerated()),
                        id: \.element) { index, card in
                    CardView(card, isFaceUp: true, metrics: metrics)
                        .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                        .rotationEffect(.degrees(Double(index - 1) * 10), anchor: .bottom)
                        .offset(x: CGFloat(index - 1) * metrics.width * 0.88, y: metrics.height * 0.06)
                }
            }
        }
    }
}
