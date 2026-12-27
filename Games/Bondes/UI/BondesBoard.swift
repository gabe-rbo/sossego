import AppKit
import ArcadeKit
import BondesRules
import ChimeKit
import SuiteUI
import SwiftUI

/// O campo com as barras: desenho, mouse e teclado.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`.
struct BondesBoard: View {
    let session: RealtimeSession<BondesRules>
    let chimes: Chimes

    /// A posição no momento de uma ação do jogador. O tabuleiro só existe enquanto há partida.
    private var state: BondesState { session.run!.state }

    @State private var draft: Draft?
    /// Onde o botão do mouse desceu, e se já virou arrasto.
    @State private var press: (point: CGPoint, isDrag: Bool)?
    @State private var selection: Int?
    @State private var aim: Aim?
    /// Ponto do teclado.
    @State private var cursor: Int?
    @State private var hovered: Int?
    @State private var notice: String?
    @State private var noticeTask: Task<Void, Never>?
    @FocusState private var isFocused: Bool

    private static let bars: CGFloat = 32 + 54 + 16

    var body: some View {
        GeometryReader { proxy in
            let width = floor(min(proxy.size.width, (proxy.size.height - Self.bars) * Town.width / Town.height))
            let field = CGSize(width: max(width, 100), height: max(width, 100) * Town.height / Town.width)
            VStack(spacing: 8) {
                Live(session: session) { state, _ in
                    TopBar(values: ScoreValues(state, selection: selection), selection: selection, openLoop: openLoop, retire: retire, erase: erase).equatable()
                }
                map(field)
                Live(session: session) { state, _ in
                    ShopBar(values: ShopValues(state), selection: selection, aim: aim, select: choose,
                            buyLine: buyLine, buy: buy).equatable()
                }
            }
            .frame(width: max(field.width, min(proxy.size.width, 520)))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: session.isPaused) { Task { isFocused = true } }
        .onChange(of: session.isPreparing) { reset() }
        .background { Live(session: session) { state, _ in Sounds(chimes: chimes, values: .init(state)).equatable() } }
    }

    private func reset() {
        (draft, press, selection, aim, cursor, hovered, notice) = (nil, nil, nil, nil, nil, nil, nil)
        firstStop = nil
        Task { isFocused = true }
    }

    // MARK: Campo

    private func map(_ field: CGSize) -> some View {
        ZStack {
            Live(session: session) { state, progress in
                let camera = Camera(fieldWidth: field.width, viewWidth: state.viewWidth)
                let network = network(state)
                SceneryView(town: state.options.town, camera: camera).equatable()
                NetworkView(state: state, network: network, camera: camera, selection: selection).equatable()
                StopsView(stops: state.stops.map { StopValues($0, clock: state.clock) }, camera: camera).equatable()
                let drawing = TrafficDrawing(
                    state: state, network: network, camera: camera, ahead: session.isRunning ? progress : 0,
                    selection: selection, cursor: cursor ?? (draft == nil ? hovered : nil))
                Canvas { context, _ in
                    drawing.draw(in: context)
                    if let draft { drawLoose(draft, state, camera, context) }
                }
                QueuesView(state, network: network, camera: camera).equatable()
            }
        }
        .frame(width: field.width, height: field.height)
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag($0, field) }
                .onEnded { release($0, field) })
        .onContinuousHover { phase in
            guard session.hasRun else { return }
            let new: Int? = if case .active(let location) = phase { stop(at: location, camera(field)) } else { nil }
            if new != hovered { hovered = new }
        }
        .overlay { RightClick { removeStop(at: $0, field) } }
        .overlay(alignment: .bottom) {
            Live(session: session) { state, _ in HintView(text: hint(state)).equatable() }
        }
        .accessibilityHidden(true)
        .overlay {
            Live(session: session) { state, _ in
                FieldLabel(label: label(state), value: cursor.map { describe($0, state) } ?? "").equatable()
            }
        }
    }

    /// As linhas como vão ficar se o jogador soltar agora.
    private func network(_ state: BondesState) -> Network {
        var lines = state.lines
        if let draft, lines.indices.contains(draft.line) {
            lines[draft.line] = Line(stops: draft.stops, isLoop: draft.isLoop)
        }
        return networks.network(state, lines: lines)
    }

    @State private var networks = NetworkCache()

    private func camera(_ field: CGSize) -> Camera { Camera(fieldWidth: field.width, viewWidth: state.viewWidth) }

    /// O trilho solto que segue o ponteiro.
    private func drawLoose(_ draft: Draft, _ state: BondesState, _ camera: Camera, _ context: GraphicsContext) {
        let unit = camera.unit, color = draft.blocked == nil ? Palette.line(draft.line) : Palette.danger
        // Parado em um ponto que já entrou na linha, não há trilho solto.
        guard draft.blocked != nil || draft.inside.map({ !draft.stops.contains($0) }) ?? true else { return }
        for anchor in draft.anchors {
            let start = state.stops[anchor].position, along = draft.pointer - start
            let gap = along.length
            guard gap > TrafficDrawing.plaza else { continue }
            var path = Path()
            path.move(to: camera.point(start + along * (TrafficDrawing.plaza / gap)))
            path.addLine(to: camera.point(draft.pointer))
            context.stroke(path, with: .color(color.opacity(0.85)),
                           style: StrokeStyle(lineWidth: 0.26 * unit, lineCap: .round, dash: draft.blocked == nil ? [] : [0.3 * unit, 0.35 * unit]))
        }
        context.fill(camera.circle(draft.pointer, 0.24), with: .color(color))
        context.stroke(camera.circle(draft.pointer, 0.24), with: .color(Palette.paper), lineWidth: max(1.5, 0.06 * unit))
    }

    private func hint(_ state: BondesState) -> String? {
        if let aim { return aim.prompt }
        if let notice { return notice }
        guard draft == nil else { return nil }
        if state.lines.allSatisfy({ !$0.isDrawn }) { return "Arraste de um ponto a outro para criar uma linha" }
        if state.delivered < 3 { return "Cada pessoa quer ir a um lugar com a figura dela" }
        if let idle = state.lines.indices.first(where: { state.lines[$0].isDrawn && state.trams(on: $0) == 0 }) {
            return "A linha \(idle + 1) está sem bonde"
        }
        if let lost = state.stops.indices.first(where: { index in
            state.clock - state.stops[index].openedAt > 600 && !state.lines.contains { $0.stops.contains(index) }
        }) { return "\(state.stops[lost].place.name): ponto ainda sem linha" }
        return nil
    }

    private func say(_ text: String) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { notice = nil }
        }
    }

    private func label(_ state: BondesState) -> String {
        let full = state.stops.filter(\.isCrowded).count
        return "\(state.town.name): \(quantity(state.stops.count, "ponto", "pontos")), \(quantity(state.lines.filter(\.isDrawn).count, "linha", "linhas")), \(quantity(state.delivered, "passageiro entregue", "passageiros entregues")), "
            + "\(quantity(full, "ponto lotado", "pontos lotados"))"
    }

    private func describe(_ index: Int, _ state: BondesState) -> String {
        let stop = state.stops[index]
        let lines = state.lines.indices.filter { state.lines[$0].stops.contains(index) }.map { "\($0 + 1)" }.joined(separator: ", ")
        return "\(stop.place.name), ponto \(index + 1): \(stop.waiting.count) esperando, " + (lines.isEmpty ? "sem linha" : "linhas \(lines)")
    }

    // MARK: Mouse

    private func stop(at point: CGPoint, _ camera: Camera) -> Int? {
        let place = camera.place(point), reach = max(0.85, 20 / camera.unit)
        return state.stops.indices.map { ($0, (state.stops[$0].position - place).length) }
            .filter { $0.1 < reach }.min { $0.1 < $1.1 }?.0
    }

    /// Linha e trecho sob o ponteiro.
    private func segment(at point: CGPoint, _ camera: Camera) -> (line: Int, index: Int)? {
        let place = camera.place(point), network = network(state)
        var best: (gap: Double, line: Int, index: Int)?
        for (number, line) in state.lines.enumerated() {
            for (index, pair) in line.segments.enumerated() {
                let track = state.track(pair.0, pair.1)
                // O desvio de cada faixa separa linhas que correm juntas.
                let along = track.end - track.start, shift = network.offset(pair.0, pair.1, line: number)
                let moved = place - Vector(-along.y, along.x) * (shift / along.length)
                let gap = track.distance(to: moved) - (selection == number ? 0.05 : 0)
                if gap < max(0.32, 9 / camera.unit), best == nil || gap < best!.gap { best = (gap, number, index) }
            }
        }
        return best.map { ($0.line, $0.index) }
    }

    private func handle(at point: CGPoint, _ camera: Camera) -> Handle? {
        let place = camera.place(point), reach = max(0.42, 13 / camera.unit)
        return network(state).handles.filter { ($0.position - place).length < reach }
            .min { ($0.position - place).length < ($1.position - place).length }
    }

    private func drag(_ value: DragGesture.Value, _ field: CGSize) {
        guard session.hasRun, !session.status.isFinished else { return }
        let camera = camera(field)
        if press == nil {
            press = (value.startLocation, false)
            isFocused = true
            cursor = nil
        }
        guard hypot(value.translation.width, value.translation.height) > 4 || press!.isDrag else { return }
        if !press!.isDrag {
            press!.isDrag = true
            aim = nil
            draft = begin(at: value.startLocation, camera)
        }
        guard draft != nil else { return }
        // Um arrasto rápido pode pular um ponto entre dois eventos: percorre o caminho todo.
        let from = draft!.pointer, to = camera.place(value.location)
        let steps = min(60, max(1, Int(((to - from).length / 0.3).rounded(.up))))
        for step in 1...steps {
            let place = from + (to - from) * (Double(step) / Double(steps))
            draft!.pointer = place
            enter(stop(at: camera.point(place), camera))
        }
    }

    private func enter(_ stop: Int?) {
        guard var moved = draft else { return }
        let change = moved.enter(stop, in: state)
        draft = moved
        switch change {
        case .none: break
        case .added:
            chimes.play(.pluck, note: pentatonic(moved.stops.count + 2))
            tap()
        case .removed:
            chimes.play(.wood, note: 64)
            tap()
        case .blocked: say("Falta ponte para cruzar a água. Compre uma embaixo.")
        }
    }

    private func tap() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }

    private func begin(at point: CGPoint, _ camera: Camera) -> Draft? {
        let place = camera.place(point), state = state
        if let handle = handle(at: point, camera) {
            return Draft(line: handle.line, extending: state.lines[handle.line], fromStart: handle.isStart, inside: nil, at: place)
        }
        if let stop = stop(at: point, camera) {
            let free = state.lines.indices.filter { !state.lines[$0].isDrawn }
            if let line = free.first(where: { $0 == selection }) ?? free.first {
                selection = nil
                return Draft(line: line, from: stop, at: place)
            }
            let ends = state.lines.indices.filter { number in
                let line = state.lines[number]
                return !line.isLoop && (line.stops.first == stop || line.stops.last == stop)
            }
            if let line = ends.first(where: { $0 == selection }) ?? ends.first {
                return Draft(line: line, extending: state.lines[line], fromStart: state.lines[line].stops.first == stop,
                             inside: stop, at: place)
            }
            say("Todas as linhas estão em uso. Puxe uma ponta ou o meio de um trilho.")
            return nil
        }
        if let hit = segment(at: point, camera) {
            return Draft(line: hit.line, pulling: state.lines[hit.line], segment: hit.index, at: place)
        }
        return nil
    }

    private func release(_ value: DragGesture.Value, _ field: CGSize) {
        defer {
            press = nil
            draft = nil
        }
        guard session.hasRun, let press else { return }
        if press.isDrag {
            // Uma linha nova que não saiu do lugar não é uma jogada.
            if let draft, draft.stops.count > 1 || state.lines[draft.line].isDrawn { commit(draft.input) }
        } else {
            click(value.location, camera(field))
        }
    }

    private func click(_ point: CGPoint, _ camera: Camera) {
        let stop = stop(at: point, camera)
        if aim == .shelter {
            guard let stop else { return aim = nil }
            return shelter(stop)
        }
        let line = handle(at: point, camera)?.line ?? (stop == nil ? segment(at: point, camera)?.line : nil)
        if aim != nil {
            // Um clique em um ponto vale se só uma linha passa por ele.
            let through = stop.map { stop in state.lines.indices.filter { state.lines[$0].stops.contains(stop) } } ?? []
            guard let line = line ?? (through.count == 1 ? through[0] : nil) else { return aim = nil }
            return equip(line)
        }
        selection = line == selection ? nil : line
    }

    /// Botão direito: tira o ponto da linha escolhida, ou da única que passa por ele.
    private func removeStop(at point: CGPoint, _ field: CGSize) {
        guard session.hasRun, let stop = stop(at: point, camera(field)) else { return }
        let through = state.lines.indices.filter { state.lines[$0].stops.contains(stop) }
        guard let number = through.first(where: { $0 == selection }) ?? (through.count == 1 ? through[0] : nil) else {
            if through.count > 1 { say("Escolha antes a linha de onde tirar o ponto") }
            return
        }
        let line = state.lines[number], stops = line.stops.filter { $0 != stop }
        commit(.setRoute(line: number, stops: stops.count > 1 ? stops : [], isLoop: line.isLoop && stops.count > 2))
    }

    // MARK: Ações

    private func commit(_ input: BondesInput) {
        if case .setRoute(let line, let stops, let isLoop) = input {
            let old = state.lines[line]
            // Pegar e soltar no mesmo lugar não muda nada.
            if old.isLoop == isLoop, old.stops == stops || old.stops == stops.reversed() { return }
            if !session.send(input) {
                if case .needsBridge = BondesRules.problem(line: line, stops: stops, isLoop: isLoop, in: state) {
                    say("Falta ponte para esse caminho")
                }
            } else {
                chimes.play(.pluck, note: pentatonic(stops.isEmpty ? 0 : 7))
            }
        } else {
            session.send(input)
        }
    }

    private func choose(_ line: Int) {
        isFocused = true
        if aim == .tram || aim == .trailer { return equip(line) }
        aim = nil
        selection = selection == line ? nil : line
    }

    /// Põe o bonde ou o reboque da mira nesta linha.
    private func equip(_ line: Int) {
        defer { aim = nil }
        guard state.lines[line].isDrawn else { return say("Desenhe a linha \(line + 1) antes") }
        let isTram = aim == .tram
        if session.send(isTram ? .addTram(line: line) : .addTrailer(line: line)) {
            chimes.play(.bell, note: isTram ? 74 : 78, volume: 0.2)
        } else if !isTram {
            say(state.trams(on: line) == 0 ? "Ponha um bonde na linha antes" : "Os bondes desta linha já têm três reboques")
        }
    }

    private func shelter(_ stop: Int) {
        aim = nil
        if session.send(.buyShelter(stop: stop)) { chimes.play(.bell, note: 69, volume: 0.2) } else {
            say("Este ponto já tem abrigo")
        }
    }

    private func buy(_ item: Purchase) {
        isFocused = true
        let new: Aim
        switch item {
        case .line: return buyLine()
        case .bridge:
            if session.send(.buyBridge) { chimes.play(.bell, note: 66, volume: 0.2) }
            return
        case .tram: new = .tram
        case .trailer: new = .trailer
        case .shelter: new = .shelter
        }
        if aim == new { return aim = nil }
        aim = new
        // Com uma linha escolhida, ou o teclado em um ponto, já se sabe onde.
        if new != .shelter, let selection, state.lines[selection].isDrawn { equip(selection) }
        if new == .shelter, let cursor { shelter(cursor) }
    }

    private func buyLine() {
        isFocused = true
        guard session.send(.buyLine) else { return }
        chimes.play(.bell, note: 71, volume: 0.2)
        say("Linha \(state.lines.count) liberada")
    }

    private func openLoop() {
        guard let selection else { return }
        commit(.setRoute(line: selection, stops: state.lines[selection].stops, isLoop: false))
    }

    private func retire() { if let selection { commit(.removeTram(line: selection)) } }

    private func erase() {
        guard let selection else { return }
        commit(.setRoute(line: selection, stops: [], isLoop: false))
    }

    // MARK: Teclado

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        // Esc larga o trajeto que o mouse está puxando. O resto do arrasto já não faz nada.
        if press.key == .escape, draft != nil {
            draft = nil
            return .handled
        }
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), session.hasRun,
              !session.status.isFinished, draft == nil else { return .ignored }
        if let step = direction(press.key) {
            move(step)
            return .handled
        }
        guard press.phase == .down else { return .ignored }
        switch press.key {
        case .escape:
            guard aim != nil || selection != nil || cursor != nil else { return .ignored }
            if aim != nil { aim = nil } else if selection != nil { selection = nil } else { cursor = nil }
            return .handled
        case .return, .space:
            toggleStop()
            return .handled
        // O teclado do Mac manda U+007F, e `.delete` é U+0008.
        case .delete, .deleteForward, "\u{7F}":
            erase()
            return .handled
        default: break
        }
        let values = ShopValues(state)
        func shop(_ item: Purchase, stock: Int = 0) {
            stock > 0 || values.canPay(item) ? buy(item) : say("Faltam \(values.price(item) - state.coins) passagens")
        }
        switch press.characters.lowercased() {
        case "b": shop(.tram, stock: values.spareTrams)
        case "r": shop(.trailer, stock: values.spareTrailers)
        case "a": shop(.shelter)
        case "o": shop(.bridge)
        case "l": if values.lines.count < BondesState.maxLines { shop(.line) }
        case "-": retire()
        case "i":
            // Troca a ponta em que o teclado acrescenta pontos.
            guard let selection, state.lines[selection].isDrawn, !state.lines[selection].isLoop else { break }
            session.send(.setRoute(line: selection, stops: state.lines[selection].stops.reversed(), isLoop: false))
            say("Agora a linha cresce pela outra ponta")
        case let digit where "1234567".contains(digit) && !digit.isEmpty:
            guard let line = Int(digit).map({ $0 - 1 }), state.lines.indices.contains(line) else { break }
            choose(line)
        default: return .ignored
        }
        return .handled
    }

    private func direction(_ key: KeyEquivalent) -> Vector? {
        switch key {
        case .leftArrow: Vector(-1, 0)
        case .rightArrow: Vector(1, 0)
        case .upArrow: Vector(0, -1)
        case .downArrow: Vector(0, 1)
        default: nil
        }
    }

    /// Vai ao ponto mais próximo naquela direção.
    private func move(_ step: Vector) {
        guard let cursor else { return cursor = hovered ?? 0 }
        let origin = state.stops[cursor].position
        func cost(_ index: Int) -> Double? {
            let gap = state.stops[index].position - origin
            let ahead = gap.x * step.x + gap.y * step.y, aside = abs(gap.x * step.y) + abs(gap.y * step.x)
            return index != cursor && ahead > 0.3 ? ahead + aside * 2 : nil
        }
        let best = state.stops.indices.compactMap { index in cost(index).map { (index, $0) } }.min { $0.1 < $1.1 }
        if let best { self.cursor = best.0 }
    }

    /// Primeiro ponto de uma linha nova do teclado, à espera do segundo.
    @State private var firstStop: (line: Int, stop: Int)?

    /// Acrescenta o ponto à ponta da linha escolhida, fecha o círculo ou tira o último.
    private func toggleStop() {
        guard let cursor else { return cursor = hovered ?? 0 }
        if aim == .shelter { return shelter(cursor) }
        guard let number = selection ?? state.lines.indices.first(where: { !state.lines[$0].isDrawn }) else {
            return say("Escolha uma linha com os números")
        }
        selection = number
        let line = state.lines[number]
        guard line.isDrawn else {
            if let first = firstStop, first.line == number, first.stop != cursor {
                firstStop = nil
                return commit(.setRoute(line: number, stops: [first.stop, cursor], isLoop: false))
            }
            firstStop = (number, cursor)
            return say("Linha \(number + 1) começa em \(state.stops[cursor].place.name). Escolha o próximo ponto")
        }
        var stops = line.stops
        if line.isLoop {
            guard cursor == stops[0] else { return say("Volte ao começo da linha para abrir o círculo") }
            commit(.setRoute(line: number, stops: stops, isLoop: false))
        } else if cursor == stops.last {
            stops.removeLast()
            commit(.setRoute(line: number, stops: stops.count > 1 ? stops : [], isLoop: false))
        } else if cursor == stops[0], stops.count > 2 {
            commit(.setRoute(line: number, stops: stops, isLoop: true))
        } else if stops.contains(cursor) {
            say("A linha já passa por aqui")
        } else {
            commit(.setRoute(line: number, stops: stops + [cursor], isLoop: false))
        }
    }
}

/// Guarda a última rede montada: procurar lugar para as placas a cada quadro sairia caro.
@MainActor
private final class NetworkCache {
    private var key: (lines: [Line], stops: Int, first: Vector, width: Double)?
    private var network: Network?

    func network(_ state: BondesState, lines: [Line]) -> Network {
        if let network, let key, key.lines == lines, key.stops == state.stops.count, key.first == state.stops[0].position, key.width == state.viewWidth {
            return network
        }
        let fresh = Network(state, lines: lines)
        (key, network) = ((lines, state.stops.count, state.stops[0].position, state.viewWidth), fresh)
        return fresh
    }
}

/// A parte da tela que acompanha a partida quadro a quadro.
private struct Live<Content: View>: View {
    let session: RealtimeSession<BondesRules>
    @ViewBuilder let content: (BondesState, Double) -> Content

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

/// Transforma o que acontece na cidade em notas.
private struct Sounds: View, Equatable {
    struct Values: Equatable {
        var delivered, stops, alarm, medals: Int
        var isClosed: Bool

        init(_ state: BondesState) {
            delivered = state.delivered
            stops = state.stops.count
            // Um toque ao lotar e outro perto do fim.
            alarm = state.stops.reduce(0) { $0 + ($1.crowding > 0.75 ? 2 : $1.crowding > 0.25 ? 1 : 0) }
            medals = state.medals
            isClosed = state.closedStop != nil
        }
    }

    let chimes: Chimes
    let values: Values

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        Color.clear.onChange(of: values) { old, new in
            // Partida nova: os números só voltam atrás aí.
            guard new.delivered >= old.delivered, new.stops >= old.stops else { return }
            if new.isClosed, !old.isClosed { return chimes.play(.low, note: 45, volume: 0.4) }
            if new.medals > old.medals { chimes.play(.bell, note: 86, volume: 0.3) }
            if new.stops > old.stops { chimes.play(.bell, note: pentatonic(new.stops % 5 + 5), volume: 0.2) }
            if new.alarm > old.alarm { chimes.play(.low, note: 52, volume: 0.35) }
            // Um arpejo que sobe e desce, uma nota por passageiro.
            if new.delivered > old.delivered {
                let step = new.delivered % 14
                chimes.play(.pluck, note: pentatonic(step < 8 ? step : 14 - step), volume: 0.13)
            }
        }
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
