import AppKit
import ArraialRules
import DefenseKit
import SuiteUI
import SwiftUI

/// O campo com as barras: desenho, mouse e teclado.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`: o desenho muda
/// sempre, e as barras e o menu só quando um dos seus valores muda. Mouse, teclado e foco ficam parados.
struct ArraialBoard: View {
    let session: RealtimeSession<ArraialRules>

    /// A posição no momento de uma ação do jogador. O tabuleiro só existe enquanto há partida.
    private var state: ArraialState { session.run!.state }

    @State private var sprites = SpriteBook()
    @State private var selection: Int?
    /// Último terreno escolhido, para as setas continuarem de onde pararam.
    @State private var lastSpot = 0
    /// Opção do menu sob o ponteiro.
    @State private var preview: Int?
    @State private var aim: Aim?
    /// Onde a mira está, pelo mouse ou pelas setas.
    @State private var aimPlace: Place?
    @FocusState private var isFocused: Bool
    @Environment(\.displayScale) private var displayScale

    private static let bars: CGFloat = 34 + 52 + 16

    var body: some View {
        GeometryReader { proxy in
            let unit = max(8, floor(min(proxy.size.width / ArraialState.width,
                                        (proxy.size.height - Self.bars) / ArraialState.height) * 2) / 2)
            let field = CGSize(width: unit * ArraialState.width, height: unit * ArraialState.height)
            VStack(spacing: 8) {
                Live(session: session) { state, _ in
                    TopBar(values: HudValues(state)) { send(.callWave) }.equatable()
                }
                ZStack(alignment: .topLeading) {
                    Live(session: session) { state, _ in
                        FieldScenery(stage: state.options.stage, unit: unit).equatable()
                    }
                    canvas(unit: unit)
                    if let selection, aim == nil {
                        Live(session: session) { state, _ in
                            if !ArraialRules.status(of: state).isFinished {
                                let spot = state.stage.spots[selection]
                                SpotMenu(values: .init(state, spot: selection),
                                         center: CGPoint(x: spot.x * unit, y: (spot.y - 0.3) * unit), field: field,
                                         send: act, setRally: { startAim(.rally(spot: selection)) }, preview: $preview)
                                    .equatable()
                            }
                        }
                    }
                }
                .frame(width: field.width, height: field.height)
                Live(session: session) { state, _ in
                    PowerBar(values: HudValues(state), aim: aim, prompt: prompt(state), choose: startAim) { send(.heroSkill) }
                        .equatable()
                }
            }
            .frame(width: max(field.width, min(proxy.size.width, 480)))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: selection) { if let selection { lastSpot = selection } }
        .onChange(of: session.isPaused) { Task { isFocused = true } }
        .onChange(of: session.isPreparing) {
            (selection, aim, preview, lastSpot) = (nil, nil, nil, 0)
            Task { isFocused = true }
        }
    }

    private func prompt(_ state: ArraialState) -> String? {
        if let aim { return aim.prompt }
        guard !state.hasStarted else { return nil }
        return state.towers.allSatisfy { $0 == nil }
            ? "Clique em um terreno para construir" : "Pronto? Chame a primeira onda"
    }

    // MARK: Campo

    private func canvas(unit: CGFloat) -> some View {
        Live(session: session) { state, progress in
            let drawing = FieldDrawing(
                state: state, ahead: session.isRunning ? progress : 0, unit: unit, sprites: sprites,
                selection: selection, reach: reach(state), aim: aim, aimPlace: aimPlace)
            Canvas { context, _ in
                MainActor.assumeIsolated {
                    sprites.prepare(unit: unit, scale: displayScale)
                    drawing.draw(&context)
                }
            }
        }
        .clipShape(.rect(cornerRadius: unit * 0.5))
        .contentShape(.rect)
        .onContinuousHover { phase in
            guard aim != nil, case .active(let location) = phase else { return }
            aimPlace = Place(location.x / unit, location.y / unit)
        }
        .gesture(SpatialTapGesture().onEnded { click(Place($0.location.x / unit, $0.location.y / unit)) })
        .overlay {
            // Como nos jogos de herói: o botão direito manda andar.
            RightClick { location in
                aim = nil
                send(.moveHero(Place(location.x / unit, location.y / unit)))
            }
        }
        .accessibilityHidden(true)
        .overlay {
            Live(session: session) { state, _ in
                FieldLabel(label: label(state), value: selection.map { describe($0, state) } ?? "").equatable()
            }
        }
    }

    private func label(_ state: ArraialState) -> String {
        "\(state.stage.name): onda \(state.wave) de \(state.totalWaves), \(quantity(state.lives, "vida", "vidas")), \(quantity(state.gold, "moeda", "moedas")), "
            + "\(quantity(state.enemies.count, "inimigo", "inimigos")) no campo"
    }

    private func describe(_ spot: Int, _ state: ArraialState) -> String {
        let name = state.towers[spot].map { "\($0.path?.name ?? $0.kind.name), nível \($0.level)" } ?? "vazio"
        return "Terreno \(spot + 1) de \(state.towers.count): \(name)"
    }

    /// Alcance da torre escolhida, ou de como ela vai ficar com a opção sob o ponteiro.
    private func reach(_ state: ArraialState) -> (center: Place, radius: Double)? {
        guard let selection else { return nil }
        let center = state.stage.spots[selection]
        if let tower = state.towers[selection] {
            if let preview, preview < 2, tower.level < Tower.topLevel {
                let path = tower.needsPath ? tower.kind.paths[preview] : tower.path
                return (center, tower.kind.stats(level: tower.level + 1, path: path).range)
            }
            return (center, tower.stats(state.options.talents).range)
        }
        guard let preview, TowerKind.allCases.indices.contains(preview) else { return nil }
        return (center, TowerKind.allCases[preview].stats(level: 1, path: nil).range)
    }

    // MARK: Ações

    private func send(_ input: ArraialInput) { _ = session.send(input) }

    /// Ação do menu de um terreno. Depois de construir ou vender, o menu fecha.
    private func act(_ input: ArraialInput) {
        guard session.send(input) else { return }
        preview = nil
        switch input {
        case .setTargeting: break
        default: selection = nil
        }
        isFocused = true
    }

    private func startAim(_ new: Aim) {
        guard session.run != nil else { return }
        isFocused = true
        if aim == new {
            aim = nil
            return
        }
        aim = new
        aimPlace = switch new {
        case .hero: state.heroFighter.position
        case .rally(let spot): state.towers[spot]?.rally
        default: state.enemies.max { $0.distance < $1.distance }?.position ?? state.stage.heroStart
        }
    }

    private func confirmAim(at place: Place) {
        guard let aim else { return }
        if session.send(aim.input(at: place)) { self.aim = nil }
    }

    private func click(_ place: Place) {
        guard session.run != nil else { return }
        isFocused = true
        if aim != nil {
            aimPlace = place
            return confirmAim(at: place)
        }
        // A torre sobe acima do terreno: o clique vale no corpo dela também.
        let spots = state.stage.spots
        let near = spots.indices.filter { abs(spots[$0].x - place.x) < 0.75 && place.y - spots[$0].y < 0.6 && spots[$0].y - place.y < 1.3 }
            .min { spots[$0].distance(to: place) < spots[$1].distance(to: place) }
        if near == nil, state.heroFighter.isStanding, state.heroFighter.position.distance(to: place + Place(0, 0.4)) < 0.6 {
            selection = nil
            return startAim(.hero)
        }
        preview = nil
        selection = near == selection ? nil : near
    }

    // MARK: Teclado

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), session.run != nil,
              !session.status.isFinished else { return .ignored }
        if let step = direction(press.key) {
            move(step)
            return .handled
        }
        switch press.key {
        case .escape:
            guard aim != nil || selection != nil else { return .ignored }
            if aim != nil { aim = nil } else { selection = nil }
            return .handled
        case .return, .space:
            if let aimPlace, aim != nil { confirmAim(at: aimPlace) } else { upgrade() }
            return .handled
        case .delete, .deleteForward:
            if let selection { act(.sell(spot: selection)) }
            return .handled
        default: break
        }
        guard press.phase == .down else { return .ignored }
        switch press.characters.lowercased() {
        case "q": if state.stormCooldown == 0, state.hasStarted { startAim(.storm) }
        case "w": if state.militiaCooldown == 0 { startAim(.militia) }
        case "e": send(.heroSkill)
        case "h": if state.heroFighter.isStanding { startAim(.hero) }
        case "n": send(.callWave)
        case "u": upgrade()
        case "x": if let selection { act(.sell(spot: selection)) }
        case "t":
            guard let selection, let tower = state.towers[selection] else { break }
            if tower.kind == .barracks { startAim(.rally(spot: selection)) } else {
                let all = Targeting.allCases
                act(.setTargeting(spot: selection, all[(all.firstIndex(of: tower.targeting)! + 1) % all.count]))
            }
        case let digit where "1234".contains(digit) && !digit.isEmpty:
            guard let selection, let index = Int(digit).map({ $0 - 1 }) else { break }
            if let tower = state.towers[selection] {
                if tower.needsPath, index < 2 { act(.choosePath(spot: selection, tower.kind.paths[index])) }
            } else {
                act(.build(spot: selection, TowerKind.allCases[index]))
            }
        default: return .ignored
        }
        return .handled
    }

    private func upgrade() {
        guard let selection, let tower = state.towers[selection], !tower.needsPath else { return }
        act(.upgrade(spot: selection))
    }

    private func direction(_ key: KeyEquivalent) -> Place? {
        switch key {
        case .leftArrow: Place(-1, 0)
        case .rightArrow: Place(1, 0)
        case .upArrow: Place(0, -1)
        case .downArrow: Place(0, 1)
        default: nil
        }
    }

    /// Com mira, desloca a mira; sem ela, vai ao terreno mais próximo naquela direção.
    private func move(_ step: Place) {
        if aim != nil {
            let place = (aimPlace ?? state.stage.heroStart) + step * 0.5
            aimPlace = Place(min(max(place.x, 0), ArraialState.width), min(max(place.y, 0), ArraialState.height))
            return
        }
        let spots = state.stage.spots
        guard let selection else {
            self.selection = min(lastSpot, spots.count - 1)
            return
        }
        let origin = spots[selection]
        var best: (spot: Int, cost: Double)?
        for spot in spots.indices where spot != selection {
            let gap = spots[spot] - origin
            let ahead = gap.x * step.x + gap.y * step.y
            let aside = abs(gap.x * step.y) + abs(gap.y * step.x)
            guard ahead > 0.3 else { continue }
            let cost = ahead + aside * 2
            if best == nil || cost < best!.cost { best = (spot, cost) }
        }
        if let best {
            preview = nil
            self.selection = best.spot
        }
    }
}

/// A parte da tela que acompanha a partida quadro a quadro.
private struct Live<Content: View>: View {
    let session: RealtimeSession<ArraialRules>
    @ViewBuilder let content: (ArraialState, Double) -> Content

    var body: some View {
        if let run = session.run { content(run.state, run.progress) }
    }
}

/// O campo para leitores de tela, refeito só quando o texto muda.
private struct FieldLabel: View, Equatable {
    let label: String
    let value: String

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(value)
    }
}

/// Recebe só o botão direito; todo o resto passa para a view de baixo.
private struct RightClick: NSViewRepresentable {
    let action: (CGPoint) -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.action = action }

    final class Catcher: NSView {
        var action: ((CGPoint) -> Void)?
        override var isFlipped: Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .rightMouseDown ? super.hitTest(point) : nil
        }

        override func rightMouseDown(with event: NSEvent) { action?(convert(event.locationInWindow, from: nil)) }
    }
}
