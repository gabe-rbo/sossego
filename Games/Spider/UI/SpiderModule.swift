import CardCore
import CardUI
import ChimeKit
import SpiderRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum SpiderModule: GameModule {
    public static let info = GameInfo(
        id: "spider",
        title: "Paciência Spider",
        tagline: "Dois baralhos, dez colunas e sequências do rei ao ás.",
        family: .solitaire,
        rules: [
            "Monte sequências do **rei ao ás do mesmo naipe**. Cada uma completa sai da mesa; são oito.",
            "Qualquer carta vai sobre outra um valor acima, de qualquer naipe. Uma coluna vazia recebe o que quiser.",
            "Só anda junta a sequência em ordem e do **mesmo naipe**.",
            "O monte distribui uma carta em cada coluna. Pela regra comum, só quando nenhuma está vazia.",
            "Jogue com 1, 2 ou 4 naipes: quanto mais, mais difícil. Nem toda distribuição tem solução.",
        ],
        controls: [
            "Clique em uma carta para mandá-la ao melhor lugar, ou arraste para escolher.",
            "Clique no monte ou aperte **D** para distribuir.",
            "**Setas** movem o cursor, **Espaço** ou **Return** pega e solta, **Esc** larga.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { SpiderScreen(store: store) }
    public static func makeArtwork() -> some View { SpiderArtwork() }
}

private struct SpiderScreen: View {
    @State private var session: GameSession<SpiderRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(game: SpiderModule.info.id, store: store))
    }

    var body: some View {
        GameScaffold(
            SpiderModule.info, session: session, backdrop: Theme.felt,
            caption: { state in
                let done = "\(state.completed.count) de \(SpiderRules.runCount) sequências"
                let suits = state.options.suits == .one ? "1 naipe" : "\(state.options.suits.rawValue) naipes"
                return "\(done) · \(suits)"
            },
            result: { _, _ in
                GameResult("Paciência completa", "As oito sequências saíram da mesa.", symbol: "suit.spade.fill")
            },
            board: { state in
                SpiderTable(state: state, canAct: session.acceptsInput, play: { session.play($0) })
            },
            optionsForm: { options in
                Picker("Naipes", selection: options.suits) {
                    Text("1, fácil").tag(SpiderRules.SuitCount.one)
                    Text("2").tag(SpiderRules.SuitCount.two)
                    Text("4, difícil").tag(SpiderRules.SuitCount.four)
                }
                Toggle("Distribuir com coluna vazia", isOn: options.dealOntoEmpty)
            })
            .sounds(chimes, music: music, in: session) { old, new in
                if new.completed.count > old.completed.count { return .complete(step: new.completed.count - 1) }
                return new.stock.count < old.stock.count ? .shuffle : .card
            }
    }
}

private struct SpiderArtwork: View {
    var body: some View {
        GeometryReader { proxy in
            let metrics = CardMetrics(width: min(proxy.size.width * 0.2, proxy.size.height * 0.4))
            ZStack {
                Theme.felt
                Canvas { context, size in
                    // Uma teia no canto, desenhada com fios e voltas.
                    let center = CGPoint(x: size.width, y: 0)
                    let reach = size.height * 0.95
                    let angles = (0...4).map { Double.pi / 2 + Double($0) * .pi / 8 }
                    func point(_ angle: Double, _ radius: Double) -> CGPoint {
                        CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                    }
                    var web = Path()
                    for angle in angles {
                        web.move(to: center)
                        web.addLine(to: point(angle, reach))
                    }
                    for ring in 1...3 {
                        let radius = reach * Double(ring) / 3.4
                        web.move(to: point(angles[0], radius))
                        for (a, b) in zip(angles, angles.dropFirst()) {
                            web.addQuadCurve(to: point(b, radius), control: point((a + b) / 2, radius * 0.86))
                        }
                    }
                    context.stroke(web, with: .color(.primary.opacity(0.22)), lineWidth: 1)
                }
                ZStack(alignment: .top) {
                    ForEach(Array([Card(.king, .spades), Card(.queen, .spades), Card(.jack, .spades),
                                   Card(.ten, .spades)].enumerated()), id: \.element) { index, card in
                        CardView(card, isFaceUp: true, metrics: metrics)
                            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                            .offset(y: CGFloat(index) * metrics.openStep)
                    }
                }
                .padding(.bottom, 3 * metrics.openStep)
            }
        }
    }
}
