import AppKit
import ArcadeKit
import ChimeKit
import SuiteUI
import SwiftUI
import VaivemRules

/// O campo com as barras: desenho, mouse e teclado.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`.
struct VaivemBoard: View {
    let session: RealtimeSession<VaivemRules>
    let chimes: Chimes

    /// A posição no momento de uma ação do jogador. O tabuleiro só existe enquanto há partida.
    private var state: VaivemState { session.run!.state }

    @State private var tool = Tool.road
    @State private var sketch: Sketch?
    /// Onde o botão do mouse desceu, e se já virou arrasto.
    @State private var press: (point: CGPoint, isDrag: Bool)?
    /// Começo de um viaduto escolhido com um clique ou com o teclado.
    @State private var anchor: Int?
    /// Casa do teclado.
    @State private var cursor: Int?
    @State private var isPenDown = false
    @State private var notice: String?
    @State private var noticeTask: Task<Void, Never>?
    @FocusState private var isFocused: Bool

    private static let bars: CGFloat = 32 + 54 + 16

    var body: some View {
        GeometryReader { proxy in
            let width = max(100, floor(min(proxy.size.width, (proxy.size.height - Self.bars) * Hex.width / Hex.height)))
            let field = CGSize(width: width, height: width * Hex.height / Hex.width)
            VStack(spacing: 8) {
                Live(session: session) { state, _ in TopBar(values: ScoreValues(state)).equatable() }
                map(field)
                Live(session: session) { state, _ in
                    ShopBar(values: ShopValues(state), tool: tool, choose: choose, buyTiles: buyTiles).equatable()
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
        (tool, sketch, press, anchor, cursor, isPenDown, notice) = (.road, nil, nil, nil, nil, false, nil)
        Task { isFocused = true }
    }

    // MARK: Campo

    private func map(_ field: CGSize) -> some View {
        ZStack {
            Live(session: session) { state, progress in
                let camera = Camera(fieldWidth: field.width, viewWidth: state.viewWidth)
                SceneryView(region: state.options.region, camera: camera).equatable()
                if sketch != nil || cursor != nil { GridView(region: state.options.region, camera: camera).equatable() }
                RoadsView(state: state, camera: camera).equatable()
                let cars = CarsDrawing(state: state, camera: camera, ahead: session.isRunning ? progress : 0)
                Canvas { context, _ in cars.draw(in: context) }
                BuildingsView(buildings: Building.all(state, settled: true).map(\.building), camera: camera).equatable()
                OrdersView(state, camera: camera).equatable()
                let signals = SignalsDrawing(state: state, camera: camera, sketch: sketch, anchor: anchor, cursor: cursor, isPenDown: isPenDown)
                Canvas { context, _ in signals.draw(in: context) }
            }
        }
        .frame(width: field.width, height: field.height)
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag($0, field) }
                .onEnded { release($0, field) })
        .overlay { RightDrag(changed: { eraseDrag($0, field) }, ended: { sketch = nil }) }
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

    private func camera(_ field: CGSize) -> Camera { Camera(fieldWidth: field.width, viewWidth: state.viewWidth) }

    private func hint(_ state: VaivemState) -> String? {
        guard state.closedShop == nil else { return nil }
        if let notice { return notice }
        if let prompt = tool.prompt { return prompt }
        guard sketch == nil else { return nil }
        if state.homes.allSatisfy({ state.roads[$0.cell] == 0 }) {
            return "Arraste de uma casa até a entrada do comércio da mesma cor"
        }
        if state.delivered < 3 { return "Ligue todas as casas: os carros buscam as caixas sozinhos" }
        if state.homes.contains(where: { state.roads[$0.cell] == 0 && state.clock - $0.openedAt > 480 }) {
            return state.tiles == 0 ? "Sem ladrilhos: compre mais com L ou apague ruas sem uso" : "Há uma casa ainda sem rua"
        }
        return nil
    }

    private func say(_ text: String) {
        guard notice != text else { return }
        notice = text
        noticeTask?.cancel()
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { notice = nil }
        }
    }

    private func missing(_ price: Int) -> String {
        let count = price - state.coins
        return (count == 1 ? "Falta " : "Faltam ") + quantity(count, "moeda", "moedas")
    }

    private func complain(_ problem: BuildProblem) {
        switch problem {
        case .rock: say("Não dá para abrir rua na pedra")
        case .noTiles: say("Faltam ladrilhos. Compre mais com L ou apague ruas sem uso")
        case .needsCrossing: say("A rotatória vai onde três ou mais ruas se encontram")
        case .tooShort: say("O viaduto precisa de pelo menos três casas de distância")
        case .noMoney: say("Faltam moedas")
        case .building, .invalid: break
        }
    }

    private func label(_ state: VaivemState) -> String {
        let loose = state.homes.filter { state.roads[$0.cell] == 0 }.count, full = state.shops.filter(\.isCrowded).count
        return "\(state.region.name): \(quantity(state.homes.count, "casa", "casas")), \(loose) sem rua, \(quantity(state.shops.count, "comércio", "comércios")), \(quantity(full, "lotado", "lotados")), "
            + "\(quantity(state.delivered, "entrega", "entregas"))"
    }

    private func describe(_ cell: Int, _ state: VaivemState) -> String {
        let place = "fileira \(cell / Hex.columns + 1), coluna \(cell % Hex.columns + 1): "
        if let home = state.home(at: cell) {
            return place + "casa da cor \(Trade.name(state.homes[home].kind)), " + (state.roads[cell] == 0 ? "sem rua" : "com rua")
        }
        if let shop = state.shop(at: cell) { return place + "\(Trade.name(state.shops[shop].kind)), \(quantity(state.shops[shop].orders, "pedido", "pedidos"))" }
        if let shop = state.shops.first(where: { $0.gate == cell }) { return place + "entrada: \(Trade.name(shop.kind))" }
        if state.isPaved(cell) { return place + (state.roundabouts.contains(cell) ? "rotatória" : "rua com " + quantity(state.degree(cell), "ligação", "ligações")) }
        return place + ["terra", "água", "pedra"][state.region.ground[cell] == .land ? 0 : state.region.ground[cell] == .water ? 1 : 2]
    }

    // MARK: Mouse

    /// Casa cujo centro está perto do ponteiro. Nas beiradas não há nenhuma, para um arrasto na diagonal não
    /// pegar as vizinhas.
    private func cell(at place: Vector, reach: Double) -> Int? {
        Hex.cell(at: place).flatMap { (Hex.position($0) - place).length < reach ? $0 : nil }
    }

    /// Tocar em um comércio vale como tocar na entrada dele.
    private func door(_ cell: Int) -> Int { state.shop(at: cell).map { state.shops[$0].gate } ?? cell }

    private func drag(_ value: DragGesture.Value, _ field: CGSize) {
        guard session.hasRun, !session.status.isFinished else { return }
        let camera = camera(field)
        if press == nil {
            press = (value.startLocation, false)
            isFocused = true
            (cursor, isPenDown) = (nil, false)
        }
        guard press!.isDrag || hypot(value.translation.width, value.translation.height) > 4 else { return }
        if !press!.isDrag {
            press!.isDrag = true
            begin(at: camera.place(value.startLocation))
        }
        follow(camera.place(value.location))
    }

    private func begin(at place: Vector) {
        guard let cell = cell(at: place, reach: 0.75).map(door) else { return }
        switch tool {
        case .road, .roundabout:
            tool = .road
            // Um traço pode começar em qualquer terra livre: a primeira casa só é calçada ao chegar à segunda.
            guard state.region.ground[cell] != .rock else { return complain(.rock) }
            sketch = Sketch(mode: .drawing, cells: [cell], pointer: place)
        case .eraser: sketch = Sketch(mode: .erasing, cells: [], pointer: place)
        case .viaduct:
            guard state.isPaved(cell) else { return say("O viaduto começa em uma rua") }
            anchor = nil
            sketch = Sketch(mode: .viaduct, cells: [cell], pointer: place)
        }
    }

    /// Leva o ponteiro até `target`, passando por todas as casas do caminho.
    private func follow(_ target: Vector) {
        guard let from = sketch?.pointer else { return }
        let steps = min(150, max(1, Int(((target - from).length / 0.15).rounded(.up))))
        for step in 1...steps {
            let place = from + (target - from) * (Double(step) / Double(steps))
            sketch!.pointer = place
            switch sketch!.mode {
            case .drawing: if let cell = cell(at: place, reach: 0.42) { enter(cell) }
            case .erasing: if let cell = cell(at: place, reach: 0.5) { erase(cell) }
            case .viaduct: break
            }
        }
        if sketch!.mode == .viaduct {
            let end = cell(at: target, reach: 0.75).map(door)
            sketch!.problem = end.flatMap { $0 == sketch!.cells[0] ? nil : VaivemRules.problem(.addViaduct(sketch!.cells[0], $0), in: state) }
        }
    }

    /// O traço chegou ao centro de uma casa.
    private func enter(_ cell: Int) {
        guard var moved = sketch, cell != moved.cells.last else { return }
        defer { sketch = moved }
        // Voltar sobre a casa anterior desfaz o que este traço fez.
        if moved.cells.count > 1, cell == moved.cells[moved.cells.count - 2] {
            retreat(&moved)
            return
        }
        // Uma casa de morador é ponta de rua: passando por ela, a ligação fica e o traço continua do ponto anterior.
        if moved.cells.count > 1, state.home(at: moved.cells.last!) != nil {
            moved.cells.removeLast()
            moved.isNew.removeLast()
        }
        if state.shop(at: cell) != nil { return }
        // Uma casa já ligada só troca de rua se o traço terminar nela.
        if state.home(at: cell) != nil, state.roads[cell] != 0 {
            moved.problem = nil
            return
        }
        guard let last = moved.cells.last else { return }
        if Hex.side(from: last, to: cell) != nil {
            advance(to: cell, &moved)
        } else if Hex.distance(last, cell) < 2.1 {
            // O arrasto cortou uma quina: passa pela vizinha comum mais livre. Com uma construção no caminho, não:
            // quem passou um pouco da casa não quer uma rua em volta dela.
            let shared = (0..<6).compactMap { Hex.neighbor(last, $0) }.filter { Hex.side(from: $0, to: cell) != nil }
            guard !shared.contains(where: { state.isBuilt[$0] || state.region.ground[$0] == .rock }) else { return }
            func cost(_ step: Int) -> Int { state.isPaved(step) ? 0 : state.paving(step) }
            guard let step = shared.min(by: { cost($0) < cost($1) }) else { return }
            advance(to: step, &moved)
            if moved.problem == nil { advance(to: cell, &moved) }
        }
    }

    private func advance(to cell: Int, _ sketch: inout Sketch) {
        let last = sketch.cells.last!, isLinked = Hex.side(from: last, to: cell).map { state.isLinked(last, $0) } ?? false
        let input = VaivemInput.link(last, cell)
        if !isLinked {
            sketch.problem = VaivemRules.problem(input, in: state)
            if let problem = sketch.problem { return complain(problem) }
            if sketch.cells.count == 1, state.home(at: last) != nil {
                sketch.oldExit = (0..<6).first { state.isLinked(last, $0) }.flatMap { Hex.neighbor(last, $0) }
            }
            session.send(input)
            chimes.play(.pluck, note: pentatonic(min(sketch.cells.count, 12)), volume: 0.12)
            tap()
        }
        sketch.problem = nil
        sketch.cells.append(cell)
        sketch.isNew.append(!isLinked)
    }

    private func retreat(_ sketch: inout Sketch) {
        let cell = sketch.cells.removeLast()
        sketch.problem = nil
        guard sketch.isNew.removeLast() else { return }
        let last = sketch.cells.last!
        // De volta à casa, ela recupera a saída que tinha.
        if sketch.cells.count > 1 || sketch.oldExit.map({ session.send(.link($0, last)) }) != true { session.send(.unlink(last, cell)) }
        chimes.play(.wood, note: 64, volume: 0.14)
        tap()
    }

    private func erase(_ cell: Int) {
        guard session.send(.erase(cell)) else { return }
        chimes.play(.wood, note: 57, volume: 0.16)
        tap()
    }

    private func tap() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }

    private func release(_ value: DragGesture.Value, _ field: CGSize) {
        defer {
            press = nil
            sketch = nil
        }
        guard session.hasRun, let press, !session.status.isFinished else { return }
        let camera = camera(field), end = cell(at: camera.place(value.location), reach: 0.75)
        guard press.isDrag else {
            if let end { click(end) }
            return
        }
        guard let sketch, let end else { return }
        switch sketch.mode {
        case .erasing: break
        case .viaduct: addViaduct(sketch.cells[0], door(end))
        case .drawing:
            // Terminar em uma casa já ligada muda a rua dela.
            if state.home(at: end) != nil, let last = sketch.cells.last, last != end { session.send(.link(last, end)) }
        }
    }

    private func click(_ cell: Int) {
        switch tool {
        case .road: break
        case .eraser: erase(cell)
        case .roundabout: addRoundabout(cell)
        case .viaduct: pickViaduct(door(cell))
        }
    }

    private func eraseDrag(_ point: CGPoint, _ field: CGSize) {
        guard session.hasRun, !session.status.isFinished, press == nil else { return }
        let place = camera(field).place(point)
        if sketch == nil { sketch = Sketch(mode: .erasing, cells: [], pointer: place) }
        follow(place)
    }

    // MARK: Ações

    private func choose(_ new: Tool) {
        isFocused = true
        anchor = nil
        // Com o teclado em um cruzamento, já se sabe onde.
        if new == .roundabout, let cursor { return addRoundabout(cursor) }
        tool = tool == new ? .road : new
        if new == .viaduct, tool == .viaduct, let cursor { pickViaduct(cursor) }
    }

    private func buyTiles() {
        isFocused = true
        guard session.send(.buyTiles) else { return complain(.noMoney) }
        chimes.play(.bell, note: 66, volume: 0.2)
    }

    private func addRoundabout(_ cell: Int) {
        let input = VaivemInput.addRoundabout(cell)
        if let problem = VaivemRules.problem(input, in: state) {
            return problem == .invalid ? complain(.needsCrossing) : complain(problem)
        }
        session.send(input)
        chimes.play(.bell, note: 71, volume: 0.2)
        tool = .road
    }

    private func pickViaduct(_ cell: Int) {
        guard state.isPaved(cell), state.viaduct(at: cell) == nil else {
            return say(state.isPaved(cell) ? "Já há um viaduto aqui" : "O viaduto liga duas ruas")
        }
        guard let start = anchor, start != cell else {
            anchor = cell
            return say("Agora escolha a outra ponta do viaduto")
        }
        addViaduct(start, cell)
    }

    private func addViaduct(_ a: Int, _ b: Int) {
        guard a != b else { return }
        let input = VaivemInput.addViaduct(a, b)
        if let problem = VaivemRules.problem(input, in: state) {
            return problem == .invalid ? say("O viaduto liga duas ruas que ainda não têm viaduto") : complain(problem)
        }
        session.send(input)
        chimes.play(.bell, note: 76, volume: 0.2)
        (anchor, notice) = (nil, nil)
        tool = .road
    }

    // MARK: Teclado

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        // Esc encerra o arrasto do botão esquerdo. A rua já calçada fica; um viaduto só valeria ao soltar.
        if press.key == .escape, sketch != nil, self.press != nil {
            sketch = nil
            return .handled
        }
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), session.hasRun,
              !session.status.isFinished, sketch == nil else { return .ignored }
        if let side = direction(press) {
            move(side)
            return .handled
        }
        guard press.phase == .down else { return .ignored }
        let values = ShopValues(state)
        func shop(_ item: Purchase, _ stock: Int, _ new: Tool) {
            stock > 0 || values.canPay(item) || tool == new ? choose(new) : say(missing(values.price(item)))
        }
        switch press.key {
        case .escape:
            guard tool != .road || anchor != nil || cursor != nil else { return .ignored }
            if isPenDown { isPenDown = false } else if tool != .road { (tool, anchor) = (.road, nil) } else { cursor = nil }
            return .handled
        case .return, .space:
            act()
            return .handled
        // O teclado do Mac manda U+007F, e `.delete` é U+0008.
        case .delete, .deleteForward, "\u{7F}":
            if let cursor { erase(cursor) }
            return .handled
        default: break
        }
        switch press.characters.lowercased() {
        case "d": choose(.road)
        case "b": choose(.eraser)
        case "l": values.canPay(.tiles) ? buyTiles() : say(missing(values.price(.tiles)))
        case "r": shop(.roundabout, values.spareRoundabouts, .roundabout)
        case "v": shop(.viaduct, values.spareViaducts, .viaduct)
        case "x": if let cursor { erase(cursor) }
        default: return .ignored
        }
        return .handled
    }

    /// Lado do hexágono de cada tecla. Para cima e para baixo, alterna os lados e segue reto.
    private func direction(_ press: KeyPress) -> Int? {
        let isOdd = (cursor ?? 0) / Hex.columns % 2 == 1
        switch press.key {
        case .rightArrow: return 0
        case .leftArrow: return 3
        case .downArrow: return isOdd ? 2 : 1
        case .upArrow: return isOdd ? 4 : 5
        default: return ["e": 5, "q": 4, "z": 2, "c": 1][press.characters.lowercased()]
        }
    }

    private func move(_ side: Int) {
        guard let cursor else { return self.cursor = state.homes.last?.cell }
        guard let next = Hex.neighbor(cursor, side) else { return }
        let gap = Hex.position(next) - Hex.center
        guard abs(gap.x) < state.viewWidth / 2, abs(gap.y) < state.viewHeight / 2 else { return }
        if isPenDown, !state.isLinked(cursor, side), !(state.isGate(cursor) && state.shop(at: next) != nil) {
            let input = VaivemInput.link(cursor, next)
            if let problem = VaivemRules.problem(input, in: state) { return complain(problem) }
            session.send(input)
            chimes.play(.pluck, note: pentatonic(5), volume: 0.12)
        }
        self.cursor = next
        // Chegar a uma casa termina a rua.
        if isPenDown, state.isBuilt[next] { isPenDown = false }
    }

    private func act() {
        guard let cursor else { return self.cursor = state.homes.last?.cell }
        switch tool {
        case .road: isPenDown.toggle()
        case .eraser: erase(cursor)
        case .roundabout: addRoundabout(cursor)
        case .viaduct: pickViaduct(cursor)
        }
    }
}

/// A parte da tela que acompanha a partida quadro a quadro.
private struct Live<Content: View>: View {
    let session: RealtimeSession<VaivemRules>
    @ViewBuilder let content: (VaivemState, Double) -> Content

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

/// Transforma o que acontece no mapa em notas.
private struct Sounds: View, Equatable {
    struct Values: Equatable {
        var delivered, shops, homes, alarm, medals: Int
        var isClosed: Bool

        init(_ state: VaivemState) {
            (delivered, shops, homes, medals) = (state.delivered, state.shops.count, state.homes.count, state.medals)
            // Um toque ao lotar e outro perto do fim.
            alarm = state.shops.reduce(0) { $0 + ($1.crowding > 0.75 ? 2 : $1.crowding > 0.25 ? 1 : 0) }
            isClosed = state.closedShop != nil
        }
    }

    let chimes: Chimes
    let values: Values

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        Color.clear.onChange(of: values) { old, new in
            // Partida nova: os números só voltam atrás aí.
            guard new.delivered >= old.delivered, new.homes >= old.homes else { return }
            if new.isClosed, !old.isClosed { return chimes.play(.low, note: 45, volume: 0.4) }
            if new.medals > old.medals { chimes.play(.bell, note: 86, volume: 0.3) }
            if new.shops > old.shops { chimes.play(.bell, note: pentatonic(new.shops % 5 + 5), volume: 0.2) }
            if new.homes > old.homes { chimes.play(.wood, note: 69, volume: 0.14) }
            if new.alarm > old.alarm { chimes.play(.low, note: 52, volume: 0.35) }
            // Muitas entregas por segundo viram ruído: soa uma a cada três.
            if new.delivered / 3 > old.delivered / 3 {
                let step = new.delivered / 3 % 14
                chimes.play(.pluck, note: pentatonic(step < 8 ? step : 14 - step), volume: 0.1)
            }
        }
    }
}

/// Recebe só o botão direito; todo o resto passa para a view de baixo.
private struct RightDrag: NSViewRepresentable {
    let changed: (CGPoint) -> Void
    let ended: () -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { (view.changed, view.ended) = (changed, ended) }

    final class Catcher: NSView {
        var changed: ((CGPoint) -> Void)?
        var ended: (() -> Void)?
        override var isFlipped: Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .rightMouseDown ? super.hitTest(point) : nil
        }

        override func rightMouseDown(with event: NSEvent) { changed?(convert(event.locationInWindow, from: nil)) }
        override func rightMouseDragged(with event: NSEvent) { changed?(convert(event.locationInWindow, from: nil)) }
        override func rightMouseUp(with event: NSEvent) { ended?() }
    }
}
