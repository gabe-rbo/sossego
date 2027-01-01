import CasaraoRules
import SuiteCore
import SuiteUI
import SwiftUI

typealias Move = CasaraoRules.Move

struct CasaraoTableView: View {
    let state: CasaraoRules.State
    let seed: UInt64
    let canPlay: Bool
    let play: (Move) -> Void
    /// Quem errou a acusação vê o resto, devagar ou não.
    let finish: (Bool) -> Void

    /// O que já foi escolhido para perguntar ou acusar.
    @State private var picks: [Clue.Kind: Clue] = [:]
    @State private var isAccusing = false
    @State private var isFinishing = false
    @State private var cursor: GridPoint?
    @State private var showsNotebook = false
    @State private var showsInquiries = false
    @FocusState private var isFocused: Bool

    /// Mapa e caderno não cabem lado a lado.
    private func isNarrow(_ size: CGSize) -> Bool { size.width < 700 }

    var body: some View {
        GeometryReader { space in table(space.size) }
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onAppear { isFocused = true }
            .onKeyPress(phases: .down, action: handleKey)
            .onChange(of: state.phase) { reset() }
            .onChange(of: state.turn) { reset() }
            .onChange(of: isOut) { _, isOut in if !isOut { isFinishing = false } }
            .onChange(of: state.log.count) { old, new in
                guard new > old else { return }
                AccessibilityNotification.Announcement(state.log[old...].map(state.text).joined(separator: " ")).post()
            }
    }

    private func reset() {
        picks = [:]
        isAccusing = false
        cursor = nil
    }

    /// A coluna ao lado do mapa.
    private static let stageWidth: CGFloat = 250

    private func table(_ size: CGSize) -> some View {
        let narrow = isNarrow(size), side: CGFloat = narrow ? 0 : 126 + 24 * CGFloat(state.players)
        let width = size.width - (narrow ? 0 : side + 14)
        let (columns, rows) = (CGFloat(House.size.columns), CGFloat(House.size.rows))
        let under = min(width / columns, (size.height - (narrow ? 210 : 226)) / rows).rounded(.down)
        // Em janela larga, o que se diz e se escolhe vai para o lado do mapa quando assim ele fica maior.
        let beside = narrow ? 0 : min((width - Self.stageWidth - 14) / columns, (size.height - 76) / rows).rounded(.down)
        let isBeside = beside > under, unit = max(12, under, beside)
        return HStack(spacing: 14) {
            VStack(spacing: 6) {
                seats(isTight: width / CGFloat(state.players) < 100)
                if narrow, showsNotebook {
                    CasaraoNotebook(state: state, seed: seed, height: size.height - 74).frame(maxWidth: 400)
                } else {
                    HStack(spacing: 14) {
                        CasaraoMap(state: state, unit: unit, reach: canPlay && !isAccusing ? state.destinations() : [], cursor: cursor, go: go)
                        if isBeside { stage(narrow, isBeside: true).frame(width: Self.stageWidth) }
                    }
                    Spacer(minLength: 0)
                    if !isBeside {
                        stage(narrow, isBeside: false)
                        Spacer(minLength: 0)
                    }
                }
                // A acusação tem uma linha a mais, e as cartas já estão riscadas no caderno.
                if !isAccusing || isBeside || (narrow && showsNotebook) { hand(width: width, narrow: narrow) }
            }
            .frame(maxWidth: .infinity)
            if !narrow { CasaraoNotebook(state: state, seed: seed, height: size.height).frame(width: side) }
        }
    }

    // MARK: Lugares

    /// Com pouco espaço, a contagem de cartas vai para o canto da peça.
    private func seats(isTight: Bool) -> some View {
        HStack(spacing: 5) {
            ForEach(0..<state.players, id: \.self) { seat in
                let isTurn = state.phase != .over && state.turn == seat, isOut = state.isOut[seat]
                HStack(spacing: isTight ? 3 : 4) {
                    Pawn(suspect: state.pawns[seat], size: 18)
                        .overlay(alignment: .bottomTrailing) {
                            if isTight {
                                Text("\(state.handCounts[seat])").font(.system(size: 10, weight: .bold, design: .rounded))
                                    .frame(width: 13, height: 13)
                                    .background(CasaraoStyle.panel, in: .circle)
                                    .offset(x: 3, y: 3)
                            }
                        }
                    PersonName(state.name(seat)).font(.system(size: 12, weight: isTurn ? .bold : .medium))
                        .strikethrough(isOut)
                    if !isTight {
                        Text("\(state.handCounts[seat])").font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.quietInk)
                    }
                }
                .padding(.horizontal, isTight ? 3 : 5)
                .frame(maxWidth: 180, minHeight: 25)
                .background(CasaraoStyle.panel, in: .rect(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(state.decider == seat ? Theme.selection : .clear, lineWidth: 2)
                }
                .available(!isOut)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(spoken(seat)), \(quantity(state.handCounts[seat], "carta", "cartas"))"
                    + (isTurn ? ", na vez" : "") + (isOut ? ", fora do caso" : ""))
                .help("\(Clue.suspects[state.pawns[seat]].detail). \(quantity(state.handCounts[seat], "carta", "cartas")) na mão.")
            }
        }
    }

    /// O nome e o personagem, uma vez só quando são o mesmo.
    private func spoken(_ seat: Int) -> String {
        let name = state.name(seat), character = Clue.suspects[state.pawns[seat]].name
        return name == character ? name : "\(name), \(character)"
    }

    // MARK: Pé da mesa

    private func hand(width: CGFloat, narrow: Bool) -> some View {
        let mine = state.hand(of: 0), count = CGFloat(max(1, mine.count)), hasTitle = !narrow && (width - 124) / count > 88
        let card = min(92, (width - (hasTitle ? 124 : narrow ? 84 : 46)) / count - 5)
        return HStack(spacing: 5) {
            if hasTitle { Text("Suas cartas").font(.caption).foregroundStyle(Theme.quietInk) }
            ForEach(mine, id: \.self) { ClueCard(clue: $0, width: card) }
            Spacer(minLength: 0)
            if narrow {
                iconButton(showsNotebook ? "map" : "book.closed", showsNotebook ? "Mapa (C)" : "Caderno (C)") { showsNotebook.toggle() }
            }
            iconButton("list.bullet", "Perguntas (P)") { showsInquiries = true }
                .popover(isPresented: $showsInquiries) { InquiryList(state: state) }
        }
        .frame(height: 30)
    }

    private func iconButton(_ symbol: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button {
            action()
            isFocused = true
        } label: {
            Image(systemName: symbol).font(.system(size: 14)).frame(width: 32, height: 28)
                .background(CasaraoStyle.panel, in: .rect(cornerRadius: 7, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .help(title)
    }

    // MARK: Meio da mesa

    private var isOut: Bool { state.isOut[0] && state.phase != .over }
    /// Fora de uma sala, o computador espera a pessoa que errou decidir o que quer ver.
    private var isWaitingOut: Bool { isOut && !isFinishing && !RoomCenter.shared.isActive }

    private func stage(_ narrow: Bool, isBeside: Bool) -> some View {
        VStack(spacing: narrow ? 6 : isBeside ? 14 : 9) {
            line(isBeside, spacing: 10) {
                Text(sentence).font((narrow ? Font.headline : .title3).weight(.medium)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if canPlay, state.phase == .walk, state.options.walking == .dice, !isAccusing { Dice(values: state.dice) }
            }
            if !isAccusing, state.phase != .ask || !canPlay {
                VStack(spacing: 1) {
                    ForEach(Array(news.enumerated()), id: \.offset) { _, event in
                        Text(state.text(event)).foregroundStyle(Theme.quietInk).lineLimit(isBeside ? 4 : 2)
                    }
                }
                .font(.callout)
                .multilineTextAlignment(.center)
            }
            choices(narrow, isBeside)
        }
        .frame(maxWidth: .infinity)
    }

    /// As últimas coisas que aconteceram.
    private var news: [CasaraoEvent] {
        Array(state.log.filter { event in if case .walked = event { false } else if case .stayed = event { false } else { true } }.suffix(2))
    }

    private var sentence: String {
        if isAccusing { return "Quem levou a coruja, com o quê, e onde ela está?" }
        if isWaitingOut { return "Você errou a acusação. A resposta era \(state.solution?.phrase ?? "outra")." }
        guard canPlay else {
            if case .answer(let seat) = state.phase { return "\(state.name(seat)) escolhe o que mostrar." }
            return state.phase == .over ? "Caso encerrado." : "\(state.turnTitle(state.turn))."
        }
        switch state.phase {
        case .walk: return "Sua vez. Para onde você vai?"
        case .ask: return "Você está \(Clue.room(state.place(of: 0).room ?? 0).phrase). Foi quem, com o quê?"
        case .answer: return "\(state.name(state.turn)) perguntou. Qual carta você mostra?"
        case .close, .over: return "Quer acusar alguém ou passar a vez?"
        }
    }

    @ViewBuilder private func choices(_ narrow: Bool, _ isBeside: Bool) -> some View {
        if isWaitingOut {
            line(isBeside, spacing: 8) {
                Button { end(slowly: false) } label: { choice("Pular para o fim", narrow ? nil : "return") }.buttonStyle(.glassProminent)
                Button { end(slowly: true) } label: { choice("Ver o resto", narrow ? nil : "V") }.buttonStyle(.glass)
            }
        } else if canPlay {
            if isAccusing {
                VStack(spacing: isBeside ? 10 : 4) {
                    row(.suspect, narrow, isBeside)
                    row(.tool, narrow, isBeside)
                    row(.room, narrow, isBeside)
                }
                line(isBeside, spacing: 8) {
                    Button { confirm() } label: { choice("Acusar", narrow ? nil : "return") }.buttonStyle(.mainAction).disabled(theory == nil)
                    Button { reset() } label: { choice("Voltar", narrow ? nil : "esc") }.buttonStyle(.glass)
                    if narrow { Button { showsNotebook = true } label: { choice("Caderno", nil) }.buttonStyle(.glass) }
                }
            } else {
                switch state.phase {
                case .walk:
                    line(isBeside, spacing: 8) {
                        Button { play(.stay) } label: { choice(state.canAskHere ? "Ficar e perguntar" : "Ficar parado", narrow ? nil : "espaço") }
                            .buttonStyle(.glass)
                        accuseButton(narrow)
                    }
                case .ask:
                    VStack(spacing: isBeside ? 10 : 4) {
                        row(.suspect, narrow, isBeside)
                        row(.tool, narrow, isBeside)
                    }
                    line(isBeside, spacing: 8) {
                        Button { confirm() } label: { choice("Perguntar", narrow ? nil : "return") }.buttonStyle(.mainAction)
                            .disabled(picks[.suspect] == nil || picks[.tool] == nil)
                        Button { play(.end) } label: { choice("Não perguntar", narrow ? nil : "N") }.buttonStyle(.glass)
                        accuseButton(narrow)
                    }
                case .answer:
                    line(isBeside, spacing: 8) {
                        ForEach(Array(state.answers(of: 0).enumerated()), id: \.element) { index, clue in
                            Button { play(.show(clue)) } label: { ClueCard(clue: clue, width: 118, key: "\(index + 1)") }.buttonStyle(.plain)
                                .accessibilityLabel("Mostrar \(clue.name)")
                        }
                    }
                case .close:
                    line(isBeside, spacing: 8) {
                        Button { play(.end) } label: { choice("Passar a vez", narrow ? nil : "espaço") }.buttonStyle(.glassProminent)
                        accuseButton(narrow)
                    }
                case .over: EmptyView()
                }
            }
        }
    }

    /// Lado a lado embaixo do mapa; um embaixo do outro na coluna ao lado dele.
    @ViewBuilder private func line(
        _ isBeside: Bool, spacing: CGFloat, @ViewBuilder content: () -> some View
    ) -> some View {
        if isBeside { VStack(spacing: spacing, content: content) } else { HStack(spacing: spacing, content: content) }
    }

    private func accuseButton(_ narrow: Bool) -> some View {
        Button { startAccusing() } label: { choice("Acusar…", narrow ? nil : "A") }.buttonStyle(.glass)
    }

    private func choice(_ title: String, _ key: String?) -> some View {
        HStack(spacing: 7) {
            Text(title).lineLimit(1)
            if let key { Text(key).font(.caption).opacity(0.85).accessibilityHidden(true) }
        }
    }

    /// Uma linha de pistas para escolher. Só a primeira linha sem escolha mostra as teclas.
    private func row(_ kind: Clue.Kind, _ narrow: Bool, _ isBeside: Bool) -> some View {
        let clues = Clue.of(kind), length = isBeside ? 3 : clues.count
        return VStack(spacing: 4) {
            ForEach(Array(stride(from: 0, to: clues.count, by: length)), id: \.self) { start in
                part(Array(clues[start..<min(start + length, clues.count)]), kind, narrow)
            }
        }
    }

    private func part(_ clues: [Clue], _ kind: Clue.Kind, _ narrow: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(clues, id: \.self) { clue in
                let isOn = picks[kind] == clue, isNext = nextKind == kind
                Button {
                    picks[kind] = clue
                    isFocused = true
                } label: {
                    VStack(spacing: 0) {
                        Image(systemName: clue.symbol).font(.system(size: 11)).frame(height: 13)
                        Text(clue.name).font(.system(size: narrow && kind == .room ? 10 : 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.91)
                    }
                    .foregroundStyle(CasaraoStyle.color(clue))
                    .frame(maxWidth: 74, minHeight: 30)
                    .background(CasaraoStyle.paper, in: .rect(cornerRadius: 6))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6).strokeBorder(isOn ? Theme.selection : Theme.line, lineWidth: isOn ? 2.5 : 1)
                    }
                    .overlay(alignment: .topLeading) {
                        if isNext { Text("\(clue.index + 1)").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.quietInk).padding(2) }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clue.detail)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .help(clue.detail)
            }
        }
    }

    // MARK: Ações

    private var nextKind: Clue.Kind? {
        (isAccusing ? Clue.Kind.allCases : [.suspect, .tool]).first { picks[$0] == nil }
    }

    private var theory: Theory? {
        guard let suspect = picks[.suspect], let tool = picks[.tool], let room = picks[.room] else { return nil }
        return Theory(suspect, tool, room)
    }

    private func startAccusing() {
        guard canPlay, state.phase == .walk || state.phase == .ask || state.phase == .close else { return }
        picks = [:]
        isAccusing = true
        isFocused = true
    }

    private func confirm() {
        isFocused = true
        if isAccusing {
            if let theory { play(.accuse(theory)) }
        } else if state.phase == .ask, let suspect = picks[.suspect], let tool = picks[.tool] {
            play(.ask(suspect, tool))
        }
    }

    private func go(_ place: Place) {
        isFocused = true
        guard canPlay, !isAccusing, state.phase == .walk else { return }
        if state.place(of: 0) == place, place.room != nil { return play(.stay) }
        if state.destinations().contains(place) { play(.go(place)) }
    }

    private func end(slowly: Bool) {
        isFinishing = true
        finish(slowly)
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let key = press.characters.lowercased()
        if key == "c" { showsNotebook.toggle(); return .handled }
        if key == "p" { showsInquiries.toggle(); return .handled }
        if isWaitingOut {
            guard press.key == .return || key == "v" else { return .ignored }
            end(slowly: key == "v")
            return .handled
        }
        guard canPlay else { return .ignored }
        if press.key == .escape, isAccusing || !picks.isEmpty { reset(); return .handled }
        if key == "a", !isAccusing { startAccusing(); return .handled }
        if isAccusing || state.phase == .ask { return pickKey(press) }
        switch state.phase {
        case .walk: return walkKey(press)
        case .answer:
            let options = state.answers(of: 0)
            guard let number = Int(key), options.indices.contains(number - 1) else { return .ignored }
            play(.show(options[number - 1]))
            return .handled
        case .close where press.key == .space: play(.end); return .handled
        default: return .ignored
        }
    }

    private func pickKey(_ press: KeyPress) -> KeyPress.Result {
        if press.key == .return { confirm(); return .handled }
        if !isAccusing, press.characters.lowercased() == "n" { play(.end); return .handled }
        if press.key == .delete {
            // Volta a última escolha.
            if let last = Clue.Kind.allCases.last(where: { picks[$0] != nil }) { picks[last] = nil }
            return .handled
        }
        guard let kind = nextKind, let number = Int(press.characters), Clue.of(kind).indices.contains(number - 1) else { return .ignored }
        picks[kind] = Clue.of(kind)[number - 1]
        return .handled
    }

    private func walkKey(_ press: KeyPress) -> KeyPress.Result {
        if press.key == .space { play(.stay); return .handled }
        if let number = Int(press.characters), (1...9).contains(number) { go(.room(number - 1)); return .handled }
        if press.key == .return, let cursor { go(.hall(cursor)); return .handled }
        let direction: GridDirection? = switch press.key {
        case .upArrow: .up
        case .downArrow: .down
        case .leftArrow: .left
        case .rightArrow: .right
        default: nil
        }
        guard let direction else { return .ignored }
        guard let here = cursor ?? hallCell else { return .ignored }
        guard cursor != nil || state.place(of: 0).room == nil else { cursor = here; return .handled }
        let next = here.moved(direction)
        if House.isHall(next) { cursor = next }
        return .handled
    }

    /// De onde o cursor parte: o ladrilho da peça, ou a primeira porta do cômodo.
    private var hallCell: GridPoint? {
        switch state.place(of: 0) {
        case .hall(let point): point
        case .room(let room): House.doors.first { $0.room == room }?.outside
        }
    }
}
