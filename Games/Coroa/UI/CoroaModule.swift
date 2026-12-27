import ChimeKit
import CoroaRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum CoroaModule: GameModule {
    public static let info = GameInfo(
        id: "coroa",
        title: "A Coroa Partida",
        tagline: "Um RPG clássico: vilas, masmorras, lutas por turnos e um rei para acordar.",
        family: .adventure,
        rules: [
            "O feiticeiro Nerval partiu a coroa do rei em **três pedaços**. Ache os três, cada um com um guardião, e "
                + "enfrente Nerval no castelo dele.",
            "Fora das vilas, monstros aparecem **pelo caminho**. Nas matas, mais ainda.",
            "Na batalha, quem tem mais **agilidade** age mais vezes. A ordem aparece no alto.",
            "Cada monstro pode ter uma **fraqueza**: fogo, gelo, raio ou luz. As pessoas das vilas dão pistas.",
            "Vencer dá **experiência** e moedas. Ao subir de nível, todos ficam mais fortes e aprendem técnicas.",
            "Nas vilas, compre equipamento e durma na **pousada**. As fontes das masmorras também recuperam o grupo.",
            "Se todos caírem, o grupo acorda no **último lugar onde descansou**, sem metade das moedas. Na dificuldade "
                + "Tranquila, não perde nenhuma. A experiência fica.",
            "A partida fica guardada sozinha o tempo todo.",
        ],
        controls: [
            "**Setas** ou **WASD** andam. **Espaço** ou **Return** fala, abre baús, puxa alavancas e confirma.",
            "**M** ou **Esc** abre o menu, com bolsa, técnicas, equipamento e viagem. **Esc** volta.",
            "Com o mouse, **clique** aonde quer ir ou em quem quer falar.",
            "Na batalha, clicar em um monstro ataca. **Espaço** pula a animação.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { CoroaScreen(store: store) }

    public static func makeArtwork() -> some View { CoroaArtwork() }
}

private struct CoroaScreen: View {
    @State private var session: GameSession<CoroaRules>
    @State private var chimes = Chimes()
    @AppStorage("coroa-som") private var hasSound = false

    private let store: SaveStore

    init(store: SaveStore) {
        self.store = store
        _session = State(initialValue: GameSession(game: CoroaModule.info.id, store: store))
    }

    var body: some View {
        GameScaffold(
            CoroaModule.info, session: session,
            caption: { state in "\(state.shards) de 3 pedaços · \(state.difficulty.name.lowercased())" },
            result: { state, _ in
                GameResult("Montalva está salva!",
                           "Nível \(state.party[0].level), \(counted(state.battles, "batalha", "batalhas")). O reino espera quando vocês quiserem voltar.",
                           symbol: "crown.fill")
            },
            board: { state in CoroaBoard(state: state, session: session, chimes: chimes) },
            optionsForm: { options in
                if !session.status.isFinished, let journey = session.options.journey {
                    Picker("Aventura", selection: Binding {
                        options.wrappedValue.journey != nil
                    } set: { continues in
                        options.wrappedValue.journey = continues ? journey : nil
                    }) {
                        Text("Continuar").tag(true)
                        Text("Do início").tag(false)
                    }
                    .pickerStyle(.segmented)
                }
                Picker("Dificuldade", selection: options.difficulty) {
                    ForEach(CoroaOptions.Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Picker("Monstros no caminho", selection: options.encounters) {
                    ForEach(CoroaOptions.Encounters.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                Text(note(options.wrappedValue)).font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: 260, alignment: .leading)
            })
        .toolbar {
            ToolbarItem {
                Toggle("Som", systemImage: hasSound ? "speaker.wave.2" : "speaker.slash", isOn: $hasSound)
                    .help(hasSound ? "Desligar o som" : "Ligar o som")
            }
        }
        .onChange(of: session.status.isFinished) { hadEnded, hasEnded in
            if hasEnded {
                // As opções ainda trazem a entrada do último andar; quem voltar depois começa do início.
                store.saveOptions(fresh(session.options), for: CoroaModule.info.id, rulesVersion: CoroaRules.rulesVersion)
            } else if hadEnded, session.options.journey != nil, session.match?.entries.isEmpty == true {
                // "Jogar de novo" repete as mesmas opções. Desfazer a última conversa também sai do fim, mas guarda as jogadas.
                session.newGame(options: fresh(session.options))
            }
        }
        .onChange(of: hasSound, initial: true) { chimes.isEnabled = hasSound }
        .onDisappear { chimes.rest() }
    }

    private func fresh(_ options: CoroaOptions) -> CoroaOptions {
        CoroaOptions(difficulty: options.difficulty, encounters: options.encounters)
    }

    private func note(_ options: CoroaOptions) -> String {
        if session.status.isFinished { return "Uma aventura nova, do início." }
        if let journey = options.journey {
            return "Volta para a entrada de \(journey.state.spot.place.name), com o que o grupo tinha ao chegar."
        }
        return "A aventura que está em andamento será apagada."
    }
}
