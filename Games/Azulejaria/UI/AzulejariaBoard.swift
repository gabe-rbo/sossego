import AppKit
import AzulejariaRules
import ChimeKit
import PlanKit
import SuiteCore
import SuiteUI
import SwiftUI

/// A planta com as barras: desenho, mouse e teclado.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`.
struct AzulejariaBoard: View {
    let session: RealtimeSession<AzulejariaRules>
    let chimes: Chimes

    /// A posição no momento de uma ação do jogador. O tabuleiro só existe enquanto há partida.
    private var state: AzulejariaState { session.run!.state }

    /// Um gesto em andamento. Só vale ao soltar.
    private enum Stroke: Equatable {
        case pan(last: CGPoint)
        case belt(Route)
        /// Casas por onde passou, com a máquina escolhida ou a borracha.
        case paint(Trail), erase(Trail)
    }

    @State private var camera: Camera?
    /// Tamanho da planta na tela, para o teclado.
    @State private var viewSize = CGSize(width: 800, height: 500)
    @State private var tool = Tool.hand
    @State private var facing = 0
    @State private var stroke: Stroke?
    /// Casa sob o ponteiro ou, com `isKeyboard`, sob o cursor do teclado.
    @State private var hover: Int?
    @State private var isKeyboard = false
    @State private var pointer: CGPoint?
    /// Onde o botão esquerdo desceu. Um traço cancelado não recomeça enquanto ele não sobe.
    @State private var press: CGPoint?
    @State private var done: [[Placement]] = []
    @State private var undone: [[Placement]] = []
    @State private var notice: String?
    @State private var noticeTask: Task<Void, Never>?
    @State private var sprites = TileSprites()
    @Environment(\.displayScale) private var displayScale
    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            let size = CGSize(width: floor(proxy.size.width), height: max(120, floor(proxy.size.height - 60 - 50 - 20)))
            VStack(spacing: 10) {
                Live(session) { state, _ in OrderBar(values: OrderValues(state), upgrade: buy) }
                map(size)
                Live(session) { state, _ in
                    ToolBar(tools: state.tools, tool: tool, canUndo: !done.isEmpty, width: size.width, choose: choose, undo: undo).equatable()
                }
            }
            .onChange(of: size, initial: true) {
                viewSize = size
                camera?.settle(size)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: session.isPaused) { Task { isFocused = true } }
        .onChange(of: session.isPreparing) { reset() }
        .background { Live(session) { state, _ in Events(values: .init(state), changed: react).equatable() } }
    }

    private func reset() {
        (camera, tool, facing, stroke, hover, isKeyboard, done, undone, notice) = (nil, .hand, 0, nil, nil, false, [], [], nil)
        Task { isFocused = true }
    }

    // MARK: Planta

    private func map(_ size: CGSize) -> some View {
        let camera = camera ?? .start(size)
        return ZStack {
            Live(session) { state, progress in
                let layout = Layout(state)
                FloorView(layout: layout, camera: camera).equatable()
                let items = ItemsDrawing(state: state, camera: camera, ahead: session.isRunning ? progress : 0, sprites: sprites, scale: displayScale)
                Canvas { context, size in items.draw(in: context, size: size) }
                MachinesView(layout: layout, camera: camera, wanted: state.order.tile).equatable()
                TroubleView(state, camera: camera, size: size).equatable()
                ghost(state, layout, camera).equatable()
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(.rect(cornerRadius: 18))
        .contentShape(.rect)
        .onContinuousHover { phase in
            guard case .active(let point) = phase else {
                pointer = nil
                if !isKeyboard, stroke == nil { hover = nil }
                return
            }
            guard pointer != point else { return }
            pointer = point
            isKeyboard = false
            hover(over: camera.cell(at: point))
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag($0.location, from: $0.startLocation, size) }
                .onEnded { _ in
                    release()
                    press = nil
                })
        .overlay { PointerCatcher { catchEvent($0, size) } }
        .onChange(of: self.camera) { lookUnderPointer() }
        // Um traço que chega perto da beirada leva a vista junto.
        .task(id: stroke != nil) {
            while stroke != nil, !Task.isCancelled {
                pushEdge(size)
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
        .overlay(alignment: .bottom) { Live(session) { state, _ in HintView(text: hint(state)).equatable() } }
        .accessibilityHidden(true)
        .overlay { Live(session) { state, _ in FieldLabel(label: label(state), value: hover.map { describe($0, state) } ?? "").equatable() } }
    }

    private func ghost(_ state: AzulejariaState, _ layout: Layout, _ camera: Camera) -> GhostView {
        var view = GhostView(cursor: isKeyboard ? hover : nil, layout: layout, camera: camera)
        switch stroke {
        case .belt(let route):
            let draft = route.draft(in: state, facing: facing)
            (view.placements, view.culprit) = (draft.placements, draft.culprit)
        case .paint(let trail): view.placements = painted(trail, state)
        case .erase(let trail): view.erased = trail.cells
        case .pan: break
        case nil:
            guard let hover else { break }
            switch tool {
            case .hand: break
            case .eraser: view.erased = [hover]
            case .build(let machine):
                let placement = Placement(hover, machine, facing: facing)
                if AzulejariaRules.problem(placement, in: state) == nil { view.placements = [placement] } else { view.culprit = hover }
            }
        }
        return view
    }

    private func hint(_ state: AzulejariaState) -> String? {
        if let notice { return notice }
        if case .hand = tool, stroke == nil, let hover, state.machines[hover] != .empty || state.ground[hover] != 0 { return describe(hover, state) }
        return Guide.tip(state)
    }

    private func say(_ text: String, seconds: Double = 2.5) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { notice = nil }
        }
    }

    private func label(_ state: AzulejariaState) -> String {
        "Planta de \(Plan.width) por \(Plan.height): \(quantity(state.machines.count { $0 == .pottery }, "olaria", "olarias")), "
            + "\(quantity(state.machines.count { $0 != .empty && $0 != .depot }, "casa construída", "casas construídas"))"
    }

    /// O que há em uma casa, por extenso.
    private func describe(_ cell: Int, _ state: AzulejariaState) -> String {
        let machine = state.machines[cell]
        let ground: String? = switch state.deposit(cell) {
        case .clay(let motif)?: "barro de \(Words.motifs[motif - 1])"
        case .pigment(let glaze)?: "pigmento \(Words.glazes[glaze])"
        case nil: nil
        }
        guard machine != .empty else { return ground.map { "Jazida de \($0)" } ?? "Piso livre" }
        var parts = [machine == .pottery ? "Olaria de \(ground ?? "")" : Words.machine(machine)]
        if machine != .depot, machine != .rubble { parts[0] += " para \(["leste", "sul", "oeste", "norte"][Int(state.facings[cell])])" }
        if let tile = (0..<2).map({ state.item(cell, $0) }).last(where: { !$0.isNone }), machine.isConveyor { parts.append(Words.tile(tile)) }
        switch state.trouble(cell) {
        case .noOutlet?: parts.append("parada: a saída está cheia ou solta")
        case .wrongItem?: parts.append("parada: " + (machine == .mixer ? "só recebe pigmento" : machine == .glazer ? "barro entra por trás e pigmento pelos lados" : "não trabalha com pigmento"))
        case .doesNotFit?: parts.append("parada: as duas peças não encaixam")
        case .missingInput(let side)?:
            parts.append(machine == .mixer ? "espera o outro pigmento" : machine == .press ? "espera a peça da \(side == 0 ? "esquerda" : "direita")"
                : side == 0 ? "espera a peça, por trás" : "espera o pigmento, de um dos lados")
        case nil: break
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Mouse

    private func hover(over cell: Int?) {
        guard hover != cell else { return }
        hover = cell
        // Uma máquina posta sobre uma esteira segue o sentido dela.
        if stroke == nil, let cell, let machine = tool.machine, machine != .belt, state.machines[cell].isConveyor {
            facing = Int(state.facings[cell])
        }
    }

    private func drag(_ point: CGPoint, from start: CGPoint, _ size: CGSize) {
        guard session.hasRun, !session.isPreparing, stroke != nil || press != start else { return }
        press = start
        let camera = camera ?? .start(size)
        self.camera = camera
        if stroke == nil {
            (isFocused, isKeyboard) = (true, false)
            let cell = camera.cell(at: start)
            switch (tool, cell) {
            case (.build(.belt), let cell?): stroke = .belt(Route(from: cell))
            case (.build, let cell?): stroke = .paint(Trail(from: cell))
            case (.eraser, let cell?): stroke = .erase(Trail(from: cell))
            default: stroke = .pan(last: start)
            }
        }
        if case .pan(let last) = stroke {
            self.camera!.pan(CGSize(width: point.x - last.x, height: point.y - last.y), size)
            (stroke, pointer) = (.pan(last: point), point)
        } else {
            follow(point)
        }
    }

    private func moved(_ stroke: Stroke?, to cell: Int) -> Stroke? {
        switch stroke {
        case .belt(var route):
            route.move(to: cell)
            return .belt(route)
        case .paint(var trail):
            trail.move(to: cell)
            return .paint(trail)
        case .erase(var trail):
            trail.move(to: cell)
            return .erase(trail)
        default: return stroke
        }
    }

    /// A planta andou sob um ponteiro parado: a casa sob ele é outra.
    private func lookUnderPointer() {
        guard let pointer, !isKeyboard else { return }
        switch stroke {
        case nil, .pan: hover(over: camera?.cell(at: pointer))
        default: follow(pointer)
        }
    }

    /// Leva o traço até o ponteiro.
    private func follow(_ point: CGPoint) {
        pointer = point
        guard let cell = camera?.cell(at: point), cell != hover || stroke != nil else { return }
        hover = cell
        let next = moved(stroke, to: cell)
        guard next != stroke else { return }
        stroke = next
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    private func pushEdge(_ size: CGSize) {
        guard let pointer, let camera, stroke != nil else { return }
        if case .pan = stroke { return }
        var moved = camera
        guard moved.push(towards: pointer, size) else { return }
        self.camera = moved
        follow(pointer)
    }

    private func release() {
        defer { stroke = nil }
        guard session.hasRun, let ended = stroke else { return }
        switch ended {
        case .pan: break
        case .belt(let route): finish(route)
        case .paint(let trail): build(painted(trail, state))
        case .erase(let trail): erase(trail.cells)
        }
    }

    private func catchEvent(_ event: PointerCatcher.Event, _ size: CGSize) {
        guard session.hasRun, !session.isPreparing else { return }
        if camera == nil { camera = .start(size) }
        switch event {
        case .erase(let point, let starts):
            if starts, stroke == nil, let cell = camera!.cell(at: point) {
                (isFocused, isKeyboard) = (true, false)
                stroke = .erase(Trail(from: cell))
            }
            if case .erase = stroke { follow(point) }
        case .endErase: if case .erase = stroke { release() }
        case .pan(let by): camera!.pan(by, size)
        case .zoom(let factor, let point): camera!.zoom(by: factor, around: point, size)
        }
    }

    // MARK: Obras

    /// Uma casa só troca o que houver ali. Um arrasto só preenche o que está livre.
    private func painted(_ trail: Trail, _ state: AzulejariaState) -> [Placement] {
        guard case .build(let machine) = tool else { return [] }
        let all = trail.cells.map { Placement($0, machine, facing: facing) }
        return all.count == 1 ? all : all.filter { state.machines[$0.cell] == .empty && AzulejariaRules.problem($0, in: state) == nil }
    }

    private func finish(_ route: Route) {
        let draft = route.draft(in: state, facing: facing)
        if let problem = draft.problem {
            let text = switch problem {
            case .blocked: state.tools.contains(.tunnelIn) ? "Para passar por baixo, a esteira cruza em linha reta, com uma casa livre de cada lado" : "Há algo no caminho"
            case .tunnelTooLong: "Um túnel passa por baixo de até \(Plan.tunnelReach) casas, sem outro túnel no meio"
            case .needsSplitter: "Esta esteira já leva a outro lugar. Para dividir, use um repartidor"
            case .noExit: "Nada sai por este lado"
            case .noEntrance: "Nada entra por este lado"
            }
            say(text, seconds: 3.5)
            return
        }
        if route.cells.count > 1, let last = draft.placements.last { facing = last.facing }
        if !draft.placements.isEmpty { build(draft.placements) }
    }

    private func build(_ placements: [Placement]) {
        guard let problem = placements.lazy.compactMap({ AzulejariaRules.problem($0, in: state) }).first else {
            if commit(placements) { chimes.play(.pluck, note: pentatonic(min(placements.count, 12)), volume: 0.14) }
            return
        }
        switch problem {
        case .needsDeposit: say("A olaria vai sobre uma jazida")
        case .occupiedByDepot: say("Aqui fica o depósito")
        case .locked: say("Esta ferramenta ainda não foi liberada")
        case .outside: break
        }
    }

    private func erase(_ cells: [Int]) {
        let used = cells.filter { state.machines[$0] != .empty && state.machines[$0] != .depot }
        if commit(used.map { Placement($0, .empty) }) { chimes.play(.wood, note: 57, volume: 0.16) }
    }

    /// Faz a obra e guarda como desfazê-la.
    @discardableResult
    private func commit(_ placements: [Placement]) -> Bool {
        let before = snapshot(placements)
        guard !placements.isEmpty, session.send(.edit(placements)) else { return false }
        done.append(before)
        if done.count > 200 { done.removeFirst() }
        undone = []
        return true
    }

    private func snapshot(_ placements: [Placement]) -> [Placement] {
        placements.map { Placement($0.cell, state.machines[$0.cell], facing: Int(state.facings[$0.cell])) }
    }

    private func undo() {
        isFocused = true
        guard let last = done.popLast() else { return }
        undone.append(snapshot(last))
        session.send(.edit(last))
        chimes.play(.wood, note: 62, volume: 0.14)
    }

    private func redo() {
        guard let last = undone.popLast() else { return }
        done.append(snapshot(last))
        session.send(.edit(last))
        chimes.play(.wood, note: 66, volume: 0.14)
    }

    private func buy(_ upgrade: Upgrade) {
        isFocused = true
        guard session.send(.upgrade(upgrade)) else { return }
        chimes.play(.bell, note: 71, volume: 0.22)
    }

    private func choose(_ new: Tool) {
        isFocused = true
        (tool, stroke) = (tool == new ? .hand : new, nil)
    }

    private func rotate(_ by: Int) {
        // Com a mão, gira o que já está ali.
        if tool == .hand, let hover, ![.empty, .depot, .rubble].contains(state.machines[hover]) {
            commit([Placement(hover, state.machines[hover], facing: Int(state.facings[hover]) + by)])
        } else {
            facing = (facing + by) & 3
        }
    }

    /// Pega a máquina que está sob o ponteiro.
    private func pick() {
        guard let hover else { return }
        switch state.machines[hover] {
        case .depot: break
        case .empty: if state.deposit(hover) != nil { tool = .build(.pottery) }
        case .tunnelIn, .tunnelOut: (tool, facing) = (.build(.belt), Int(state.facings[hover]))
        case let machine: (tool, facing) = (.build(machine), Int(state.facings[hover]))
        }
    }

    // MARK: Teclado

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard session.hasRun, !session.isPreparing else { return .ignored }
        let letter = press.characters.lowercased()
        if press.modifiers.contains(.command), letter == "z" {
            press.modifiers.contains(.shift) ? redo() : undo()
            return .handled
        }
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        let ways: [KeyEquivalent: Int] = [.rightArrow: 0, .downArrow: 1, .leftArrow: 2, .upArrow: 3]
        if let side = ways[press.key] {
            step(side, by: press.modifiers.contains(.shift) ? 5 : 1)
            return .handled
        }
        if ["+", "=", "-"].contains(letter) {
            zoom(letter == "-" ? 1 / 1.2 : 1.2)
            return .handled
        }
        guard press.phase == .down else { return .ignored }
        switch press.key {
        case .escape:
            if stroke != nil { stroke = nil } else if tool != .hand { tool = .hand } else if isKeyboard { (hover, isKeyboard) = (nil, false) } else { return .ignored }
            return .handled
        case .return, .space:
            act()
            return .handled
        // O teclado do Mac manda U+007F, e `.delete` é U+0008.
        case .delete, .deleteForward, "\u{7F}":
            if let hover { erase([hover]) }
            return .handled
        default: break
        }
        if let number = Int(letter), Tool.machines.indices.contains(number - 1) {
            let machine = Tool.machines[number - 1]
            state.tools.contains(machine) ? choose(.build(machine)) : say("\(Words.machine(machine)): ainda não liberada")
            return .handled
        }
        switch letter {
        case "h": choose(.hand)
        case "b": choose(.eraser)
        case "r": rotate(press.modifiers.contains(.shift) ? 3 : 1)
        case "q": pick()
        case "x": if let hover { erase([hover]) }
        case "z": press.modifiers.contains(.shift) ? redo() : undo()
        case "0": overview()
        default: return .ignored
        }
        return .handled
    }

    private func zoom(_ factor: CGFloat) {
        var next = camera ?? .start(viewSize)
        next.zoom(by: factor, around: hover.map(next.center) ?? CGPoint(x: viewSize.width / 2, y: viewSize.height / 2), viewSize)
        camera = next
    }

    /// A planta inteira, ou de volta ao depósito.
    private func overview() {
        var next = camera ?? .start(viewSize)
        if next.showsAll(viewSize) { next = .start(viewSize) } else { next.showAll(viewSize) }
        camera = next
    }

    private func step(_ side: Int, by count: Int) {
        if camera == nil { camera = .start(viewSize) }
        // O cursor começa onde o ponteiro estava ou, sem ele, ao lado do depósito.
        guard let start = hover else {
            (hover, isKeyboard) = (Plan.cell(Plan.depotX.lowerBound - 1, Plan.depotY.lowerBound), true)
            return camera!.reveal(hover!, viewSize)
        }
        isKeyboard = true
        var cell = start
        for _ in 0..<count { cell = Plan.neighbor(cell, side) ?? cell }
        stroke = moved(stroke, to: cell)
        hover(over: cell)
        camera!.reveal(cell, viewSize)
    }

    /// Espaço começa um traço, e espaço de novo o termina.
    private func act() {
        guard let hover else { return step(0, by: 0) }
        isKeyboard = true
        guard stroke == nil else { return release() }
        switch tool {
        case .hand: pick()
        case .eraser: stroke = .erase(Trail(from: hover))
        case .build(.belt): stroke = .belt(Route(from: hover))
        case .build: build([Placement(hover, tool.machine!, facing: facing)])
        }
    }

    // MARK: Acontecimentos

    private func react(_ old: Events.Values, _ new: Events.Values) {
        // Partida nova: os números só voltam atrás aí.
        guard new.completed >= old.completed else { return }
        if new.completed > old.completed {
            chimes.play(.bell, note: 74, volume: 0.3)
            chimes.play(.bell, note: 81, volume: 0.2)
            let fresh = new.tools.subtracting(old.tools)
            if fresh.contains(.tunnelIn) {
                say("Encomenda entregue! Agora a esteira passa por baixo do que você cruzar", seconds: 7)
            } else {
                let names = Tool.machines.filter(fresh.contains).map { "\(Words.machine($0)) (\(Tool.machines.firstIndex(of: $0)! + 1))" }
                say(names.isEmpty ? "Encomenda entregue!" : "Encomenda entregue! Liberada: " + names.joined(separator: " e "), seconds: 6)
            }
        } else if new.dozens > old.dozens {
            chimes.play(.pluck, note: pentatonic(new.dozens % 10), volume: 0.08)
        }
    }
}

/// Dicas das primeiras encomendas. Somem quando a encomenda engrena.
enum Guide {
    static func tip(_ state: AzulejariaState) -> String? {
        guard state.isInCampaign, state.progress < 3 else { return nil }
        switch state.completed {
        case 0:
            if !state.machines.contains(.pottery) { return "Pegue a olaria (2) e clique na jazida de pétalas, perto do depósito" }
            if state.ledger.clayDelivered == 0 { return "Pegue a esteira (1) e arraste da olaria até o depósito, no meio da planta" }
            return nil
        case 1: return "A serra corta a peça ao meio. A metade leste sai pela direita; leve a outra ao depósito também, que paga por tudo"
        case 2: return "A mesma serra serve. Agora vale a metade oeste, que sai pela esquerda, em arcos"
        case 3: return "Encomenda grande: até quatro olarias enchem uma esteira"
        case 4: return "O torno gira um quarto de volta para a direita: a metade leste vira a metade sul"
        case 5: return "A prensa junta duas metades: a base entra pela esquerda, a outra pela direita"
        case 6: return "O esmalte recebe a peça por trás e o pigmento por um dos lados"
        case 8: return "Corte, gire e corte de novo para separar um quarto. Dois quartos opostos fazem o xadrez"
        case 9: return "No misturador, azul e amarelo viram verde"
        case 10: return "Se a peça da direita não couber ao lado, a prensa a põe por cima"
        default: return nil
        }
    }
}

/// A planta para leitores de tela, refeita só quando o texto muda.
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

/// Avisa quando uma encomenda termina ou outra dúzia chega.
private struct Events: View, Equatable {
    struct Values: Equatable {
        var completed, dozens: Int
        var tools: Set<Machine>

        init(_ state: AzulejariaState) {
            (completed, dozens, tools) = (state.completed, state.progress / 12, state.tools)
        }
    }

    let values: Values
    let changed: (Values, Values) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View { Color.clear.onChange(of: values) { changed($0, $1) } }
}
