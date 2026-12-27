import ArcadeKit
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI
import VaivemRules

public enum VaivemModule: GameModule {
    public static let info = GameInfo(
        id: "vaivem",
        title: "Vaivém",
        tagline: "Abra ruas entre casas e comércios antes que os pedidos se acumulem.",
        family: .action,
        rules: [
            "Cada comércio recebe pedidos, que aparecem como **caixas**. Os carros das casas da **mesma cor e figura** vão buscá-las "
                + "sozinhos, desde que haja rua.",
            "Um comércio guarda **7 caixas**. Acima disso, o anel vermelho começa a encher; completo, a partida acaba. "
                + "Ele esvazia quando as caixas diminuem.",
            "Cada casa de rua usa **um ladrilho**, e sobre a água usa **três**. Apagar devolve tudo. Construções novas trazem alguns.",
            "Cada entrega paga **uma moeda**. Gaste quando quiser em ladrilhos, rotatórias e viadutos. Cada compra encarece a próxima.",
            "**Cruzamentos** atrasam: os carros freiam e esperam a vez. Ruas separadas para cada cor, rotatórias e viadutos desafogam.",
            "Faça entregas o bastante para ganhar bronze, prata e ouro. Cada região e cada ritmo têm o seu recorde.",
        ],
        controls: [
            "**Arraste** para abrir uma rua. Voltar sobre o traço desfaz. Uma casa tem uma saída só: puxe outra rua até ela para trocar.",
            "Arraste com o **botão direito**, ou use a **borracha**, para apagar. Dá para mexer em tudo com o jogo pausado.",
            "**L** compra ladrilhos, **R** põe uma rotatória em um cruzamento e **V** ergue um viaduto entre duas ruas.",
            "**D** volta a desenhar, **B** pega a borracha, **P** pausa.",
            "Só no teclado: as **setas** movem o cursor, com **Q**, **E**, **Z** e **C** nas diagonais. **Espaço** baixa e levanta o lápis, "
                + "e **X** apaga.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { VaivemScreen(store: store) }

    public static func makeArtwork() -> some View { VaivemArtwork() }
}

private struct VaivemScreen: View {
    @State private var session: RealtimeSession<VaivemRules>
    @State private var chimes = Chimes()
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    @AppStorage("vaivem-som") private var hasSound = false
    private let records: ScoreRecords

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: VaivemModule.info.id, store: store))
        records = ScoreRecords(game: VaivemModule.info.id, store: store)
    }

    var body: some View {
        RealtimeScaffold(
            VaivemModule.info, session: session, speeds: [1, 2, 3],
            caption: { state in "\(state.region.name) · " + (state.options.isEndless ? "Sem fim" : state.options.pace.name) },
            result: result,
            board: { _, _ in VaivemBoard(session: session, chimes: chimes) },
            optionsForm: { options in
                Picker("Região", selection: options.region) {
                    ForEach(Region.all.indices, id: \.self) { Text(Region.all[$0].name).tag($0) }
                }
                Picker("Ritmo", selection: options.pace) {
                    ForEach(Pace.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Sem fim", isOn: options.isEndless)
                    .help("Nenhum comércio fecha. Não conta para recordes.")
                if let mode = options.wrappedValue.recordMode {
                    LabeledContent("Recorde", value: quantity(records.best(mode), "entrega", "entregas"))
                }
            })
        .toolbar {
            ToolbarItem {
                Toggle("Som", systemImage: hasSound ? "speaker.wave.2" : "speaker.slash", isOn: $hasSound)
                    .help(hasSound ? "Desligar o som" : "Ligar o som")
            }
        }
        .onChange(of: hasSound, initial: true) { chimes.isEnabled = hasSound }
        .onDisappear { chimes.rest() }
        .onChange(of: session.isPreparing, initial: true) { if !session.isPreparing { readRecord() } }
        .onChange(of: session.status) {
            guard session.status.isFinished, let state = session.run?.state, let mode = state.options.recordMode else {
                return readRecord()
            }
            records.submit(state.delivered, mode: mode)
        }
    }

    private func readRecord() { best = session.options.recordMode.map(records.best) ?? 0 }

    private func result(_ state: VaivemState, _ outcome: GameOutcome) -> GameResult {
        let medal = [nil, "Bronze", "Prata", "Ouro"][state.medals]
        let place = state.closedShop.map { Trade.name(state.shops[$0].kind) } ?? ""
        let score = "\(place): caixas demais. Você fez \(quantity(state.delivered, "entrega", "entregas")) em \(state.seconds / 60) min."
        let isRecord = state.delivered > best
        return GameResult(
            isRecord ? "Novo recorde!" : medal.map { "\($0)!" } ?? "O trânsito parou",
            score + (isRecord ? medal.map { " Medalha de \($0.lowercased())." } ?? "" : best > 0 ? " O recorde é \(best)." : ""),
            symbol: state.medals > 0 || isRecord ? "trophy.fill" : "car.2.fill")
    }
}

/// Um bairro no meio da partida.
private struct VaivemArtwork: View {
    /// Liga cada casa ao comércio da sua cor pelo caminho mais curto em terra.
    private static let sample: VaivemState? = {
        guard var state = try? VaivemRules.newGame(options: .init(region: 0), seed: 9) else { return nil }
        // Para em um momento com carros na rua.
        while state.clock < 60 * 84 || state.clock < 60 * 100 && state.cars.filter({ $0.cell != nil }).count < 5 {
            if state.clock % 60 == 0 { connect(&state) }
            VaivemRules.tick(&state)
        }
        return state
    }()

    private static func connect(_ state: inout VaivemState) {
        for home in state.homes where state.roads[home.cell] == 0 {
            guard let gate = state.shops.filter({ $0.kind == home.kind }).map(\.gate)
                .min(by: { Hex.distance($0, home.cell) < Hex.distance($1, home.cell) }) else { continue }
            var came = [gate: gate], front = [gate]
            while came[home.cell] == nil, !front.isEmpty {
                let cell = front.removeFirst()
                for side in 0..<6 {
                    guard let next = Hex.neighbor(cell, side), came[next] == nil, state.region.ground[next] == .land,
                          !state.isBuilt[next] || next == home.cell else { continue }
                    came[next] = cell
                    front.append(next)
                }
            }
            var cell = home.cell
            while let next = came[cell], next != cell {
                _ = VaivemRules.apply(.link(cell, next), to: &state)
                cell = next
            }
        }
    }

    var body: some View {
        Canvas { context, size in
            guard let state = Self.sample else { return }
            // Preenche o cartão inteiro, cortando o que sobra.
            let width = max(size.width, size.height * Hex.width / Hex.height), field = CGSize(width: width, height: width * Hex.height / Hex.width)
            let camera = Camera(fieldWidth: width, viewWidth: 13)
            context.translateBy(x: (size.width - field.width) / 2, y: (size.height - field.height) / 2)
            Scenery.all[0].draw(in: context, size: field, camera: camera)
            RoadsView(state: state, camera: camera).draw(in: context)
            CarsDrawing(state: state, camera: camera, ahead: 0).draw(in: context)
            for (building, _) in Building.all(state, settled: true) { building.draw(in: context, camera: camera) }
            OrdersView(state, camera: camera).draw(in: context)
        }
    }
}
