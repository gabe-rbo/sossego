import ChimeKit
import Foundation
import MutiraoRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum MutiraoModule: GameModule {
    public static let info = GameInfo(
        id: "mutirao",
        title: "Mutirão",
        tagline: "Todos do mesmo lado: ache quatro curas antes que as doenças tomem o país.",
        family: .board,
        rules: [
            "Todo mundo joga junto. Vocês **vencem** ao achar as quatro curas. **Perdem** com 8 surtos, com mais de 24 casos de uma doença ou se faltar carta para comprar.",
            "Cada um tem um **ofício**, com um poder só dele. As mãos são abertas.",
            "Na sua vez, faça até **quatro ações**: andar por uma ligação; voar gastando a carta do destino, ou a da cidade em que está; ir de posto a posto; **tratar** um caso; erguer um **posto** gastando a carta da cidade; passar ou pegar a carta da cidade em que os dois estão.",
            "Para achar uma **cura**, vá a um posto e gaste **cinco cartas** da mesma cor. Depois disso, tratar essa doença limpa a cidade toda. Sem nenhum caso, ela acaba de vez.",
            "Depois das ações, compre duas cartas. O limite é de sete na mão.",
            "No fim da vez vem o **contágio**: algumas cidades ganham um caso. O quarto caso em uma cidade vira um **surto**, que leva um caso a cada vizinha.",
            "A carta de **epidemia** põe três casos em uma cidade nova, acelera o contágio e devolve ao topo dele as cidades que já adoeceram.",
            "As **ajudas** não gastam ação e servem na sua vez ou para não passar do limite.",
        ],
        controls: [
            "Clique em uma cidade azulada para ir até lá, e em qualquer outra para ver como chegar. Os botões mostram o que dá para fazer onde você está.",
            "Clique em uma ajuda da sua mão para usá-la.",
            "Teclado: **setas** escolhem a cidade e **Return** vai até ela. **V** voa com a carta do destino, **F** com a de onde está e **L**, para o piloto, com outra.",
            "**T** trata (ou **1 a 4**, com mais de uma doença), **C** acha a cura, **P** ergue um posto, **G** passa cartas, **A** escolhe uma ajuda e **Espaço** compra e segue.",
            "**I** mostra o que pode sair no contágio. Na janela estreita, **M** troca o mapa pelas cartas de todos.",
            "O círculo vermelho marca uma cidade à beira de um surto. Se for cheio, ela pode sair no próximo contágio.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { MutiraoScreen(store: store) }
    public static func makeArtwork() -> some View { MutiraoArtwork() }
}

/// O parceiro, com tempo para a mesa ver cada passo.
private struct PacedPartner: ComputerPlayer {
    typealias Rules = MutiraoRules

    let player = MutiraoPartner()

    func chooseMove(
        from observation: MutiraoRules.Observation, seat: Seat, random: inout SeededGenerator
    ) throws -> MutiraoRules.Move {
        let move = try player.chooseMove(from: observation, seat: seat, random: &random)
        let steps = switch move {
        case .infect: 26
        case .draw: 12
        default: 6
        }
        for _ in 0..<steps {
            try Task.checkCancellation()
            Thread.sleep(forTimeInterval: 0.05)
        }
        return move
    }
}

private struct MutiraoScreen: View {
    @State private var session: GameSession<MutiraoRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.porch)

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: MutiraoModule.info.id, store: store,
            computer: .players(pause: .milliseconds(350)) { _, options in
                guard options.partners == .computer else { return [:] }
                return Dictionary(uniqueKeysWithValues: (1..<options.players).map {
                    (Seat($0), PacedPartner() as any ComputerPlayer<MutiraoRules>)
                })
            }))
    }

    var body: some View {
        GameScaffold(
            MutiraoModule.info, session: session,
            caption: { $0.phase == .over ? "Fim da partida" : $0.turnTitle($0.turn) }, result: result,
            board: { state in
                MutiraoTableView(state: state, canPlay: session.acceptsInput && MutiraoRules.seatToMove(in: state) == Seat(0), play: { session.play($0) })
                    .id(session.match?.seed)
            },
            optionsForm: { MutiraoOptionsForm(options: $0) })
            .sounds(chimes, music: music, in: session, seat: Seat(0), cue: cue)
    }

    private func cue(_ old: MutiraoRules.State, _ new: MutiraoRules.State) -> Cue? {
        guard new.log.count > old.log.count else { return nil }
        let events = new.log[old.log.count...]
        if events.contains(where: { if case .outbreak = $0 { true } else if case .epidemic = $0 { true } else { false } }) { return .capture }
        if events.contains(where: { if case .cured = $0 { true } else { false } }) { return .complete(step: new.remedies.count { $0 != .none }) }
        return switch events.first {
        case .moved: .slide
        case .built: .place
        case .treated: .lift
        case .gave, .drew, .discarded, .aided: .card
        case .infected: .stone
        default: nil
        }
    }

    private func result(_ state: MutiraoRules.State, _: GameOutcome) -> GameResult {
        let cures = state.remedies.count { $0 != .none }
        let found = cures == 0 ? "Nenhuma cura foi achada." : "Vocês acharam \(quantity(cures, "cura", "curas"))."
        return switch state.ending {
        case .won: GameResult("Vocês venceram!", "As quatro curas foram achadas, com \(quantity(state.outbreaks, "surto", "surtos")) no caminho.", symbol: "heart.circle.fill")
        case .outbreaks: GameResult("Surtos demais", found, symbol: "burst.fill")
        case .cases: GameResult("Uma doença tomou o país", found, symbol: "aqi.high")
        default: GameResult("O tempo acabou", "O monte ficou sem cartas. \(found)", symbol: "hourglass")
        }
    }
}

private struct MutiraoOptionsForm: View {
    @Binding var options: MutiraoOptions

    var body: some View {
        Picker("Jogadores", selection: $options.players) {
            ForEach(Array(MutiraoOptions.playerRange), id: \.self) { Text("\($0)").tag($0) }
        }
        LevelPicker($options.level)
        if !RoomCenter.shared.isActive {
            Picker("Quem joga pelos outros", selection: $options.partners) {
                Text("Computador").tag(MutiraoOptions.Partners.computer)
                Text("Você joga por todos").tag(MutiraoOptions.Partners.person)
            }
        }
        Picker("Seu ofício", selection: $options.role) {
            Text("Sorteado").tag(Role?.none)
            ForEach(Role.allCases, id: \.self) { Text($0.name).tag(Role?.some($0)) }
        }
        Picker("Cartas de ajuda", selection: $options.aids) {
            ForEach(0...Aid.allCases.count, id: \.self) { Text("\($0)").tag($0) }
        }
        Picker("Cartas para cada cura", selection: $options.cardsToCure) {
            ForEach([4, 5], id: \.self) { Text("\($0)").tag($0) }
        }
    }
}
