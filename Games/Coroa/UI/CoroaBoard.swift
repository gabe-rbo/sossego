import ChimeKit
import CoroaRules
import SuiteCore
import SuiteUI
import SwiftUI

/// A tela do jogo: mapa ou batalha em cima, grupo e menus embaixo.
struct CoroaBoard: View {
    let state: CoroaState
    let session: GameSession<CoroaRules>
    let chimes: Chimes

    @State private var console = Console()
    @State private var walker = Walker()
    @State private var playback = Playback()
    @AppStorage("coroa-batalha-rapida") private var isFast = false
    @Environment(\.appearsActive) private var appearsActive
    @FocusState private var isFocused: Bool

    /// Jogadas guardadas antes de começar um histórico novo sem sair do mapa.
    private static let longHistory = 600

    private var builder: SheetBuilder { SheetBuilder(state: state, console: console) { play($0) } }
    /// O menu da vez; durante a animação da batalha não há nenhum.
    private var sheet: Sheet? { playback.isPlaying || console.isAuto ? nil : builder.sheet }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 8) {
                if state.battle != nil { battle(proxy.size) } else { field(proxy.size) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat, .up], action: handle)
        .onAppear {
            isFocused = true
            walker.reset(at: state.spot.point)
            playback.show(state)
        }
        .onDisappear {
            walker.stop()
            playback.show(state)
            console.isAuto = false
        }
        .onChange(of: state) { old, new in follow(old, new) }
        .onChange(of: session.isPreparing) {
            // Guardar o mapa novo desliga a tela por um instante, e o teclado se perde.
            if !session.isPreparing { isFocused = true }
        }
        .onChange(of: isFocused) { if !isFocused { walker.stop() } }
        .onChange(of: appearsActive) { if !appearsActive { walker.stop() } }
        .onChange(of: playback.isPlaying) { if !playback.isPlaying { fightAlone() } }
        .onChange(of: console.isAuto) { fightAlone() }
    }

    // MARK: Mapa

    private func field(_ size: CGSize) -> some View {
        Group {
            MapView(state: state, walker: walker) { point in
                isFocused = true
                if case .message = state.scene { turnPage() }
                else if sheet == nil { walker.go(to: point, session) }
            }
            .overlay(alignment: .topLeading) { placard }
            .overlay(alignment: .topTrailing) {
                if state.scene == .field, console.page == nil {
                    Button("Menu", systemImage: "line.3.horizontal") {
                        isFocused = true
                        walker.stop()
                        console.open(.menu)
                    }
                    .buttonStyle(.glass)
                    .help("Bolsa, técnicas, equipamento e viagem (M)")
                    .padding(8)
                }
            }
            .overlay(alignment: .bottom) {
                if case .message(let message) = state.scene { talk(message) }
            }
            .overlay {
                if let sheet {
                    ZStack {
                        Color.black.opacity(0.22)
                            .contentShape(.rect)
                            .onTapGesture { goBack() }
                            .accessibilityHidden(true)
                        SheetView(sheet: sheet, cursor: $console.cursor, back: goBack)
                            .paper()
                            .frame(maxWidth: 480)
                            .padding(12)
                    }
                    .clipShape(.rect(cornerRadius: 16))
                }
            }
            PartyStrip(party: state.party, replay: nil)
        }
    }

    private var placard: some View {
        HStack(spacing: 8) {
            Text(state.spot.place.name + (state.spot.place.floor.map { " · \($0)º andar" } ?? "")).fontWeight(.medium)
            Label("\(state.gold.formatted(.number.locale(.init(identifier: "pt_BR"))))", systemImage: "dollarsign.circle").monospacedDigit().foregroundStyle(Theme.quietInk)
        }
        .font(.callout)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Theme.cell, in: .capsule)
        .padding(8)
        .allowsHitTesting(false)
    }

    private func talk(_ message: Message) -> some View {
        let line = min(console.line, message.pages.count - 1)
        return Button(action: turnPage) {
            VStack(alignment: .leading, spacing: 5) {
                if let speaker = message.speaker { Text(speaker).font(.headline).foregroundStyle(Theme.selection) }
                Text(message.pages[line]).font(.body).fixedSize(horizontal: false, vertical: true)
                HStack {
                    if message.pages.count > 1 { Text("\(line + 1) de \(message.pages.count)").font(.caption).foregroundStyle(Theme.quietInk) }
                    Spacer()
                    Image(systemName: line + 1 < message.pages.count ? "chevron.right" : "checkmark").foregroundStyle(Theme.quietInk).accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .paper()
        .frame(maxWidth: 620)
        .padding(10)
        .accessibilityHint("Continuar a conversa")
    }

    private func turnPage() {
        guard case .message(let message) = state.scene, session.acceptsInput else { return }
        isFocused = true
        if console.line + 1 < message.pages.count {
            console.line += 1
        } else {
            play(.proceed)
        }
    }

    // MARK: Batalha

    private func battle(_ size: CGSize) -> some View {
        Group {
            BattleStage(state: state, playback: playback, aimed: aimed) { tap($0) }
                .frame(minHeight: 150)
            PartyStrip(party: state.party, replay: playback.replay, turn: playback.isPlaying ? nil : state.battle?.turn)
            orders
                .frame(maxWidth: 720)
                .frame(height: min(196, max(176, size.height * 0.34)), alignment: .topLeading)
        }
    }

    @ViewBuilder private var orders: some View {
        if let sheet {
            let back: (() -> Void)? = if console.page == nil { nil } else { { goBack() } }
            SheetView(sheet: sheet, cursor: $console.cursor, back: back)
        } else {
            HStack(spacing: 10) {
                if console.isAuto {
                    Button("Parar o automático", systemImage: "hand.raised") { console.isAuto = false }.buttonStyle(.glass)
                } else {
                    Button("Pular", systemImage: "forward.end") { playback.skip() }.buttonStyle(.glass)
                }
                Toggle("Batalha rápida", isOn: $isFast).toggleStyle(.checkbox)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// O alvo da linha marcada, enquanto se escolhe em quem.
    private var aimed: Slot? {
        guard !playback.isPlaying, case .target(let pending) = console.page, let sheet, !sheet.choices.isEmpty,
              let index = Int(sheet.choices[min(console.cursor, sheet.choices.count - 1)].id.drop { !$0.isNumber }) else { return nil }
        return pending.aim == .foe ? .foe(index) : .hero(index)
    }

    /// Clicar em um monstro ataca; com uma ordem à espera, escolhe o alvo dela.
    private func tap(_ slot: Slot) {
        isFocused = true
        guard !playback.isPlaying else { return playback.skip() }
        if case .target(let pending) = console.page {
            guard (pending.aim == .foe) == slot.isFoe else { return }
            play(.fight(pending.command(slot.index)))
        } else if slot.isFoe {
            play(.fight(.attack(slot.index)))
        }
    }

    /// No automático, todos atacam o monstro mais fraco até alguém se ferir.
    private func fightAlone() {
        guard console.isAuto, !playback.isPlaying else { return }
        guard let battle = state.battle, battle.outcome == nil, !battle.isBoss,
              state.isFitForAuto,
              let target = battle.foes.indices.filter({ battle.foes[$0].life > 0 }).min(by: { battle.foes[$0].life < battle.foes[$1].life })
        else {
            console.isAuto = false
            return
        }
        if !play(.fight(.attack(target))) { console.isAuto = false }
    }

    // MARK: Jogar

    @discardableResult
    private func play(_ move: CoroaRules.Move) -> Bool {
        isFocused = true
        return session.play(move)
    }

    private func follow(_ old: CoroaState, _ new: CoroaState) {
        if new.scene != old.scene {
            // Uma compra ou venda não fecha a loja.
            if case .shop = new.scene, case .shop = old.scene {} else { console.close() }
            console.line = 0
            switch new.scene {
            case .field, .battle: break
            default: walker.stop()
            }
        }
        if new.spot != old.spot, new.spot.place != old.spot.place || walker.trail.first != new.spot.point, !walker.isWalking {
            walker.reset(at: new.spot.point)
        }
        if let battle = new.battle {
            walker.stop()
            // Desfazer não repete a cena.
            let isNew = session.match.map { $0.cursor == $0.entries.count } ?? false
            if isNew, battle.events != old.battle?.events || old.battle == nil {
                playback.play(from: old, to: new, speed: isFast || console.isAuto ? 2.4 : 1, chimes: chimes)
            } else {
                playback.show(new)
            }
            if battle.outcome != nil { console.isAuto = false }
        } else if old.battle != nil {
            playback.show(new)
        }
        keep(old, new)
    }

    /// Ao mudar de mapa, começa um histórico novo daqui. Assim uma aventura de horas continua abrindo na hora.
    private func keep(_ old: CoroaState, _ new: CoroaState) {
        guard new.battle == nil, new.scene != .ended, let match = session.match, match.cursor == match.entries.count else { return }
        let hasMoved = new.spot.place != old.spot.place
        guard match.entries.count > 0, hasMoved || (match.entries.count > Self.longHistory && new.scene == .field) else { return }
        var options = session.options
        options.journey = Journey(new)
        session.newGame(options: options)
    }

    private func goBack() {
        isFocused = true
        if console.page != nil { return console.back() }
        switch state.scene {
        case .shop, .inn: play(.leave)
        default: break
        }
    }

    // MARK: Teclado

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        let direction = direction(press)
        if press.phase == .up {
            guard let direction else { return .ignored }
            walker.release(direction)
            return .handled
        }
        guard !session.status.isFinished else { return .ignored }
        let isRepeat = press.phase == .repeat
        let confirms = press.key == .space || press.key == .return
        if state.battle != nil, playback.isPlaying || console.isAuto {
            guard confirms || press.key == .escape else { return direction == nil ? .ignored : .handled }
            if !isRepeat {
                if console.isAuto { console.isAuto = false } else { playback.skip() }
            }
            return .handled
        }
        if case .message = state.scene {
            if confirms, !isRepeat { turnPage() }
            return confirms || direction != nil ? .handled : .ignored
        }
        if let sheet {
            if let direction { console.move(direction, in: sheet) }
            else if confirms {
                let index = min(console.cursor, sheet.choices.count - 1)
                if !isRepeat, index >= 0, sheet.choices[index].isEnabled { sheet.choices[index].action() }
            } else if press.key == .escape || press.key == .delete { if !isRepeat { goBack() } }
            else if press.characters.lowercased() == "m", state.scene == .field { if !isRepeat { console.close() } }
            else { return .ignored }
            return .handled
        }
        if let direction {
            if !isRepeat { walker.press(direction, session) }
            return .handled
        }
        if confirms {
            if !isRepeat, !walker.isWalking { play(.interact) }
            return .handled
        }
        if press.characters.lowercased() == "m" || press.key == .escape {
            if !isRepeat {
                walker.stop()
                console.open(.menu)
            }
            return .handled
        }
        return .ignored
    }

    private func direction(_ press: KeyPress) -> GridDirection? {
        switch press.key {
        case .upArrow: return .up
        case .downArrow: return .down
        case .leftArrow: return .left
        case .rightArrow: return .right
        default: break
        }
        switch press.key.character.lowercased() {
        case "w": return .up
        case "s": return .down
        case "a": return .left
        case "d": return .right
        default: return nil
        }
    }
}
