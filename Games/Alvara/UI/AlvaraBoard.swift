import AlvaraRules
import AppKit
import ChimeKit
import PlanKit
import SuiteCore
import SuiteUI
import SwiftUI

/// A cidade com as barras: desenho, mouse e teclado.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`.
struct AlvaraBoard: View {
    let session: RealtimeSession<AlvaraRules>
    let chimes: Chimes

    /// A posição no momento de uma ação do jogador. O tabuleiro só existe enquanto há partida.
    private var state: AlvaraState { session.run!.state }

    /// Um gesto em andamento. Só vale ao soltar.
    private enum Stroke: Equatable {
        case pan(last: CGPoint)
        case work(Block, from: Int, to: Int, acrossFirst: Bool?)
    }

    @State private var camera: Camera?
    @State private var viewSize = CGSize(width: 800, height: 500)
    @State private var tool = Tool.hand
    @State private var lens = Lens.none
    @State private var stroke: Stroke?
    /// Casa sob o ponteiro ou, com `isKeyboard`, sob o cursor do teclado.
    @State private var hover: Int?
    @State private var isKeyboard = false
    @State private var pointer: CGPoint?
    /// Onde o botão esquerdo desceu. Um traço cancelado não recomeça enquanto ele não sobe.
    @State private var press: CGPoint?
    @State private var notice: String?
    @State private var noticeTask: Task<Void, Never>?
    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            let size = CGSize(width: floor(proxy.size.width), height: max(120, floor(proxy.size.height - 56 - 50 - 20)))
            VStack(spacing: 10) {
                Live(session) { state, _ in TownBarHost(values: TownValues(state), setTax: setTax).equatable() }
                map(size)
                Live(session) { state, _ in
                    ToolBar(milestone: state.milestone, tool: tool, lens: lens, canUndo: state.canUndo, width: size.width,
                            choose: choose, look: { lens = $0; isFocused = true }, undo: undo).equatable()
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
        (camera, tool, lens, stroke, hover, isKeyboard, notice) = (nil, .hand, .none, nil, nil, false, nil)
        Task { isFocused = true }
    }

    // MARK: Mapa

    private func map(_ size: CGSize) -> some View {
        let camera = camera ?? .start(size)
        return ZStack {
            Live(session) { state, progress in
                TownView(layout: Layout(state), camera: camera).equatable()
                if lens == .none {
                    let time = (Double(state.clock) + (session.isRunning ? progress : 0)) / 26
                    let cars = CarsDrawing(state: state, camera: camera, time: time)
                    Canvas { context, size in cars.draw(in: context, size: size) }.allowsHitTesting(false)
                }
                LensView(lens: lens == .none ? tool.block.flatMap(Lens.helping) ?? .none : lens, state: state, camera: camera).equatable()
                TroubleView(state, camera: camera).equatable()
                ghost(state, camera).equatable()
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
            hover = camera.cell(at: point)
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
        .overlay(alignment: .top) {
            Live(session) { state, _ in
                if let request = state.request {
                    RequestView(request: request, now: request.progress(in: state)) {
                        session.send(.refuseRequest)
                        isFocused = true
                    }
                    .equatable()
                }
            }
        }
        .overlay { Live(session) { state, _ in FieldLabel(label: label(state), value: hover.map { describe($0, state) } ?? "").equatable() } }
    }

    private func ghost(_ state: AlvaraState, _ camera: Camera) -> GhostView {
        var view = GhostView(camera: camera, cursor: isKeyboard ? hover : nil)
        let block: Block, cells: [Int]
        if case .work(let kind, _, _, _) = stroke {
            (block, cells) = (kind, chosen(state))
        } else if stroke == nil, let hover, let kind = tool.block {
            (block, cells) = (kind, [hover])
        } else {
            return view
        }
        let plan = AlvaraRules.plan(block, cells, in: state)
        (view.block, view.cells, view.anchor) = (block, plan.cells, hover)
        view.isBlocked = plan.problem != nil && plan.problem != .nothing
        // Diz o preço de um traço e o de uma obra cara antes de fazê-la.
        if !plan.cells.isEmpty, stroke != nil || block.price >= 200 { view.price = Words.money(plan.price) }
        view.reach = block.reach > 0 ? block.reach : block == .coal ? 6 : 0
        return view
    }

    /// As casas do gesto em andamento: a rua faz um L, os lotes enchem um retângulo e o resto vai numa casa só.
    private func chosen(_ state: AlvaraState) -> [Int] {
        guard case .work(let block, let from, let to, let acrossFirst) = stroke else { return [] }
        let (x, y) = Land.position(from), (toX, toY) = Land.position(to)
        if block.isRoad {
            func line(_ a: Int, _ b: Int) -> [Int] { a <= b ? Array(a...b) : Array((b...a).reversed()) }
            let across = acrossFirst ?? (abs(toX - x) >= abs(toY - y))
            let first = across ? line(x, toX).map { Land.cell($0, y)! } : line(y, toY).map { Land.cell(x, $0)! }
            let second = across ? line(y, toY).map { Land.cell(toX, $0)! } : line(x, toX).map { Land.cell($0, toY)! }
            // Uma rua não rebaixa a avenida que cruza.
            return (first + second.dropFirst()).filter { block == .avenue || state.blocks[$0] != .avenue }
        }
        guard block.isZone || block == .park || block == .empty else { return [to] }
        let box = (min(y, toY)...max(y, toY)).flatMap { row in (min(x, toX)...max(x, toX)).map { Land.cell($0, row)! } }
        if block == .empty { return box.filter { state.blocks[$0] != .empty } }
        return box.count == 1 ? box : box.filter { state.blocks[$0] == .empty && state.ground[$0] != .water }
    }

    // MARK: Textos

    private func hint(_ state: AlvaraState) -> String? {
        if let notice { return notice }
        if tool == .hand, stroke == nil, let hover, state.blocks[hover] != .empty || lens != .none { return describe(hover, state) }
        if state.money < 0 {
            let left = AlvaraState.patience - state.monthsInDebt
            return "No vermelho. " + (state.options.canFail ? "O mandato acaba" : "O Estado intervém") + " em \(quantity(max(1, left), "mês", "meses"))"
        }
        return Guide.tip(state)
    }

    private func say(_ text: String, seconds: Double = 2.8) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { notice = nil }
        }
    }

    private func label(_ state: AlvaraState) -> String {
        "Mapa de \(Land.width) por \(Land.height), com \(quantity(state.blocks.count { $0.isZone }, "lote", "lotes")) e "
            + "\(quantity(state.blocks.count { $0.isRoad }, "casa de rua", "casas de rua"))"
    }

    /// O que há em uma casa, por extenso.
    private func describe(_ cell: Int, _ state: AlvaraState) -> String {
        let block = state.blocks[cell], survey = state.survey, level = Int(state.levels[cell])
        guard block != .empty else {
            let name = ["Terreno livre", "Água", "Mata"][Int(state.ground[cell].rawValue)]
            return state.ground[cell] == .water ? name : "\(name) · vale \(survey.value[cell])"
        }
        var parts = [Words.block(block)]
        if block.isRoad {
            if state.ground[cell] == .water { parts[0] = block == .street ? "Ponte" : "Ponte larga" }
            parts.append("trânsito de \(survey.traffic[cell])%")
        } else if block.isZone {
            parts[0] += level == 0 ? ", lote vazio" : ", nível \(level)"
            if level > 0 {
                let people = block.capacity(level: level)
                parts.append(block == .homes ? quantity(people, "morador", "moradores") : quantity(people, "emprego", "empregos"))
            }
            if block == .homes { parts.append("vale \(survey.value[cell])") }
            if let trouble = survey.trouble(cell, in: state) {
                parts.append("perdendo gente: " + Words.reason(trouble))
            } else if let blocker = survey.blocker(cell, in: state) {
                parts.append("não cresce: " + Words.reason(blocker))
            } else if level < 3 {
                parts.append("pronto para crescer")
            }
        } else if let outage = survey.outage(cell, in: state) {
            parts.append("parada: " + Words.reason(outage))
        } else if block.supply > 0 {
            let supply = block == .tower ? survey.water : survey.power
            parts.append("fornece \(block.supply); a cidade usa \(supply.used) de \(supply.made)")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Mouse

    private func drag(_ point: CGPoint, from start: CGPoint, _ size: CGSize) {
        guard session.hasRun, !session.isPreparing, stroke != nil || press != start else { return }
        press = start
        let camera = camera ?? .start(size)
        self.camera = camera
        if stroke == nil {
            (isFocused, isKeyboard) = (true, false)
            if let block = tool.block, let cell = camera.cell(at: start) {
                stroke = .work(block, from: cell, to: cell, acrossFirst: nil)
            } else {
                stroke = .pan(last: start)
            }
        }
        if case .pan(let last) = stroke {
            self.camera!.pan(CGSize(width: point.x - last.x, height: point.y - last.y), size)
            (stroke, pointer) = (.pan(last: point), point)
        } else {
            follow(point)
        }
    }

    /// O mapa andou sob um ponteiro parado: a casa sob ele é outra.
    private func lookUnderPointer() {
        guard let pointer, !isKeyboard else { return }
        if case .work = stroke { follow(pointer) } else { hover = camera?.cell(at: pointer) }
    }

    private func follow(_ point: CGPoint) {
        pointer = point
        if let cell = camera?.cell(at: point) { move(to: cell) }
    }

    private func move(to cell: Int) {
        hover = cell
        guard case .work(let block, let from, let to, var acrossFirst) = stroke, cell != to else { return }
        // O lado para onde a mão saiu decide o cotovelo do L; voltar ao começo deixa escolher de novo.
        if cell == from { acrossFirst = nil } else if acrossFirst == nil {
            let (a, b) = (Land.position(from), Land.position(cell))
            acrossFirst = abs(a.x - b.x) >= abs(a.y - b.y)
        }
        stroke = .work(block, from: from, to: cell, acrossFirst: acrossFirst)
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    private func pushEdge(_ size: CGSize) {
        guard let pointer, !isKeyboard, var moved = camera, case .work(_, let from, let to, _) = stroke, from != to else { return }
        guard moved.push(towards: pointer, size) else { return }
        camera = moved
        follow(pointer)
    }

    private func release() {
        defer { stroke = nil }
        guard session.hasRun, case .work(let block, _, _, _) = stroke else { return }
        let cells = chosen(state), plan = AlvaraRules.plan(block, cells, in: state)
        if let problem = plan.problem {
            if !cells.isEmpty, problem != .nothing { say(Words.problem(problem, price: plan.price)) } else if block.isZone { say("Não há terreno livre aqui") }
            return
        }
        guard session.send(.build(block, cells)) else { return }
        if block == .empty {
            chimes.play(.wood, note: 52, volume: 0.18)
        } else {
            chimes.play(.pluck, note: pentatonic(min(plan.cells.count, 12)), volume: 0.14)
        }
    }

    private func catchEvent(_ event: PointerCatcher.Event, _ size: CGSize) {
        guard session.hasRun, !session.isPreparing else { return }
        if camera == nil { camera = .start(size) }
        switch event {
        case .erase(let point, let starts):
            if starts, stroke == nil, let cell = camera!.cell(at: point) {
                (isFocused, isKeyboard) = (true, false)
                stroke = .work(.empty, from: cell, to: cell, acrossFirst: nil)
            }
            if case .work(.empty, _, _, _) = stroke { follow(point) }
        case .endErase: if case .work(.empty, _, _, _) = stroke { release() }
        case .pan(let by): camera!.pan(by, size)
        case .zoom(let factor, let point): camera!.zoom(by: factor, around: point, size)
        }
    }

    // MARK: Ações

    private func setTax(_ tax: Int) {
        isFocused = true
        if session.send(.setTax(tax)) { chimes.play(.wood, note: 62 + tax, volume: 0.1) }
    }

    private func undo() {
        isFocused = true
        if session.send(.undo) { chimes.play(.wood, note: 62, volume: 0.14) }
    }

    private func choose(_ new: Tool) {
        isFocused = true
        (tool, stroke) = (tool == new ? .hand : new, nil)
    }

    // MARK: Teclado

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard session.hasRun, !session.isPreparing else { return .ignored }
        let letter = press.characters.lowercased()
        if press.modifiers.contains(.command), letter == "z" {
            undo()
            return .handled
        }
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        let ways: [KeyEquivalent: (Int, Int)] = [.rightArrow: (1, 0), .downArrow: (0, 1), .leftArrow: (-1, 0), .upArrow: (0, -1)]
        if let way = ways[press.key] {
            step(way, by: press.modifiers.contains(.shift) ? 5 : 1)
            return .handled
        }
        if ["+", "=", "-"].contains(letter) {
            var next = camera ?? .start(viewSize)
            let middle = CGPoint(x: viewSize.width / 2, y: viewSize.height / 2)
            next.zoom(by: letter == "-" ? 1 / 1.2 : 1.2, around: hover.map(next.center) ?? middle, viewSize)
            camera = next
            return .handled
        }
        guard press.phase == .down else { return .ignored }
        switch press.key {
        case .escape:
            if stroke != nil { stroke = nil } else if tool != .hand { tool = .hand } else if lens != .none { lens = .none }
            else if isKeyboard { (hover, isKeyboard) = (nil, false) } else { return .ignored }
            return .handled
        case .return, .space:
            act()
            return .handled
        default: break
        }
        if let item = Tool.keys.first(where: { $0.key.lowercased() == letter }) {
            if item.block.milestone <= state.milestone {
                choose(.build(item.block))
            } else {
                say("\(Words.block(item.block)): liberada com \(Words.number(state.goals[item.block.milestone - 1])) moradores")
            }
            return .handled
        }
        switch letter {
        case "h": choose(.hand)
        case "b": choose(.eraser)
        case "z": undo()
        case "m": lens = Lens(rawValue: (lens.rawValue + 1) % Lens.allCases.count)!
        case ",": setTax(state.tax - 1)
        case ".": setTax(state.tax + 1)
        case "0":
            var next = camera ?? .start(viewSize)
            if next.showsAll(viewSize) { next = .start(viewSize) } else { next.showAll(viewSize) }
            camera = next
        default: return .ignored
        }
        return .handled
    }

    private func step(_ way: (x: Int, y: Int), by count: Int) {
        if camera == nil { camera = .start(viewSize) }
        // O cursor começa onde o ponteiro estava ou, sem ele, no meio do mapa.
        guard let start = hover else {
            (hover, isKeyboard) = (Land.cell(Land.width / 2, Land.height / 2), true)
            return camera!.reveal(hover!, viewSize)
        }
        isKeyboard = true
        let (x, y) = Land.position(start)
        let cell = Land.cell(min(Land.width - 1, max(0, x + way.x * count)), min(Land.height - 1, max(0, y + way.y * count)))!
        move(to: cell)
        camera!.reveal(cell, viewSize)
    }

    /// Espaço começa um traço, e espaço de novo o termina.
    private func act() {
        guard let hover else { return step((0, 0), by: 0) }
        isKeyboard = true
        guard stroke == nil else { return release() }
        guard let block = tool.block else { return }
        stroke = .work(block, from: hover, to: hover, acrossFirst: nil)
        if !block.isRoad, !block.isZone, block != .park, block != .empty { release() }
    }

    // MARK: Acontecimentos

    private func react(_ old: Events.Values, _ new: Events.Values) {
        // Partida nova: os números só voltam atrás aí.
        guard new.seed == old.seed, new.day >= old.day else { return }
        if new.interventions > old.interventions {
            chimes.play(.bell, note: 54, volume: 0.25)
            say("Intervenção: o Estado cobriu a dívida e fixou o imposto em 14% por seis meses", seconds: 8)
        } else if new.milestone > old.milestone {
            chimes.play(.bell, note: 74, volume: 0.3)
            chimes.play(.bell, note: 81, volume: 0.2)
            let fresh = Tool.keys.filter { $0.block.milestone == new.milestone }.map { Words.block($0.block).lowercased() }
            say("\(Words.stages[new.milestone])! Chegou uma verba de \(Words.money(AlvaraRules.prizes[new.milestone - 1]))"
                + (fresh.isEmpty ? "" : ". Liberado: " + fresh.joined(separator: " e ")), seconds: 7)
        } else if new.requestsMet > old.requestsMet {
            chimes.play(.bell, note: 78, volume: 0.22)
            say("Pedido atendido!", seconds: 4)
        }
    }
}

extension Camera {
    static func start(_ size: CGSize) -> Camera { Camera(columns: Land.width, rows: Land.height, cell: min(36, size.width / 26), size) }
}

/// Dicas dos primeiros minutos, na ordem em que as coisas faltam.
enum Guide {
    static func tip(_ state: AlvaraState) -> String? {
        guard state.milestone == 0 else {
            if state.milestone == 1, !state.blocks.contains(.school) { return "Com uma escola (E) por perto, as casas viram sobrados" }
            return nil
        }
        func has(_ blocks: Block...) -> Bool { blocks.contains(where: state.blocks.contains) }
        if !has(.street) { return "Trace uma rua (1): arraste de uma ponta à outra" }
        if !has(.homes) { return "Marque lotes de moradia (3) ao lado da rua, arrastando" }
        if !has(.works, .shops) { return "Falta trabalho: marque oficinas (5), longe das casas, e comércio (4)" }
        if !has(.coal) { return "Ponha uma usina (7) junto da rua. Ela suja o ar: longe das casas" }
        if !has(.tower) { return "Ponha uma caixa-d'água (6) junto da rua" }
        if state.day < 25 { return "Agora é com os moradores. Pare a mão (H) sobre um lote para saber o que falta" }
        return nil
    }
}

/// A barra de cima só é refeita quando um número muda.
private struct TownBarHost: View, Equatable {
    let values: TownValues
    let setTax: (Int) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View { TownBar(values: values, setTax: setTax) }
}

/// O que está prestes a mudar, com o preço, e o cursor do teclado.
struct GhostView: View, Equatable {
    let camera: Camera
    let cursor: Int?
    var block = Block.empty
    var cells: [Int] = []
    var anchor: Int?
    var isBlocked = false
    var price: String?
    var reach = 0

    var body: some View {
        Canvas { context, size in
            let side = camera.cell
            if reach > 0, let anchor {
                let center = camera.center(anchor), radius = (CGFloat(reach) + 0.5) * side
                let circle = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                context.fill(circle, with: .color(Theme.selection.opacity(0.12)))
                context.stroke(circle, with: .color(Theme.selection), style: .init(lineWidth: 1.5, dash: [6, 4]))
            }
            let tint = isBlocked || block == .empty ? Palette.warning : Theme.selection
            for cell in cells {
                let rect = camera.rect(cell)
                if block.isRoad {
                    context.fill(Path(rect.insetBy(dx: side * 0.12, dy: side * 0.12)), with: .color(Palette.road.opacity(0.75)))
                } else if block != .empty {
                    var faint = context
                    faint.opacity = 0.75
                    BuildingArt.draw(block, level: 0, variant: 0, in: rect, faint)
                }
                context.fill(Path(rect), with: .color(tint.opacity(isBlocked || block == .empty ? 0.32 : 0.14)))
                context.stroke(Path(rect.insetBy(dx: 0.75, dy: 0.75)), with: .color(tint), lineWidth: 1.5)
            }
            if let cursor {
                context.stroke(Path(roundedRect: camera.rect(cursor).insetBy(dx: 1, dy: 1), cornerRadius: side * 0.15), with: .color(Theme.selection), lineWidth: 3)
            }
            if let price, let anchor {
                let text = context.resolve(Text(price).font(.callout.weight(.semibold).monospacedDigit()).foregroundStyle(.white))
                let measure = text.measure(in: size), rect = camera.rect(anchor)
                let width = measure.width + 14, height = measure.height + 6
                let x = min(max(4, rect.midX - width / 2), size.width - width - 4)
                let y = rect.minY - height - 6 < 4 ? rect.maxY + 6 : rect.minY - height - 6
                let box = CGRect(x: x, y: y, width: width, height: height)
                context.fill(Path(roundedRect: box, cornerRadius: height / 2), with: .color(isBlocked ? Palette.warning : Color.black.opacity(0.75)))
                context.draw(text, at: CGPoint(x: box.midX, y: box.midY))
            }
        }
        .allowsHitTesting(false)
    }
}

/// O mapa para leitores de tela, refeito só quando o texto muda.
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

private struct Events: View, Equatable {
    struct Values: Equatable {
        var day, milestone, requestsMet, interventions, seed: Int

        init(_ state: AlvaraState) {
            (day, milestone, requestsMet, interventions) = (state.day, state.milestone, state.requestsMet, state.interventions)
            seed = state.goals[0] * 31 + state.options.hashValue
        }
    }

    let values: Values
    let changed: (Values, Values) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View { Color.clear.onChange(of: values) { changed($0, $1) } }
}
