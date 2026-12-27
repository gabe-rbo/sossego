import AlvaraRules
import ChimeKit
import PlanKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum AlvaraModule: GameModule {
    public static let info = GameInfo(
        id: "alvara",
        title: "Alvará",
        tagline: "Faça de um povoado uma metrópole.",
        family: .action,
        rules: [
            "Você é a prefeitura: traça **ruas**, marca **lotes** e paga os serviços. Quem constrói são os moradores, quando o lugar vale a pena.",
            "Um lote precisa de uma rua a até duas casas, de **luz** e de **água**. As duas correm pelas ruas, a partir das usinas e das caixas-d'água.",
            "**Moradia** procura trabalho; **comércio** e **oficinas** procuram gente. As setas na barra dizem o que está faltando.",
            "Casas crescem até o nível 3 conforme o **valor do terreno**. Água, mata, praças, escola e posto valorizam; fumaça e trânsito espantam.",
            "O **imposto** entra todo mês, e a manutenção sai. Imposto alto espanta gente.",
            "Três meses seguidos no vermelho trazem uma **intervenção**: o Estado paga a dívida e fixa o imposto em 14% por seis meses. "
                + "Com a falência ligada, o mandato acaba.",
            "Cada marco de população traz uma verba e novas obras. Os moradores também fazem **pedidos**, com prêmio e sem prazo.",
        ],
        controls: [
            "Escolha a obra na barra ou pela tecla dela e **arraste**: a rua faz um L, e os lotes enchem um retângulo. O preço aparece antes de soltar.",
            "O **botão direito** demole, e **B** também. **Z** desfaz a última obra e devolve o dinheiro, por alguns dias.",
            "Com a **mão** (H ou Esc), arraste para passear e pare sobre um lote para saber por que ele não cresce.",
            "**M** passa pelos mapas de luz, água, valor, fumaça, trânsito, escola e posto. **,** e **.** mudam o imposto.",
            "Dois dedos passeiam; a pinça, a roda do mouse, **+** e **−** aproximam, e **0** mostra o mapa inteiro.",
            "Só no teclado: as **setas** movem o cursor, com Shift de cinco em cinco. **Espaço** começa e termina o traço.",
            "**P** pausa. Dá para construir com o jogo pausado.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { AlvaraScreen(store: store) }

    public static func makeArtwork() -> some View { AlvaraArtwork() }
}

private struct AlvaraScreen: View {
    @State private var session: RealtimeSession<AlvaraRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: AlvaraModule.info.id, store: store))
    }

    var body: some View {
        RealtimeScaffold(
            AlvaraModule.info, session: session, speeds: [1, 2, 4],
            caption: { state in "\(state.options.terrain.name) · \(state.options.challenge.name) · Ano \(state.month / 12 + 1), mês \(state.month % 12 + 1)" },
            result: { state, _ in
                GameResult("Fim do mandato", "A prefeitura faliu com \(quantity(state.survey.population, "morador", "moradores")), no mês \(state.month)")
            },
            board: { _, _ in AlvaraBoard(session: session, chimes: chimes) },
            optionsForm: { options in
                Picker("Terreno", selection: options.terrain) {
                    ForEach(Terrain.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Orçamento", selection: options.challenge) {
                    ForEach(Challenge.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Falência encerra o mandato", isOn: options.canFail)
                    .help("Sem isto, três meses no vermelho trazem uma intervenção do Estado")
                Text("Começar outra apaga a cidade atual.").font(.callout).foregroundStyle(Theme.quietInk)
            })
        .sounds(chimes, music: music, in: session)
    }
}

/// Um bairro pronto, com rio e avenida.
private struct AlvaraArtwork: View {
    private static let plan = [
        "^3P2+5s~~", "2323+6P~~", "+++++++##", "13E2+899~", "^211+98~~",
    ]

    private static let layout: Layout = {
        var ground = Array(repeating: Ground.plain, count: Land.count), blocks = Array(repeating: Block.empty, count: Land.count)
        var levels = Array(repeating: UInt8(0), count: Land.count)
        for (y, row) in plan.enumerated() {
            for (x, letter) in row.enumerated() {
                let cell = Land.cell(x, y)!
                switch letter {
                case "^": ground[cell] = .woods
                case "~": ground[cell] = .water
                case "+": blocks[cell] = .street
                case "#": (blocks[cell], ground[cell]) = (.street, .water)
                case "P": blocks[cell] = .park
                case "E": blocks[cell] = .school
                case "1", "2", "3": (blocks[cell], levels[cell]) = (.homes, UInt8(String(letter))!)
                case "5", "6": (blocks[cell], levels[cell]) = (.shops, UInt8(String(letter))! - 3)
                case "8", "9": (blocks[cell], levels[cell]) = (.works, UInt8(String(letter))! - 6)
                default: blocks[cell] = .shops
                }
            }
        }
        return Layout(ground: ground, blocks: blocks, levels: levels)
    }()

    var body: some View {
        Canvas { context, size in
            // O desenho cobre a capa inteira, sem passar do bairro pronto.
            let side = max(size.width / 9, size.height / 5)
            let whole = CGSize(width: side * CGFloat(Land.width), height: side * CGFloat(Land.height))
            let camera = Camera(columns: Land.width, rows: Land.height, exactly: side)
            TownView.draw(Self.layout, camera, 0..<9, 0..<5, context, whole)
        }
    }
}
