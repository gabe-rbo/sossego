import ChimeKit
import GamaoRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum GamaoModule: GameModule {
    public static let info = GameInfo(
        id: "gamao",
        title: "Gamão",
        tagline: "Leve as 15 peças para casa e retire antes do adversário.",
        family: .board,
        rules: [
            "Vence o jogo quem **retirar as 15 peças** primeiro. As claras andam da casa 24 até a 1; as escuras, no sentido contrário.",
            "No começo, cada lado rola um dado. Quem tirar mais sai jogando com os dois números.",
            "Cada dado move uma peça aquele número de casas. A mesma peça pode usar os dois. **Dados iguais** valem quatro movimentos.",
            "Uma peça não pode parar em casa com **duas ou mais** peças adversárias. Se a casa tiver só uma, ela é capturada e vai para a barra.",
            "Quem tem peça na **barra** precisa colocá-la de volta antes de mover outra. Ela entra pelas seis últimas casas do adversário (de 24 a 19, para as claras).",
            "Para **retirar**, todas as suas peças precisam estar nas seis últimas casas. Um dado maior que o necessário retira a peça mais atrasada.",
            "É obrigatório usar o maior número de dados possível. Se der para usar só um dos dois, vale o maior.",
            "**Gammon** (o outro não retirou nenhuma) vale 2 pontos. **Backgammon** (além disso, ainda tem peça na barra ou entre as seis últimas casas do vencedor) vale 3.",
            "**Dado de dobrar** (opcional): antes de rolar, você pode propor dobrar o valor do jogo. O outro aceita ou desiste. Só quem aceitou pode dobrar de novo.",
            "**Regra de Crawford:** quando alguém fica a um ponto de vencer a partida, o jogo seguinte é sem o dado de dobrar.",
        ],
        controls: [
            "Clique em uma peça e depois no destino, ou arraste. O destino pode somar os dados.",
            "**Duplo clique** na peça usa o maior dado possível.",
            "**Espaço** rola os dados, passa a vez ou começa o próximo jogo.",
            "**Setas** escolhem a peça e o destino, **Return** confirma e **Esc** desmarca.",
            "**D** dobra. Quando dobrarem, **A** aceita e **R** desiste.",
            "Em **Ajustes do gamão**, na barra de ferramentas: rolar os dados sozinho e mostrar destinos.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { GamaoScreen(store: store) }
    public static func makeArtwork() -> some View { GamaoArtwork() }
}

enum GamaoSettings {
    static let autoRoll = "gamao.autoRoll"
    static let showsTargets = "gamao.showsTargets"
}

private struct GamaoScreen: View {
    @State private var session: GameSession<GamaoRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)
    @AppStorage(GamaoSettings.autoRoll) private var rollsAlone = false
    @AppStorage(GamaoSettings.showsTargets) private var showsTargets = true

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: GamaoModule.info.id, store: store,
            computer: .players(pause: .milliseconds(500)) { state, _ in
                guard case .computer(let level) = state.opponent, let seat = state.computerSeat else { return [:] }
                return [seat: GamaoComputer(level: level)]
            }))
    }

    var body: some View {
        GameScaffold(
            GamaoModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in GamaoTable(state: state, session: session).id(session.match?.seed) },
            optionsForm: { GamaoOptionsForm(options: $0) })
            .toolbar {
                ToolbarItem {
                    Menu("Ajustes do gamão", systemImage: "slider.horizontal.3") {
                        Toggle("Rolar os dados sozinho", isOn: $rollsAlone)
                        Toggle("Mostrar destinos", isOn: $showsTargets)
                    }
                    .help("Ajustes do gamão")
                }
            }
            .sounds(chimes, music: music, in: session, seat: session.state?.computerSeat.map { Seat(1 - $0.index) }, cue: cue)
    }

    /// O som de uma jogada, só com o que está à vista de quem joga neste Mac.
    private func cue(_ old: GamaoRules.State, _ new: GamaoRules.State) -> Cue? {
        if new.phase == .between, old.phase != .between {
            return .complete(step: new.lastEnd?.winner == .light || new.computerSeat == nil ? 4 : 0)
        }
        if new.trace.count > old.trace.count { return new.trace.last?.isHit == true ? .capture : .stone }
        if new.phase == .doubled || old.phase == .doubled { return .turn }
        return !new.dice.isEmpty && new.phase != .rolling && (old.phase == .rolling || old.phase == .between) ? .dice : nil
    }

    private func caption(_ state: GamaoState) -> String {
        var parts = [GamaoText.match(state)]
        if let name = RoomNames.opponent { parts.append("contra \(name)") } else if let level = state.opponent.level { parts.append(level.name) }
        return parts.joined(separator: " · ")
    }

    private func result(_ state: GamaoState, _: GameOutcome) -> GameResult {
        guard let winner = state.winner, let end = state.lastEnd else { return GameResult("Fim da partida", "") }
        let score = "\(GamaoText.kind(end.kind)), \(GamaoText.points(end.points))"
        let message = "Último jogo: \(score). Placar \(state.score[0]) × \(state.score[1])."
        if state.computerSeat == nil {
            return GameResult("Vitória das \(winner.name.lowercased())", message, symbol: "crown.fill")
        }
        return winner == .light
            ? GameResult("Você venceu", message, symbol: "crown.fill")
            : GameResult("Você perdeu", message, symbol: "flag.fill")
    }
}

struct GamaoOptionsForm: View {
    @Binding var options: GamaoRules.Options
    @State private var showsRules = false

    var body: some View {
        OpponentPicker($options.opponent)
        Picker("Partida até", selection: $options.scoring.target) {
            ForEach(GamaoRules.targets, id: \.self) { Text(GamaoText.points($0)).tag($0) }
        }
        // Em um popover próprio: a janela de opções não cresce depois de aberta.
        LabeledContent("Regras") {
            Button("Ajustar…") { showsRules = true }
                .popover(isPresented: $showsRules, arrowEdge: .leading) { GamaoRulesForm(scoring: $options.scoring) }
        }
    }
}

struct GamaoRulesForm: View {
    @Binding var scoring: GamaoRules.Scoring

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Regras").font(.headline)
            Form {
                Toggle("Gammon e backgammon valem mais", isOn: $scoring.countsGammons)
                Toggle("Dado de dobrar", isOn: $scoring.usesCube)
                    .disabled(scoring.target == 1)
                Toggle("Regra de Crawford", isOn: $scoring.usesCrawford)
                    .disabled(!scoring.usesCube || scoring.target == 1)
            }
            .formStyle(.columns)
            .fixedSize()
            if scoring.target == 1 {
                Text("O dado de dobrar precisa de partidas com mais de 1 ponto.")
                    .font(.subheadline).foregroundStyle(Theme.quietInk)
            }
        }
        .padding(16)
    }
}
