import ConchavoRules
import SuiteCore
import SuiteUI
import SwiftUI

typealias Move = ConchavoRules.Move

/// Quanto espaço a mesa tem. A janela menor com a barra lateral aberta é estreita.
enum TableFit {
    case roomy, compact, narrow

    init(_ size: CGSize) {
        self = size.width < 715 ? .narrow : size.width > 900 && size.height > 560 ? .roomy : .compact
    }

    /// Quanto as cartas crescem além do tamanho da mesa espaçosa.
    static func growth(_ size: CGSize) -> CGFloat { min(1.8, max(1, min(size.width / 1000, size.height / 590))) }
}

struct ConchavoTableView: View {
    let state: ConchavoRules.State
    /// É a vez da pessoa responder ou agir.
    let canPlay: Bool
    let play: (Move) -> Void
    /// Joga o resto sozinho, devagar ou de uma vez, quando a pessoa está fora.
    let finish: (_ slowly: Bool) -> Void

    /// A ação escolhida que ainda espera um alvo.
    @State private var aiming: Action?
    /// O que a pessoa já decidiu fazer se a ação chegar a ela sem novidades.
    @State private var plan: Plan?
    @State private var isFinishing = false
    @State private var showsLog = false
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Plan {
        let blocks: Bool
        /// Tamanho da história ao decidir: um desafio depois disso é novidade.
        let seen: Int
    }

    var body: some View {
        GeometryReader { space in table(TableFit(space.size), TableFit.growth(space.size)) }
            .animation(reduceMotion ? nil : Theme.motion, value: state.coins)
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onAppear { isFocused = true }
            .onKeyPress(phases: .down, action: handleKey)
            .onChange(of: state.phase) { _, phase in
                aiming = nil
                // A ação acabou, talvez por um desafio de outro: o que a pessoa ia responder não vale mais.
                if phase == .act { plan = nil }
            }
            .onChange(of: isOut) { _, isOut in
                // Recomeçar o mesmo tabuleiro mantém esta tela.
                if !isOut { isFinishing = false }
            }
            .onChange(of: canPlay && state.phase == .block) { _, isAsked in if isAsked { followPlan() } }
            .onChange(of: state.log.count) { old, new in
                guard new > old else { return }
                AccessibilityNotification.Announcement(state.log[old...].map(\.text).joined(separator: " ")).post()
            }
    }

    private func table(_ fit: TableFit, _ growth: CGFloat) -> some View {
        HStack(spacing: 14) {
            VStack(spacing: fit == .narrow ? 8 : 12) {
                HStack(alignment: .top, spacing: fit == .narrow ? 5 : 8) {
                    ForEach(1..<state.options.players, id: \.self) { seat in
                        ConchavoSeatView(state: state, seat: seat, choose: target(seat), cardWidth: fit == .roomy ? 50 * growth : 32)
                    }
                }
                Spacer(minLength: 0)
                stage(fit)
                Spacer(minLength: 0)
                mine(fit, growth)
            }
            .frame(maxWidth: .infinity)
            if fit != .narrow { ConchavoLogView(events: state.log).frame(width: fit == .roomy ? 240 : 204) }
        }
    }

    // MARK: Meio da mesa

    private var isOut: Bool { !state.isAlive(0) && state.phase != .over }

    private func stage(_ fit: TableFit) -> some View {
        VStack(spacing: fit == .narrow ? 8 : 12) {
            Text(sentence)
                .font((fit == .narrow ? Font.headline : .title3).weight(.medium))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if state.phase == .act, aiming == nil, !isOut, let last = state.log.last?.text {
                Text(last).foregroundStyle(Theme.quietInk).multilineTextAlignment(.center)
            }
            HStack(spacing: fit == .narrow ? 6 : 10) { choices(fit) }
                .controlSize(fit == .narrow ? .regular : .large)
                .frame(minHeight: 34)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 96)
    }

    private var sentence: String {
        let last = state.log.last { $0.opensTurn || { if case .blocked = $0 { true } else { false } }($0) }?.text ?? ""
        if isOut { return isFinishing ? (state.log.last?.text ?? "") : "Você está fora. Os outros continuam a partida." }
        guard canPlay else {
            guard state.phase != .over else { return "\(state.alive.first.map(name) ?? "") ficou com a última palavra." }
            return state.phase == .act ? "Vez \(of(state.turn))." : last
        }
        return switch state.phase {
        case .act:
            if let aiming { "\(aiming.name): contra quem?" }
            else if state.mustCauseScandal { "Você tem \(state.coins[0]) moedas: o escândalo é obrigatório." }
            else { "Sua vez. O que você faz?" }
        case .lose: "Você vai perder um aliado. Qual?"
        case .fortune: "Saiu \(state.drawnRole?.withArticle ?? ""). Trocar por um dos seus aliados?"
        default: last
        }
    }

    @ViewBuilder private func choices(_ fit: TableFit) -> some View {
        // Sem espaço, as teclas ficam só na ajuda.
        let showsKeys = fit != .narrow
        if isOut, !isFinishing, !RoomCenter.shared.isActive {
            Button("Ver o resto") { end(slowly: true) }.buttonStyle(.glass)
            Button("Pular para o fim") { end(slowly: false) }.buttonStyle(.glassProminent)
        } else if canPlay {
            switch state.phase {
            case .act:
                if aiming != nil { Button { aiming = nil } label: { choice("Voltar", showsKeys ? "esc" : nil) }.buttonStyle(.glass) }
            case .challengeAction, .block, .challengeBlock:
                Button { answer(.pass) } label: { choice(acceptTitle, showsKeys ? "espaço" : nil) }.buttonStyle(.glass)
                if let role = state.doubted?.role {
                    Button { answer(.challenge) } label: { choice("Duvidar", showsKeys ? "D" : nil) }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.error)
                        .help("Dizer que não é verdade que tem \(role.withArticle)")
                }
                if let blocker = blockerToOffer {
                    Button { answer(.block) } label: {
                        choice("Barrar com \(blocker.withArticle)" + (holds(blocker) ? "" : " (blefe)"), showsKeys ? "B" : nil)
                    }
                    .buttonStyle(.glassProminent)
                }
            case .fortune:
                if let drawn = state.drawnRole { AllyCard(role: drawn, width: 46) }
                Button { play(.keep(nil)) } label: { choice("Ficar com os meus", showsKeys ? "espaço" : nil) }.buttonStyle(.glassProminent)
            case .lose, .over: EmptyView()
            }
        }
    }

    private func choice(_ title: String, _ key: String?) -> some View {
        HStack(spacing: 7) {
            Text(title).lineLimit(1)
            if let key { Text(key).font(.caption).opacity(0.85).accessibilityHidden(true) }
        }
    }

    private var acceptTitle: String { blockerToOffer != nil && state.target == 0 ? "Aceitar" : "Deixar passar" }

    /// O papel com que a pessoa pode barrar agora ou logo depois dos desafios.
    private var blockerToOffer: Role? {
        switch state.phase {
        case .block: state.action.blocker
        case .challengeAction: state.target == 0 ? state.action.blocker : nil
        default: nil
        }
    }

    private func holds(_ role: Role) -> Bool { state.hands[0].roles.contains(role) }

    // MARK: Minha parte

    private func mine(_ fit: TableFit, _ growth: CGFloat) -> some View {
        let cardWidth: CGFloat = fit == .roomy ? (128 * growth).rounded() : fit == .compact ? 88 : 74, showsPower = fit != .narrow
        return HStack(alignment: .bottom, spacing: fit == .narrow ? 10 : 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: fit == .narrow ? 5 : 8) {
                    Text("Você").font(.headline)
                    CoinCount(count: state.coins[0], size: 18)
                    if state.isAlive(0) {
                        ForEach(state.claimedRoles(of: 0), id: \.self) { role in
                            Image(systemName: role.symbol).font(.system(size: 11)).foregroundStyle(ConchavoStyle.color(role))
                                .help("Você disse ter \(role.withArticle)")
                                .accessibilityLabel("Você disse ter \(role.withArticle)")
                        }
                    }
                }
                HStack(spacing: 8) {
                    ForEach(Array(state.hands[0].roles.enumerated()), id: \.offset) { index, role in
                        if let move = pick(index) {
                            Button { play(move) } label: {
                                AllyCard(role: role, width: cardWidth, showsPower: showsPower)
                                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.error, lineWidth: 3) }
                                    .overlay(alignment: .topLeading) { KeyMark("\(index + 1)").padding(6) }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(state.phase == .fortune ? "Trocar \(role?.name ?? "")" : "Perder \(role?.name ?? "")")
                        } else {
                            AllyCard(role: role, width: cardWidth, showsPower: showsPower)
                        }
                    }
                    ForEach(Array(state.fallenRoles(of: 0).enumerated()), id: \.offset) { _, role in
                        AllyCard(role: role, width: cardWidth, isFallen: true)
                    }
                }
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
                ForEach(Array(Action.allCases.enumerated()), id: \.element) { index, action in
                    ActionButton(number: index + 1, action: action, hasRole: action.claim.map(holds),
                                 isOn: aiming == action, isEnabled: canStart(action)) { start(action) }
                }
                if fit == .narrow { logButton }
            }
            .frame(maxWidth: 470 * growth)
        }
    }

    /// A história da partida, quando não cabe ao lado.
    private var logButton: some View {
        Button { showsLog = true } label: {
            Label("História", systemImage: "list.bullet")
                .font(.callout)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.quietInk)
        .popover(isPresented: $showsLog) { ConchavoLogView(events: state.log).frame(width: 260, height: 360) }
    }

    /// Escolher uma carta da mão, quando é isso que se pede.
    private func pick(_ index: Int) -> Move? {
        guard canPlay else { return nil }
        return switch state.phase {
        case .lose: .lose(index)
        case .fortune: .keep(index)
        default: nil
        }
    }

    // MARK: Ações

    private var rivals: [Int] { state.alive.filter { $0 != 0 } }

    private func targets(_ action: Action) -> [Int] { rivals.filter { state.canAct(action, on: $0) } }

    private func canStart(_ action: Action) -> Bool {
        canPlay && (action.needsTarget ? !targets(action).isEmpty : state.canAct(action, on: nil))
    }

    private func start(_ action: Action) {
        isFocused = true
        guard canStart(action) else { return }
        guard action.needsTarget else { return play(.act(action)) }
        // Com um só adversário não há o que escolher.
        if rivals.count == 1 { return play(.act(action, on: rivals[0])) }
        aiming = aiming == action ? nil : action
    }

    private func target(_ seat: Int) -> (number: Int, action: () -> Void)? {
        guard canPlay, let aiming, targets(aiming).contains(seat) else { return nil }
        return (seat, {
            self.aiming = nil
            isFocused = true
            play(.act(aiming, on: seat))
        })
    }

    private func answer(_ move: Move) {
        isFocused = true
        guard canPlay, move != .challenge || state.doubted != nil else { return }
        if state.phase == .challengeAction, blockerToOffer != nil, move != .challenge {
            plan = Plan(blocks: move == .block, seen: state.log.count)
            play(.pass)
        } else {
            guard move != .block || state.phase == .block else { return }
            play(move)
        }
    }

    /// Cumpre o que a pessoa disse ao ver a ação, para não perguntar duas vezes a mesma coisa.
    private func followPlan() {
        guard let plan else { return }
        self.plan = nil
        guard state.log.count >= plan.seen, !state.log[plan.seen...].contains(where: \.opensTurn) else { return }
        if plan.blocks { play(.block) } else if state.log.count == plan.seen { play(.pass) }
    }

    private func end(slowly: Bool) {
        isFinishing = true
        finish(slowly)
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        if isOut, !isFinishing, !RoomCenter.shared.isActive, press.key == .return || press.key == .space {
            end(slowly: false)
            return .handled
        }
        guard canPlay else { return .ignored }
        let number = Int(press.characters)
        switch state.phase {
        case .act:
            if press.key == .escape, aiming != nil { aiming = nil } else if let number {
                if aiming != nil { target(number)?.action() } else if Action.allCases.indices.contains(number - 1) {
                    start(Action.allCases[number - 1])
                }
            } else { return .ignored }
        case .challengeAction, .challengeBlock, .block:
            switch press.characters.lowercased() {
            case "d": answer(.challenge)
            case "b": if blockerToOffer != nil { answer(.block) }
            default:
                guard press.key == .space || press.key == .return else { return .ignored }
                answer(.pass)
            }
        case .lose, .fortune:
            if let number, (1...state.hands[0].count).contains(number), let move = pick(number - 1) { play(move) }
            else if state.phase == .fortune, press.key == .space || press.key == .return { play(.keep(nil)) }
            else { return .ignored }
        case .over: return .ignored
        }
        return .handled
    }
}

private struct ActionButton: View {
    let number: Int
    let action: Action
    /// `nil` se a ação não depende de papel.
    let hasRole: Bool?
    let isOn: Bool
    let isEnabled: Bool
    let start: () -> Void

    var body: some View {
        Button(action: start) {
            HStack(spacing: 7) {
                KeyMark("\(number)")
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Text(action.name).font(.callout.weight(.semibold))
                        if let role = action.claim {
                            Image(systemName: role.symbol).font(.system(size: 10)).foregroundStyle(ConchavoStyle.color(role))
                        }
                        if hasRole == false {
                            Text("blefe").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.error)
                        }
                    }
                    Text(action.effect).font(.system(size: 11)).foregroundStyle(Theme.quietInk)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(ConchavoStyle.panel, in: .rect(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isOn ? Theme.selection : Theme.line, lineWidth: isOn ? 2.5 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.drawn)
        .disabled(!isEnabled)
        .help(action.claim.map { "É preciso dizer que tem \($0.withArticle)" } ?? "Qualquer um pode")
        .accessibilityLabel("\(action.name). \(action.effect)." + (hasRole == false ? " Blefe." : ""))
    }
}
