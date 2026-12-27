import ChimeKit
import ShogiRules
import SuiteCore
import SuiteUI
import SwiftUI

public enum ShogiModule: GameModule {
    public static let info = GameInfo(
        id: "shogi",
        title: "Shogi",
        tagline: "O xadrez japonês, com peças que mudam de lado.",
        family: .board,
        rules: [
            "As peças claras jogam para cima e fazem o primeiro lance; as escuras jogam para baixo. Vence quem deixar o **rei** adversário sem escapatória. Quem não tem nenhum lance legal também perde.",
            "O **rei** (玉) anda uma casa em qualquer direção. A **torre** (飛) anda em linha reta e o **bispo** (角) na diagonal, quantas casas quiserem.",
            "O **ouro** (金) anda uma casa em linha reta ou para a frente na diagonal. A **prata** (銀) anda uma casa na diagonal ou para a frente.",
            "O **cavalo** (桂) pula duas casas para a frente e uma para o lado. A **lança** (香) só anda reto para a frente, quantas casas quiser, e o **peão** (歩), uma casa para a frente. Todos capturam como andam.",
            "**Promoção:** nas três linhas do fundo do adversário, ao entrar, andar ou sair, a peça pode ser virada. Peão, lança, cavalo e prata passam a andar como ouro; a torre ganha as diagonais, e o bispo, as linhas retas, uma casa. É obrigatório quando a peça não teria mais para onde ir.",
            "**Peças na mão:** o que você captura fica com você. Em vez de andar, ponha uma delas em qualquer casa vazia, sem promover.",
            "Não se pode pôr um peão na coluna em que você já tem outro não promovido, nem dar mate pondo um peão, nem pôr uma peça onde ela nunca mais andaria.",
            "A mesma posição, com as mesmas mãos e a mesma vez, pela **quarta vez** é empate. Se um dos lados só deu xeques nesse tempo, ele perde. Depois de 500 lances também é empate.",
            "**Rei que entra:** se valer, vence quem, na sua vez e fora de xeque, tiver o rei e mais dez peças nas três linhas do fundo do adversário e somar 28 pontos, ou 27 para as peças escuras. Contam essas peças e as da mão: torre e bispo valem 5, as outras 1.",
        ],
        controls: [
            "Clique em uma peça, do tabuleiro ou da sua mão, e depois no destino, ou arraste. Clicar em uma peça do adversário mostra aonde ela vai.",
            "Use as **setas** e **Espaço**; as mãos ficam nas colunas ao lado do tabuleiro. **Esc** desmarca.",
            "Ao promover, clique na peça ou aperte **P** ou **Espaço** para promover e **M** para manter.",
            "Em **Aparência**, na barra de ferramentas, escolha ideogramas ou letras e vire o tabuleiro: R rei, T torre, B bispo, O ouro, Pr prata, C cavalo, L lança, P peão. O + marca as promovidas.",
        ])

    public static func makeScreen(store: SaveStore) -> some View { ShogiScreen(store: store) }
    public static func makeArtwork() -> some View { ShogiArtwork() }
}

private struct ShogiScreen: View {
    @State private var session: GameSession<ShogiRules>
    @State private var chimes = Chimes()
    @State private var music = MusicPlayer(.felt)
    @State private var isFlipped = false
    @AppStorage(ShogiFace.key) private var face = ShogiFace.both

    init(store: SaveStore) {
        _session = State(initialValue: GameSession(
            game: ShogiModule.info.id, store: store,
            computer: .players { state, _ in
                guard case .computer(let level) = state.options.opponent, let seat = state.computerSeat else { return [:] }
                return [seat: ShogiComputer(level: level)]
            }))
    }

    var body: some View {
        GameScaffold(
            ShogiModule.info, session: session,
            caption: caption,
            result: result,
            board: { state in
                ShogiTable(state: state, session: session, bottom: isFlipped ? state.humanColor.opposite : state.humanColor)
                    .id(session.match?.seed)
            },
            optionsForm: optionsForm)
            .toolbar {
                ToolbarItem {
                    Menu("Aparência", systemImage: "eye") {
                        Picker("Peças", selection: $face) { ForEach(ShogiFace.allCases, id: \.self) { Text($0.name).tag($0) } }
                            .pickerStyle(.inline)
                        Button("Virar o tabuleiro", systemImage: "arrow.up.arrow.down") { isFlipped.toggle() }
                    }
                    .menuIndicator(.hidden)
                    .help("Peças e lado do tabuleiro")
                }
            }
            .onChange(of: session.match?.seed) { isFlipped = false }
            .sounds(chimes, music: music, in: session, seat: session.state.flatMap { $0.computerSeat == nil ? nil : $0.humanColor.seat }) { old, new in
                guard let move = new.lastMove else { return nil }
                return old.position.piece(at: move.to) == nil ? .place : .capture
            }
    }

    private func caption(_ state: ShogiState) -> String {
        if state.ending != nil { return "Fim de jogo" }
        return (state.position.isInCheck ? "Xeque · " : "") + ShogiText.turn(state)
    }

    private func result(_ state: ShogiState, _: GameOutcome) -> GameResult {
        guard let ending = state.ending, let winner = ending.winner else {
            return GameResult("Empate", state.ending == .tooLong ? "Foram \(ShogiState.limit) lances sem vencedor." : "A mesma posição apareceu quatro vezes.",
                              symbol: "equal.circle.fill")
        }
        let isHuman = winner == state.humanColor
        let reason = switch ending {
        case .entry: "O rei entrou no campo adversário com peças bastantes."
        case .perpetual: "A posição se repetiu quatro vezes só com xeques, e quem deu os xeques perde."
        default: state.position.isInCheck ? "Xeque-mate em \(state.moveCount) lances." : "O outro lado ficou sem nenhum lance."
        }
        if state.computerSeat == nil { return GameResult("Vitória das \(ShogiText.side(winner))", reason, symbol: "crown.fill") }
        return isHuman
            ? GameResult("Você venceu", reason, symbol: "crown.fill")
            : GameResult("Você perdeu", reason, symbol: "flag.fill")
    }

    @ViewBuilder private func optionsForm(_ options: Binding<ShogiRules.Options>) -> some View {
        OpponentPicker(options.opponent)
        Picker("Vantagem", selection: options.handicap) {
            ForEach(ShogiRules.Handicap.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        let hasHandicap = options.wrappedValue.handicap != .none
        if options.wrappedValue.opponent.level != nil {
            Picker(hasHandicap ? "Quem dá a vantagem" : "Quem começa", selection: options.side) {
                Text("Você").tag(ShogiRules.SideChoice.first)
                Text(RoomCenter.shared.isActive ? "O outro jogador" : "O computador").tag(ShogiRules.SideChoice.second)
                Text("Sortear").tag(ShogiRules.SideChoice.random)
            }
        }
        if hasHandicap {
            Text("Quem dá a vantagem começa sem essas peças e faz o primeiro lance.").font(.callout).foregroundStyle(Theme.quietInk)
        }
        Toggle("Rei que entra vence por pontos", isOn: options.countsEntry)
    }
}

@MainActor enum ShogiText {
    /// Entre duas pessoas no mesmo Mac, pelo tom das peças, que não muda ao virar o tabuleiro.
    static func side(_ color: ShogiColor) -> String { color == .black ? "claras" : "escuras" }

    static func turn(_ state: ShogiState) -> String {
        if state.computerSeat == nil { return "Vez das \(side(state.position.side))" }
        return state.position.side == state.humanColor ? "Sua vez" : RoomNames.opponentTurn
    }

    static func name(_ color: ShogiColor, _ state: ShogiState) -> String {
        guard let level = state.options.opponent.level else { return color == .black ? "Peças claras" : "Peças escuras" }
        return color == state.humanColor ? "Você" : RoomNames.opponent ?? "Computador, \(level.name)"
    }

    /// A peça, de onde saiu, se capturou, aonde foi e se virou: "P7g-7f", "B8hx2b+", "P*5e".
    nonisolated static func notation(_ move: ShogiMove, from position: ShogiPosition) -> String {
        if let kind = move.drop { return "\(kind.short)*\(move.to.name)" }
        guard let from = move.from, let piece = position.piece(at: from) else { return move.description }
        return piece.kind.short + from.name + (position.piece(at: move.to) == nil ? "-" : "x") + move.to.name + (move.promotes ? "+" : "")
    }
}

/// O tabuleiro e, quando a janela é larga, o painel ao lado.
private struct ShogiTable: View {
    let state: ShogiState
    let session: GameSession<ShogiRules>
    let bottom: ShogiColor

    var body: some View {
        GeometryReader { proxy in
            let panel: CGFloat = 210, gap: CGFloat = 20
            let rows = CGFloat(ShogiBoard.size.rows), columns = CGFloat(ShogiBoard.size.columns)
            // O painel só entra se o tabuleiro ficar de bom tamanho ao lado dele.
            let showsPanel = (proxy.size.width - panel - gap) / columns >= min(44, (proxy.size.height - ShogiBoard.header) / rows)
            let width = showsPanel ? proxy.size.width - panel - gap : proxy.size.width
            let cell = max(1, min(84, min(width / columns, (proxy.size.height - ShogiBoard.header) / rows)).rounded(.down))
            HStack(spacing: gap) {
                ShogiBoard(state: state, session: session, bottom: bottom, cell: cell).zIndex(1)
                if showsPanel {
                    ShogiPanel(state: state, session: session, bottom: bottom).frame(width: panel, height: cell * rows + ShogiBoard.header)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Quem joga de cada lado e a lista de lances.
private struct ShogiPanel: View {
    let state: ShogiState
    let session: GameSession<ShogiRules>
    let bottom: ShogiColor

    @State private var record = ShogiRecord()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            player(bottom.opposite)
            Divider()
            moves
            Divider()
            player(bottom)
        }
        .onChange(of: state.position, initial: true) {
            if let match = session.match { record.update(from: match) }
        }
    }

    private func player(_ color: ShogiColor) -> some View {
        let isTurn = state.ending == nil && state.position.side == color
        let count = state.position.entering(color)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                ShogiPieceView(piece: ShogiPiece(.king, color), face: .kanji, pointsUp: color == bottom).frame(width: 26, height: 26)
                Text(ShogiText.name(color, state)).font(.headline).lineLimit(1)
                if isTurn { Image(systemName: "circle.fill").font(.caption2).foregroundStyle(Theme.selection).accessibilityLabel("tem a vez") }
            }
            if state.options.countsEntry, count.isInside {
                Text("Rei no campo adversário: \(count.pieces) peças, \(count.points) pontos").font(.callout).foregroundStyle(Theme.quietInk)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var moves: some View {
        let count = record.count
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if count == 0 { Text("Nenhum lance ainda").foregroundStyle(Theme.quietInk) }
                    ForEach(0..<(count + 1) / 2, id: \.self) { row in
                        HStack(spacing: 6) {
                            Text("\(row + 1).").foregroundStyle(Theme.quietInk).frame(width: 32, alignment: .trailing)
                            move(at: 2 * row)
                            move(at: 2 * row + 1)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .font(.callout.monospacedDigit())
            }
            .onChange(of: count, initial: true) {
                if count > 0 { proxy.scrollTo((count - 1) / 2, anchor: .bottom) }
            }
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Lances")
    }

    private func move(at index: Int) -> some View {
        Text(index < record.count ? record.notation[index] : "")
            .fontWeight(index == record.count - 1 ? .semibold : .regular)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A notação de cada lance, calculada uma vez só. Desfazer e refazer não recalculam nada.
private struct ShogiRecord {
    private var played: [ShogiMove] = []
    /// `positions[i]` é a posição depois de `i` lances.
    private var states: [ShogiState] = []
    private(set) var notation: [String] = []
    /// Lances em vigor; `notation` pode guardar outros, desfeitos.
    private(set) var count = 0

    mutating func update(from match: Match<ShogiRules>) {
        if states.first != match.initialState { (states, played, notation) = ([match.initialState], [], []) }
        let current = match.entries.prefix(match.cursor).map(\.move)
        let common = zip(played, current).prefix { $0 == $1 }.count
        if common < current.count {
            played.removeSubrange(common...)
            notation.removeSubrange(common...)
            states.removeSubrange((common + 1)...)
            for move in current[common...] {
                let state = states[states.count - 1]
                guard let next = ShogiRules.applying(move, to: state) else { break }
                played.append(move)
                notation.append(ShogiText.notation(move, from: state.position))
                states.append(next)
            }
        }
        count = min(current.count, notation.count)
    }
}
