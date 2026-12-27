import AppKit
import ChimeKit
import DefenseKit
import SuiteUI
import SwiftUI
import XepaRules

/// O campo com as barras: desenho, mouse e teclado.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`: o desenho muda
/// sempre, e as barras só quando um dos seus valores muda.
struct XepaBoard: View {
    private enum Key: Hashable { case left, right, up, down }

    let session: RealtimeSession<XepaRules>
    let chimes: Chimes

    @State private var sprites = SpriteBook()
    @State private var held: Set<Key> = []
    /// O herói segue o ponteiro.
    @State private var follows = false
    @State private var pointer: CGPoint?
    @State private var pressedAt: Date?
    @State private var wasFollowing = false
    @State private var focusedCard: Int?
    @State private var isReady = false
    @FocusState private var isFocused: Bool
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme

    private static let bars: CGFloat = 46 + 50 + 16

    var body: some View {
        GeometryReader { proxy in
            let unit = max(8, floor(min(proxy.size.width / XepaState.view.x, (proxy.size.height - Self.bars) / XepaState.view.y) * 4) / 4)
            let size = CGSize(width: unit * XepaState.view.x, height: unit * XepaState.view.y)
            VStack(spacing: 8) {
                Live(session) { state, _ in TopBar(values: TopValues(state)).equatable() }
                field(unit: unit, size: size)
                    .frame(width: size.width, height: size.height)
                    .overlay(alignment: .top) { Live(session) { state, _ in BossBar(values: BossValues(state)).equatable() } }
                    .clipShape(.rect(cornerRadius: 14))
                Live(session) { state, _ in KitBar(values: KitValues(state)).equatable() }
            }
            .frame(width: size.width)
            .overlay {
                Live(session) { state, _ in
                    // Em pausa, o botão "Continuar" ficaria por cima da carta do meio.
                    if !session.isPaused, let values = ChoiceValues(state) {
                        ChoiceCards(values: values, focus: focusedCard, isReady: isReady, choose: choose, swap: swap).equatable()
                            .task(id: [values.level, values.waiting]) {
                                // Uma troca de nível seguida da outra também espera um instante.
                                (isReady, focusedCard) = (false, nil)
                                try? await Task.sleep(for: .milliseconds(350))
                                isReady = true
                            }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { Live(session) { state, _ in Sounds(chimes: chimes, values: .init(state)).equatable() } }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat, .up], action: handle)
        .onAppear { isFocused = true }
        // Uma pausa solta tudo; na volta o campo recebe o teclado de novo.
        .onChange(of: session.isPaused) {
            if session.isPaused { release() } else {
                steer()
                Task { isFocused = true }
            }
        }
        .onChange(of: session.isPreparing) {
            if !session.isPreparing {
                release()
                Task { isFocused = true }
            }
        }
        .onChange(of: isFocused) { if !isFocused { held = []; steer() } }
    }

    // MARK: Campo

    private func field(unit: CGFloat, size: CGSize) -> some View {
        Live(session) { state, progress in
            let drawing = FieldDrawing(
                state: state, ahead: session.isRunning && !state.isChoosing ? progress : 0, unit: unit, isDark: colorScheme == .dark, sprites: sprites)
            Canvas { context, size in
                MainActor.assumeIsolated {
                    sprites.prepare(unit: unit, scale: displayScale)
                    drawing.draw(context, size)
                }
            }
        }
        .contentShape(.rect)
        .onContinuousHover { phase in
            guard case .active(let location) = phase else { return }
            pointer = CGPoint(x: (location.x - size.width / 2) / unit, y: (location.y - size.height / 2) / unit)
            if follows { steer() }
        }
        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
            pointer = CGPoint(x: (value.location.x - size.width / 2) / unit, y: (value.location.y - size.height / 2) / unit)
            if pressedAt == nil { press() }
            if follows { steer() }
        }.onEnded { _ in
            // Segurar anda só enquanto segura; um clique curto liga ou desliga.
            if let pressedAt { follows = !wasFollowing && Date.now.timeIntervalSince(pressedAt) < 0.35 }
            pressedAt = nil
            steer()
        })
        .accessibilityHidden(true)
        .overlay {
            Live(session) { state, _ in
                FieldLabel(text: "\(state.options.venue.name): \(state.options.hero.name), \(quantity(state.minute, "minuto", "minutos")), \(quantity(state.mobs.count, "bichado", "bichados")) em volta").equatable()
            }
        }
    }

    private func press() {
        isFocused = true
        pressedAt = .now
        wasFollowing = follows
        follows = true
        if session.isPaused { session.resume() }
    }

    // MARK: Andar

    private func release() {
        (held, follows, pressedAt) = ([], false, nil)
        steer()
    }

    private func steer() {
        var way = Place((held.contains(.right) ? 1 : 0) - (held.contains(.left) ? 1 : 0), (held.contains(.down) ? 1 : 0) - (held.contains(.up) ? 1 : 0))
        if held.isEmpty, follows, let pointer {
            way = Place(pointer.x, pointer.y)
            // Com o ponteiro em cima dele, ele para.
            if way.length < 0.7 { way = .zero }
        }
        session.send(.steer(way))
    }

    // MARK: Cartas

    private func choose(_ index: Int) {
        guard isReady, !session.isPaused, session.run?.state.isChoosing == true else { return }
        // Dois níveis de uma vez trazem outras cartas na hora, e um clique duplo não pode escolher às cegas.
        if session.send(.choose(index)) { (focusedCard, isReady) = (nil, false) }
        // Retoma o passo de quem ficou segurando uma tecla.
        steer()
        isFocused = true
    }

    private func swap() {
        guard isReady else { return }
        session.send(.swap)
        focusedCard = nil
        isFocused = true
    }

    // MARK: Teclado

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), let state = session.run?.state,
              !session.status.isFinished else { return .ignored }
        let letter = press.characters.lowercased()
        let key: Key? = switch press.key {
        case .leftArrow: .left
        case .rightArrow: .right
        case .upArrow: .up
        case .downArrow: .down
        default: ["a": .left, "d": .right, "w": .up, "s": .down][letter]
        }
        if press.phase == .up {
            // Soltar vale também com as cartas abertas, para ele não sair andando depois.
            guard let key else { return .ignored }
            held.remove(key)
            steer()
            return .handled
        }
        if state.isChoosing {
            guard press.phase == .down else { return .handled }
            // As cartas estão escondidas: a primeira tecla só as traz de volta.
            if session.isPaused {
                guard key != nil || press.key == .return || press.key == .space || Int(letter) != nil || letter == "r" else { return .ignored }
                session.resume()
                return .handled
            }
            if let digit = Int(letter), state.offers.indices.contains(digit - 1) { choose(digit - 1); return .handled }
            if letter == "r" { swap(); return .handled }
            if press.key == .return || press.key == .space {
                if let focusedCard { choose(focusedCard) } else if isReady { focusedCard = 0 }
                return .handled
            }
            if let key {
                held.insert(key)
                guard isReady else { return .handled }
                if key == .left || key == .right {
                    let count = state.offers.count
                    focusedCard = focusedCard.map { ($0 + (key == .left ? count - 1 : 1)) % count } ?? (key == .left ? count - 1 : 0)
                }
                return .handled
            }
            return .ignored
        }
        guard let key else { return .ignored }
        // A repetição só conta para quem já segurava a tecla antes de uma partida nova ou de uma volta da pausa.
        if press.phase == .repeat, session.isPaused || held.contains(key) { return .handled }
        if session.isPaused { session.resume() }
        follows = false
        held.insert(key)
        steer()
        return .handled
    }
}

/// O campo para leitores de tela, refeito só quando o texto muda.
private struct FieldLabel: View, Equatable {
    let text: String

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(text)
    }
}

/// Toca quando alguma destas contas muda. Desligado, não faz nada.
private struct Sounds: View, Equatable {
    struct Values: Equatable {
        var level: Int, health: Int, fallen: Int, hasFound: Bool, isSpecial: Bool, hasBoss: Bool, isOver: Bool

        init(_ state: XepaState) {
            level = state.level
            health = Int(state.hero.health / 10)
            fallen = state.kills / 6
            hasFound = state.found != nil
            isSpecial = state.found?.level == Arm.special
            hasBoss = state.boss != nil
            isOver = state.hero.health <= 0
        }
    }

    let chimes: Chimes
    let values: Values

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        Color.clear.onChange(of: values) { old, new in
            if new.isOver, !old.isOver { return chimes.play(.low, note: 43, volume: 0.45) }
            if new.hasBoss, !old.hasBoss { return chimes.play(.low, note: 48, volume: 0.45) }
            if new.hasFound, !old.hasFound { return chimes.play(.bell, note: new.isSpecial ? 86 : 81, volume: 0.3) }
            if new.level > old.level { return chimes.play(.bell, note: pentatonic(new.level % 5 + 5), volume: 0.25) }
            if new.health < old.health { return chimes.play(.wood, note: 52, volume: 0.35) }
            if new.fallen > old.fallen { chimes.play(.pluck, note: pentatonic(new.fallen % 8), volume: 0.1) }
        }
    }
}
