import AzulejariaRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum AzulejariaModule: GameModule {
    public static let info = GameInfo(
        id: "azulejaria",
        title: "Azulejaria",
        tagline: "Monte uma fábrica de azulejos que trabalha sozinha.",
        family: .action,
        rules: [
            "**Olarias** tiram barro e pigmento das jazidas. **Esteiras** levam tudo até o **depósito**, no meio da planta.",
            "Cada **encomenda** pede uma quantidade de uma peça. Ao entregá-la, você ganha uma ferramenta nova ou uma encomenda mais difícil.",
            "A **serra** corta a peça ao meio, o **torno** gira, a **prensa** junta ou empilha, o **esmalte** pinta e o **misturador** faz cores novas.",
            "O depósito aceita qualquer peça e paga **moedas** por ela, em dobro pelas da encomenda. Pigmento puro não vale nada.",
            "Com moedas você melhora as esteiras, as olarias e as máquinas.",
            "Não há derrota nem pressa. Construir é de graça, e apagar também: só se perde o que estava em cima. "
                + "Depois das \(Order.campaign.count) encomendas da história, vêm outras, sorteadas, sem fim.",
        ],
        controls: [
            "Escolha a ferramenta na barra ou pelos **números**. **R** gira, e **Q** copia a máquina sob o ponteiro.",
            "**Arraste** a esteira de uma ponta à outra: ela vira com a mão, se liga às pontas e, com o túnel liberado, passa por baixo do que cruzar. "
                + "Voltar sobre o traço o encurta.",
            "O **botão direito** apaga, e **B** pega a borracha. **Z** desfaz a última obra e **Shift Z** refaz.",
            "Com a **mão** (H ou Esc), arraste para passear e pare sobre uma casa para saber o que há nela. "
                + "Dois dedos também passeiam; a pinça, a roda do mouse, **+** e **−** aproximam, e **0** mostra a planta inteira.",
            "Só no teclado: as **setas** movem o cursor, com Shift de cinco em cinco. **Espaço** constrói; com a esteira, começa e termina o traço.",
            "**P** pausa. Dá para construir com o jogo pausado.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { AzulejariaScreen(store: store) }

    public static func makeArtwork() -> some View { AzulejariaArtwork() }
}

private struct AzulejariaScreen: View {
    @State private var session: RealtimeSession<AzulejariaRules>
    @State private var chimes = Chimes()
    @AppStorage("azulejaria-som") private var hasSound = false

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: AzulejariaModule.info.id, store: store))
    }

    var body: some View {
        RealtimeScaffold(
            AzulejariaModule.info, session: session, speeds: [1, 2, 4],
            caption: { state in
                state.isInCampaign ? "Encomenda \(state.completed + 1) de \(Order.campaign.count) · Demanda \(state.options.demand.name.lowercased())"
                    : "Encomenda \(state.completed + 1) · " + (state.options.isFree ? "Oficina livre" : "Sem fim")
            },
            result: { _, _ in GameResult("Fim", "") },
            board: { _, _ in AzulejariaBoard(session: session, chimes: chimes) },
            optionsForm: { options in
                Picker("Demanda", selection: options.demand) {
                    ForEach(Demand.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Oficina livre", isOn: options.isFree)
                    .help("Todas as ferramentas desde o começo, com encomendas sorteadas")
                Text("Começar outra apaga a fábrica atual.").font(.callout).foregroundStyle(.secondary)
            })
        .toolbar {
            ToolbarItem {
                Toggle("Som", systemImage: hasSound ? "speaker.wave.2" : "speaker.slash", isOn: $hasSound)
                    .help(hasSound ? "Desligar o som" : "Ligar o som")
            }
        }
        .onChange(of: hasSound, initial: true) { chimes.isEnabled = hasSound }
        .onDisappear { chimes.rest() }
    }
}

/// Um pedaço de fábrica com azulejos prontos.
private struct AzulejariaArtwork: View {
    private static let tiles: [Tile] = ["P1P1P1P1", "A2Q4A2Q4", "Q7E2Q7E2", "P5A2P5A2/E2--E2--", "E1E1E1E1/P4P4P4P4", "A3P6A3P6"]

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.floor))
            let cell = size.height / 3, columns = Int((size.width / cell).rounded(.up)) + 1, y = cell
            for column in -1..<columns {
                BeltArt.draw(sides: [2], facing: 0, in: CGRect(x: CGFloat(column) * cell, y: y, width: cell, height: cell), context)
            }
            // Peças enfileiradas, e uma prensa e um esmalte ao lado da linha.
            let side = cell * 0.62
            for index in 0..<columns + 1 {
                let x = (CGFloat(index) + 0.1) * cell
                TileArt.draw(Self.tiles[index % Self.tiles.count], in: CGRect(x: x, y: y + (cell - side) / 2, width: side, height: side), context)
            }
            let machines: [(Machine, Int, CGFloat, CGFloat)] = [(.pottery, 1, 0.5, 0), (.glazer, 1, 2, 0), (.press, 3, 1.25, 2), (.lathe, 3, 3.2, 2)]
            for (machine, facing, x, row) in machines {
                MachineArt.draw(machine, facing: facing, deposit: machine == .pottery ? .clay(motif: 1) : nil,
                                in: CGRect(x: x * cell, y: row * cell, width: cell, height: cell), context)
            }
        }
    }
}
