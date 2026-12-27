import ArcadeKit
import BondesRules
import ChimeKit
import SuiteCore
import SuiteUI
import SwiftUI

public enum BondesModule: GameModule {
    public static let info = GameInfo(
        id: "bondes",
        title: "Bondes",
        tagline: "Trace linhas de bonde e acompanhe a cidade que não para de crescer.",
        family: .action,
        rules: [
            "Cada pessoa mostra a figura do lugar aonde quer ir e desce no primeiro ponto com essa figura. "
                + "Se for preciso, ela troca de linha no caminho.",
            "Um ponto aguenta **6 pessoas**. Lotado, o anel vermelho começa a encher; completo, a partida acaba. "
                + "Ele esvazia quando a fila diminui.",
            "Cada passageiro entregue paga **uma passagem**. Gaste quando quiser em bondes, reboques, linhas, abrigos e pontes. "
                + "Cada compra encarece a próxima do mesmo tipo.",
            "Trilho sobre a água usa uma **ponte**. Linhas que ligam os mesmos dois pontos dividem a ponte.",
            "Linhas em círculo e que passam por lugares variados costumam andar melhor.",
            "Entregue o bastante para ganhar bronze, prata e ouro. Cada cidade e cada ritmo têm o seu recorde.",
        ],
        controls: [
            "**Arraste** de um ponto a outro para criar uma linha, passando por quantos quiser. Volte ao começo para fechar o círculo.",
            "Puxe a **plaquinha numerada** para prolongar ou encolher, e o **meio de um trilho** para incluir um ponto. "
                + "**Botão direito** tira um ponto da linha.",
            "Clique em uma linha para escolhê-la. Dá para mexer em tudo com o jogo pausado.",
            "**B** bonde, **R** reboque, **A** abrigo, **O** ponte, **L** nova linha, **P** pausa.",
            "Só no teclado: **1** a **7** escolhem a linha, **setas** o ponto e **Espaço** o acrescenta ou tira da ponta. "
                + "**I** troca de ponta, **Menos** recolhe um bonde e **Apagar** remove a linha.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { BondesScreen(store: store) }

    public static func makeArtwork() -> some View { BondesArtwork() }
}

private struct BondesScreen: View {
    @State private var session: RealtimeSession<BondesRules>
    @State private var chimes = Chimes()
    /// O recorde de antes desta partida, para saber se ela o superou.
    @State private var best = 0
    @AppStorage("bondes-som") private var hasSound = false
    private let records: ScoreRecords

    init(store: SaveStore) {
        _session = State(initialValue: RealtimeSession(game: BondesModule.info.id, store: store))
        records = ScoreRecords(game: BondesModule.info.id, store: store)
    }

    var body: some View {
        RealtimeScaffold(
            BondesModule.info, session: session, speeds: [1, 2, 3],
            caption: { state in "\(state.town.name) · " + (state.options.isEndless ? "Sem fim" : state.options.pace.name) },
            result: result,
            board: { _, _ in BondesBoard(session: session, chimes: chimes) },
            optionsForm: { options in
                Picker("Cidade", selection: options.town) {
                    ForEach(Town.all.indices, id: \.self) { Text(Town.all[$0].name).tag($0) }
                }
                Picker("Ritmo", selection: options.pace) {
                    ForEach(Pace.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Toggle("Sem fim", isOn: options.isEndless)
                    .help("A cidade nunca fecha. Não conta para recordes.")
                if let mode = options.wrappedValue.recordMode {
                    LabeledContent("Recorde", value: quantity(records.best(mode), "passageiro", "passageiros"))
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

    private func result(_ state: BondesState, _ outcome: GameOutcome) -> GameResult {
        let medal = [nil, "Bronze", "Prata", "Ouro"][state.medals]
        let place = state.closedStop.map { state.stops[$0].place.name } ?? ""
        let score = "\(place) lotou. Você levou \(quantity(state.delivered, "passageiro", "passageiros")) em \(state.seconds / 60) min."
        let isRecord = state.delivered > best
        return GameResult(
            isRecord ? "Novo recorde!" : medal.map { "\($0)!" } ?? "A cidade parou",
            score + (isRecord ? medal.map { " Medalha de \($0.lowercased())." } ?? "" : best > 0 ? " O recorde é \(best)." : ""),
            symbol: state.medals > 0 || isRecord ? "trophy.fill" : "tram.fill")
    }
}

/// Uma cidade no meio da partida.
private struct BondesArtwork: View {
    private static let sample: BondesState? = {
        guard var state = try? BondesRules.newGame(options: .init(town: 0), seed: 12) else { return nil }
        for _ in 0..<60 * 62 { BondesRules.tick(&state) }
        let around = Array(state.stops.indices.prefix(5)).sorted { a, b in
            func angle(_ index: Int) -> Double {
                let gap = state.stops[index].position - Town.center
                return atan2(gap.y, gap.x)
            }
            return angle(a) < angle(b)
        }
        _ = BondesRules.apply(.setRoute(line: 0, stops: around, isLoop: true), to: &state)
        _ = BondesRules.apply(.setRoute(line: 1, stops: [around[0], around[2]], isLoop: false), to: &state)
        _ = BondesRules.apply(.addTram(line: 0), to: &state)
        for _ in 0..<60 * 9 { BondesRules.tick(&state) }
        return state
    }()

    var body: some View {
        Canvas { context, size in
            guard let state = Self.sample else { return }
            // Preenche o cartão inteiro, cortando o que sobra.
            let width = max(size.width, size.height * Town.width / Town.height)
            let camera = Camera(fieldWidth: width, viewWidth: 13)
            let field = CGSize(width: width, height: width * Town.height / Town.width)
            context.translateBy(x: (size.width - field.width) / 2, y: (size.height - field.height) / 2)
            Scenery.all[0].draw(in: context, size: field, camera: camera)
            let network = Network(state, lines: state.lines)
            NetworkView(state: state, network: network, camera: camera, selection: nil).draw(context)
            for stop in state.stops { StopValues(stop, clock: .max / 2).draw(in: context, camera: camera) }
            TrafficDrawing(state: state, network: network, camera: camera, ahead: 0, selection: nil, cursor: nil).draw(in: context)
            QueuesView(state, network: network, camera: camera).draw(in: context)
        }
    }
}
