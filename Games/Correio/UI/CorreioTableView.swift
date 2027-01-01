import CorreioRules
import SuiteCore
import SuiteUI
import SwiftUI

typealias Move = CorreioRules.Move

/// Quanto espaço a mesa tem. A janela menor com a barra lateral aberta é estreita.
enum TableFit {
    case roomy, compact, narrow

    init(_ size: CGSize) {
        self = size.width < 715 ? .narrow : size.width > 900 && size.height > 560 ? .roomy : .compact
    }

    /// Quanto as cartas crescem além do tamanho da mesa espaçosa.
    static func growth(_ size: CGSize) -> CGFloat { min(1.8, max(1, min(size.width / 1000, size.height / 590))) }
}

struct CorreioTableView: View {
    let state: CorreioRules.State
    let canPlay: Bool
    let play: (Move) -> Void

    /// A carta escolhida que ainda espera alguém, e a pessoa que espera um chute.
    @State private var card: Guest?
    @State private var target: Int?
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { space in table(TableFit(space.size), TableFit.growth(space.size)) }
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onAppear { isFocused = true }
            .onKeyPress(phases: .down, action: handleKey)
            .onChange(of: canPlay) { cancel() }
            .onChange(of: state.round) { cancel() }
            .onChange(of: state.log.count) { old, new in
                guard new > old else { return }
                AccessibilityNotification.Announcement(state.log[old...].map(\.text).joined(separator: " ")).post()
            }
    }

    private func table(_ fit: TableFit, _ growth: CGFloat) -> some View {
        HStack(spacing: 14) {
            VStack(spacing: fit == .narrow ? 7 : 10) {
                HStack(alignment: .top, spacing: fit == .narrow ? 6 : 10) {
                    ForEach(1..<state.players, id: \.self) { seat in
                        CorreioSeatView(state: state, seat: seat, choose: chooser(seat),
                                        cardWidth: fit == .roomy ? 62 * growth : fit == .compact ? 44 : 36)
                    }
                }
                if fit == .narrow { GuestStrip(state: state) }
                Spacer(minLength: 0)
                stage(fit)
                Spacer(minLength: 0)
                mine(fit, growth)
            }
            .frame(maxWidth: .infinity)
            if fit != .narrow { GuestList(state: state).frame(width: fit == .roomy ? 236 : 200) }
        }
        .animation(reduceMotion ? nil : Theme.motion, value: state.log.count)
    }

    // MARK: Meio da mesa

    private func stage(_ fit: TableFit) -> some View {
        VStack(spacing: fit == .narrow ? 5 : 8) {
            Text(sentence)
                .font((fit == .narrow ? Font.headline : .title3).weight(.medium))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if card == nil {
                // O que aconteceu nas últimas jogadas.
                VStack(spacing: 2) {
                    ForEach(Array(news.suffix(fit == .roomy ? 5 : 3).enumerated()), id: \.offset) { _, event in
                        Text(event.text)
                            .font(.callout)
                            .fontWeight(event.isImportant ? .semibold : .regular)
                            .foregroundStyle(event.isImportant ? Theme.ink : Theme.quietInk)
                    }
                }
                .multilineTextAlignment(.center)
            }
            choices(fit).controlSize(fit == .narrow ? .regular : .large)
        }
        .frame(maxWidth: .infinity)
    }

    /// Tudo desde a última vez da pessoa.
    private var news: [CorreioEvent] {
        let mine = state.log.lastIndex { if case .played(0, _, _, _) = $0 { true } else { false } } ?? 0
        return Array(state.log[mine...])
    }

    private var sentence: String {
        switch state.phase {
        case .over: return "\(list(state.wins.indices.filter { state.wins[$0] == state.wins.max() })) na frente até o fim."
        case .roundOver: return "\(list(state.roundWinners)) \(state.roundWinners.count > 1 ? "vencem" : "venceu") a rodada \(state.round)."
        case .play: break
        }
        guard canPlay else { return state.isIn(0) ? "Vez de \(name(state.turn))." : "Você saiu desta rodada." }
        guard let card else { return "Sua vez. Qual carta você joga?" }
        if card == .crush { return "Largar o Amor Secreto? Você sai da rodada." }
        guard let target else { return "\(card.name): com quem?" }
        return "Que carta \(name(target)) tem?"
    }

    private func list(_ seats: [Int]) -> String {
        seats.map(name).formatted(.list(type: .and).locale(.init(identifier: "pt_BR")))
    }

    @ViewBuilder private func choices(_ fit: TableFit) -> some View {
        // Sem espaço, as teclas ficam só na ajuda.
        let showsKeys = fit != .narrow
        if canPlay, state.phase == .roundOver {
            Button { play(.nextRound) } label: { choice("Próxima rodada", showsKeys ? "espaço" : nil) }.buttonStyle(.glassProminent)
        } else if canPlay, let card {
            HStack(spacing: 8) {
                if let target {
                    ForEach(Guest.allCases.dropFirst(), id: \.self) { guest in
                        Button { guess(guest, target) } label: { NoteCard(guest: guest, width: 40) }
                            .buttonStyle(.plain)
                            .available(state.seenCount(of: guest) < guest.copies)
                            .accessibilityLabel("Chutar \(guest.withArticle)")
                            .help(guest.name)
                    }
                } else if state.targets(of: card).contains(0) {
                    Button { choose(0) } label: { choice("Eu", showsKeys ? "0" : nil) }.buttonStyle(.glass)
                } else if card == .crush {
                    Button { finish(.play(.crush)) } label: { choice("Largar", showsKeys ? "return" : nil) }.buttonStyle(.glass)
                }
                Button { cancel() } label: { choice("Voltar", showsKeys ? "esc" : nil) }.buttonStyle(.glass)
            }
        }
    }

    private func choice(_ title: String, _ key: String?) -> some View {
        HStack(spacing: 7) {
            Text(title).lineLimit(1)
            if let key { Text(key).font(.caption).opacity(0.85).accessibilityHidden(true) }
        }
    }

    // MARK: Minha parte

    /// As cartas na mão: a guardada e a comprada.
    private var hand: [Guest] {
        [state.guest(of: 0), state.phase == .play && state.turn == 0 ? state.drawnGuest : nil].compactMap { $0 }
    }

    private func mine(_ fit: TableFit, _ growth: CGFloat) -> some View {
        let width: CGFloat = fit == .roomy ? (150 * growth).rounded() : 104
        return HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("Você").font(.headline)
                    if state.isProtected(0), state.isIn(0) {
                        Image(systemName: Guest.godmother.symbol).foregroundStyle(CorreioStyle.color(.godmother))
                            .help("Protegido até jogar de novo")
                            .accessibilityLabel("Protegido")
                    }
                }
                Hearts(count: state.wins[0], goal: state.options.goal)
                Discards(guests: state.discardedGuests(of: 0), width: width * 0.24)
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.quietInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 136, alignment: .leading)
            HStack(spacing: 10) {
                ForEach(Array(hand.enumerated()), id: \.offset) { index, guest in
                    let isEnabled = canPlay && state.phase == .play && isPlayable(guest)
                    Button { select(guest) } label: {
                        NoteCard(guest: guest, width: width, showsPower: true)
                            .overlay {
                                if card == guest {
                                    RoundedRectangle(cornerRadius: width * 0.09, style: .continuous)
                                        .strokeBorder(Theme.selection, lineWidth: 4)
                                }
                            }
                            .overlay(alignment: .topTrailing) { if isEnabled { KeyMark("\(index + 1)").padding(7) } }
                            .available(!canPlay || state.phase != .play || isEnabled)
                    }
                    .buttonStyle(.plain)
                    .disabled(!isEnabled)
                    .accessibilityLabel("\(guest.rawValue), \(guest.name). \(guest.power)")
                }
            }
            .frame(minWidth: width * 2 + 10, minHeight: width * 1.4)
            // Do mesmo tamanho do outro lado, para as cartas ficarem no meio.
            if fit != .narrow { Color.clear.frame(width: 60, height: 1) }
        }
    }

    private var status: String {
        var lines = [state.deckCount == 1 ? "1 carta no monte" : "\(state.deckCount) cartas no monte"]
        if state.phase != .play, let aside = state.asideGuest { lines.append("De fora: \(aside.name)") }
        if !state.openGuests.isEmpty {
            lines.append("Saíram no começo: " + state.openGuests.map { "\($0.rawValue)" }.joined(separator: ", "))
        }
        let eyes = (1..<state.players).filter { state.isIn($0) && state.known(by: $0, of: 0) != nil }
        if state.phase == .play, state.isIn(0), !eyes.isEmpty {
            lines.append("\(list(eyes)) \(eyes.count > 1 ? "conhecem" : "conhece") sua carta")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Jogada

    private func isPlayable(_ guest: Guest) -> Bool {
        CorreioRules.legalMoves(in: state).contains { if case .play(guest, _, _) = $0 { true } else { false } }
    }

    private func select(_ guest: Guest) {
        isFocused = true
        guard canPlay, isPlayable(guest) else { return }
        if card == guest { return cancel() }
        let targets = state.targets(of: guest)
        // Largar o 8 tira a pessoa da rodada e não se desfaz: pede para confirmar.
        guard !targets.isEmpty || guest == .crush else { return finish(.play(guest)) }
        card = guest
        target = nil
        // Com uma só pessoa possível não há o que escolher.
        if targets.count == 1 { choose(targets[0]) }
    }

    private func chooser(_ seat: Int) -> (() -> Void)? {
        guard canPlay, target == nil, let card, state.targets(of: card).contains(seat) else { return nil }
        return { choose(seat) }
    }

    private func choose(_ seat: Int) {
        isFocused = true
        guard canPlay, let card, state.targets(of: card).contains(seat) else { return }
        if card == .gossip { target = seat } else { finish(.play(card, on: seat)) }
    }

    private func guess(_ guest: Guest, _ seat: Int) { finish(.play(.gossip, on: seat, guess: guest)) }

    private func finish(_ move: Move) {
        cancel()
        play(move)
    }

    private func cancel() {
        isFocused = true
        card = nil
        target = nil
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), canPlay else { return .ignored }
        if state.phase == .roundOver {
            guard press.key == .space || press.key == .return else { return .ignored }
            play(.nextRound)
            return .handled
        }
        if press.key == .escape {
            guard card != nil else { return .ignored }
            cancel()
            return .handled
        }
        if card == .crush, press.key == .return {
            finish(.play(.crush))
            return .handled
        }
        guard let number = Int(press.characters) else { return .ignored }
        if let target {
            if let guest = Guest(rawValue: number), guest != .gossip { guess(guest, target) }
        } else if card != nil {
            choose(number)
        } else if hand.indices.contains(number - 1) {
            select(hand[number - 1])
        }
        return .handled
    }
}
