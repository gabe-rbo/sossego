import FuxicoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// A mesa com a escolha de quem joga: mouse, arrasto, teclado e os voos dos fuxicos.
struct FuxicoBoard: View {
    let state: FuxicoState
    let session: GameSession<FuxicoRules>
    let layout: FuxicoLayout

    /// Uma cor de um cesto (ou do centro).
    struct Source: Equatable {
        var basket: Int
        var color: Int
    }

    private struct Press {
        var start: CGPoint
        var moved = false
        /// Apertou na cor que já estava escolhida: soltar sem arrastar a larga.
        var returns = false
    }

    private struct Stamp: Equatable {
        var cursor: Int
        var state: FuxicoState
    }

    struct Flight: Identifiable {
        let id: Int
        let color: Int
        let from: CGPoint
        let to: CGPoint
        let fromSize: CGFloat
        let toSize: CGFloat
        /// O lugar que ele vai ocupar, se continuar na mesa.
        let landing: FuxicoScene.Landing?
    }

    @State private var picked: Source?
    /// Linha sob o mouse ou escolhida no teclado; 5 é o chão.
    @State private var target: Int?
    /// Só o mouse desfaz o que o mouse apontou.
    @State private var isPointed = false
    @State private var press: Press?
    @State private var drag: CGPoint?
    @State private var warning: String?
    @State private var takes: [Int: FuxicoState.Taken] = [:]
    @State private var flights: [Flight] = []
    /// Rodada em que a pessoa já jogou: o resumo da anterior some.
    @State private var playedRound = 0
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var table: FuxicoTable { state.table }
    private var canAct: Bool { table.turn == 0 && !table.isOver && session.acceptsInput }
    private var showsSewing: Bool {
        !state.lastSewing.isEmpty && (table.isOver || playedRound != table.round)
    }
    /// A escolha ainda existe na mesa.
    private var held: Source? {
        guard canAct, let picked, table.count(picked.basket, picked.color) > 0 else { return nil }
        return picked
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            FuxicoScene(state: state, layout: layout, takes: takes, showsSewing: showsSewing,
                        landing: Set(flights.compactMap(\.landing)), names: fuxicoNames).equatable()
            overlay
            ForEach(flights) { FuxicoFlightView(flight: $0) }
            accessibility
            FuxicoPointer(handler: handle)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: key)
        .onAppear {
            isFocused = true
            recall()
        }
        .onChange(of: Stamp(cursor: session.match?.cursor ?? 0, state: state)) { old, new in advance(old, new) }
    }

    // MARK: Mudança na partida

    private func advance(_ old: Stamp, _ new: Stamp) {
        warning = nil
        picked = nil
        target = nil
        drag = nil
        press = nil
        flights = []
        guard new.cursor == old.cursor + 1, let taken = new.state.lastTaken else {
            // Desfazer, recomeçar ou abrir: nada voa.
            recall()
            return
        }
        takes[taken.seat] = taken
        if taken.seat == 0 { playedRound = old.state.table.round }
        let name = fuxicoNames[taken.seat], cloth = FuxicoCloth.all[taken.move.color]
        var said = "\(name) pegou \(cloth.counted(taken.count))"
        if new.state.table.round != old.state.table.round { said += ". Rodada \(new.state.table.round)" }
        AccessibilityNotification.Announcement(said).post()
        if !reduceMotion {
            let closed = new.state.table.round != old.state.table.round || new.state.table.isOver
            fly(taken, from: old.state.table, cursor: new.cursor, closed: closed)
        }
    }

    /// Percorre as jogadas em vigor para lembrar o que cada um pegou e se você já jogou nesta rodada.
    private func recall() {
        takes = [:]
        playedRound = 0
        guard let match = session.match else { return }
        for count in 0..<match.cursor {
            guard let taken = match.state(after: count + 1).lastTaken else { continue }
            takes[taken.seat] = taken
            if taken.seat == 0 { playedRound = match.state(after: count).table.round }
        }
    }

    /// Do cesto para a linha, calculado na mesa de antes da jogada.
    private func fly(_ taken: FuxicoState.Taken, from old: FuxicoTable, cursor: Int, closed: Bool) {
        let move = taken.move, seat = taken.seat
        let sources: [CGPoint] = move.basket == old.center
            ? Array(repeating: layout.centerPiece(move.color), count: taken.count)
            : layout.spots(basket: move.basket, table: old).filter { $0.color == move.color }.map(\.center)
        let waiting = move.row < 5 ? old.lineCount(seat, move.row) : 0
        let fits = move.row < 5 ? min(taken.count, move.row + 1 - waiting) : 0
        let floor = old.floorItems(seat).count + (taken.tookThimble ? 1 : 0)
        flights = sources.enumerated().map { i, from in
            let box: CGRect
            var landing: FuxicoScene.Landing?
            if i < fits {
                box = seat == 0 ? layout.lineSlot(move.row, waiting + i) : layout.smallLineSlot(seat, move.row, waiting + i)
                landing = .init(seat: seat, row: move.row, index: waiting + i)
            } else {
                let slot = min(6, floor + i - fits)
                box = seat == 0 ? layout.floorSlot(slot) : layout.smallFloorSlot(seat, slot)
                if floor + i - fits < 7 { landing = .init(seat: seat, row: 5, index: slot) }
            }
            return Flight(id: cursor * 100 + i, color: move.color, from: layout.screen(from),
                          to: layout.screen(CGPoint(x: box.midX, y: box.midY)),
                          fromSize: layout.piece * layout.scale, toSize: box.width * 0.9 * layout.scale, landing: closed ? nil : landing)
        }
        let batch = flights.first?.id
        Task {
            try? await Task.sleep(for: .milliseconds(460))
            if flights.first?.id == batch { flights = [] }
        }
    }

    // MARK: O que acontece se jogar

    /// Quantos entram na linha, quantos caem, se vem o dedal e quantos pontos o chão passa a custar a mais.
    private func outcome(_ source: Source, row: Int) -> (fits: Int, falls: Int, thimble: Bool, cost: Int) {
        let amount = table.count(source.basket, source.color)
        let fits = row < 5 ? min(amount, row + 1 - table.lineCount(0, row)) : 0
        let thimble = source.basket == table.center && table.hasThimble
        let used = table.floorItems(0).count
        let after = min(7, used + amount - fits + (thimble ? 1 : 0))
        let cost = FuxicoTable.floorCosts[used..<max(used, after)].reduce(0, +)
        return (fits, amount - fits, thimble, cost)
    }

    private func refusal(_ source: Source, row: Int) -> String {
        if let color = table.lineColor(0, row) {
            if color != source.color { return "A linha \(row + 1) já está com \(FuxicoCloth.all[color].many)." }
            return "A linha \(row + 1) já está cheia."
        }
        return "A fileira \(row + 1) já tem um fuxico \(FuxicoCloth.all[source.color].one) costurado."
    }

    private func play(_ row: Int) {
        guard let source = held else { return }
        let move = FuxicoRules.Move(basket: source.basket, color: source.color, row: row)
        guard state.canPlay(move), session.play(move) else {
            warning = refusal(source, row: row)
            AccessibilityNotification.Announcement(warning ?? "").post()
            return
        }
        warning = nil
        picked = nil
        target = nil
    }

    private func drop() {
        picked = nil
        target = nil
        warning = nil
        drag = nil
    }

    // MARK: Mouse

    private func source(at p: CGPoint) -> Source? {
        for basket in 0..<layout.basketCount where layout.basket(basket).contains(p) {
            let spots = layout.spots(basket: basket, table: table)
            let near = spots.min { hypot($0.center.x - p.x, $0.center.y - p.y) < hypot($1.center.x - p.x, $1.center.y - p.y) }
            guard let near, hypot(near.center.x - p.x, near.center.y - p.y) < layout.piece * 0.75 else { return nil }
            return Source(basket: basket, color: near.color)
        }
        for color in 0..<5 where layout.centerSlot(color).contains(p) && table.count(table.center, color) > 0 {
            return Source(basket: table.center, color: color)
        }
        return nil
    }

    private func row(at p: CGPoint) -> Int? {
        for row in 0..<5 where layout.line(row).contains(p) { return row }
        return layout.floor.contains(p) ? FuxicoRules.Move.floor : nil
    }

    private func handle(_ event: FuxicoPointer.Event) {
        switch event {
        case .down(let location):
            isFocused = true
            guard canAct else { return }
            let p = layout.designPoint(location)
            press = Press(start: location)
            warning = nil
            if let source = source(at: p) {
                press?.returns = picked == source
                picked = source
                target = nil
            } else if row(at: p) == nil {
                drop()
            }
        case .dragged(let location):
            guard var current = press else { return }
            if hypot(location.x - current.start.x, location.y - current.start.y) > 5 { current.moved = true }
            press = current
            guard current.moved, held != nil, source(at: layout.designPoint(current.start)) != nil else { return }
            drag = location
            target = row(at: layout.designPoint(location))
            isPointed = true
        case .up(let location):
            guard let current = press else { return }
            press = nil
            let p = layout.designPoint(location), dragged = drag != nil
            drag = nil
            if let row = row(at: p), held != nil {
                play(row)
            } else if dragged {
                target = nil
            } else if current.returns {
                drop()
            }
        case .moved(let location):
            guard held != nil else { return }
            let over = row(at: layout.designPoint(location))
            if over != target, over != nil || isPointed {
                isPointed = over != nil
                target = over
                warning = nil
            }
        case .exited:
            if isPointed, press == nil { target = nil }
        }
    }

    // MARK: Teclado

    private var choices: [Source] {
        (0...table.center).flatMap { basket in
            (0..<5).compactMap { table.count(basket, $0) > 0 ? Source(basket: basket, color: $0) : nil }
        }
    }

    /// Anda de cor em cor, ou de cesto em cesto.
    private func step(_ delta: Int, baskets: Bool) {
        let all = choices
        guard !all.isEmpty else { return }
        warning = nil
        guard let current = held, let index = all.firstIndex(of: current) else {
            picked = delta > 0 ? all.first : all.last
            return
        }
        var next = index
        repeat {
            next = (next + delta + all.count) % all.count
        } while baskets && all[next].basket == current.basket && next != index
        // Voltando de cesto em cesto, para na primeira cor dele.
        if baskets { while next > 0 && all[next - 1].basket == all[next].basket { next -= 1 } }
        picked = all[next]
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        if press.key == .escape {
            guard picked != nil || target != nil else { return .ignored }
            if target != nil { target = nil; warning = nil } else { drop() }
            return .handled
        }
        guard canAct else { return .ignored }
        switch press.key {
        case .leftArrow: step(-1, baskets: false)
        case .rightArrow: step(1, baskets: false)
        case .tab: step(press.modifiers.contains(.shift) ? -1 : 1, baskets: true)
        case KeyEquivalent("\u{19}"): step(-1, baskets: true)
        case .upArrow, .downArrow:
            let delta = press.key == .upArrow ? -1 : 1
            if held == nil {
                step(delta, baskets: true)
            } else {
                warning = nil
                isPointed = false
                target = target.map { ($0 + delta + 6) % 6 } ?? (delta > 0 ? 0 : 5)
            }
        case .space, .return:
            if held == nil { step(1, baskets: false) }
            else if let target { play(target) }
            else { warning = "Escolha a linha com 1 a 5, ou 0 para o chão." }
        default:
            guard let digit = Int(press.characters), (0...5).contains(digit) else { return .ignored }
            guard let source = held else {
                warning = "Primeiro escolha uma cor com as setas."
                return .handled
            }
            let row = digit == 0 ? FuxicoRules.Move.floor : digit - 1
            target = row
            isPointed = false
            warning = state.canPlay(.init(basket: source.basket, color: source.color, row: row))
                ? nil : refusal(source, row: row)
        }
        return .handled
    }

    // MARK: Por cima da mesa

    private var overlay: some View {
        Canvas { context, _ in
            var design = context
            layout.apply(to: &design)
            drawChoice(&design)
            drawPanel(&design)
            if let drag, let source = held {
                let size = layout.piece * layout.scale
                let count = table.count(source.basket, source.color)
                for i in 0..<min(count, 4) {
                    FuxicoArt.rosette(&context, color: source.color,
                                      center: CGPoint(x: drag.x + CGFloat(i) * size * 0.3, y: drag.y + CGFloat(i) * 3),
                                      diameter: size)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func ring(_ context: inout GraphicsContext, _ path: Path, width: CGFloat = 2.5,
                      color: Color = Theme.selection) {
        context.stroke(path, with: .color(color), lineWidth: width)
    }

    private func drawChoice(_ context: inout GraphicsContext) {
        guard let source = held else { return }
        let radius = layout.piece * 0.58
        if source.basket == table.center {
            let at = layout.centerPiece(source.color)
            ring(&context, Path(roundedRect: CGRect(x: at.x - radius, y: at.y - radius,
                                                    width: radius * 2 + 22, height: radius * 2), cornerRadius: radius),
                 width: 3)
        } else {
            for spot in layout.spots(basket: source.basket, table: table) where spot.color == source.color {
                context.fill(FuxicoArt.circle(spot.center, radius + 2), with: .color(Theme.glow))
                FuxicoArt.rosette(&context, color: spot.color, center: spot.center, diameter: layout.piece * 1.04)
                ring(&context, FuxicoArt.circle(spot.center, radius), width: 2.5)
            }
        }
        // As linhas onde cabem.
        for row in 0..<5 where state.canPlay(.init(basket: source.basket, color: source.color, row: row)) {
            let box = layout.lineSlot(row, row).union(layout.lineSlot(row, 0))
            let path = Path(roundedRect: box, cornerRadius: layout.cell / 2)
            context.fill(path, with: .color(Theme.selection.opacity(0.14)))
            ring(&context, path)
        }
        ring(&context, Path(roundedRect: layout.floor.insetBy(dx: -1, dy: 0), cornerRadius: 7), width: 1.2)
        guard let target else { return }
        let legal = state.canPlay(.init(basket: source.basket, color: source.color, row: target))
        guard legal else {
            ring(&context, Path(roundedRect: layout.line(target), cornerRadius: 8), width: 2.5, color: Theme.error)
            return
        }
        let result = outcome(source, row: target)
        if target < 5 {
            ring(&context, Path(roundedRect: layout.line(target), cornerRadius: 8), width: 3)
            let waiting = table.lineCount(0, target)
            for i in 0..<result.fits {
                let box = layout.lineSlot(target, waiting + i)
                FuxicoArt.rosette(&context, color: source.color, center: CGPoint(x: box.midX, y: box.midY),
                                  diameter: layout.cell * 0.9, opacity: 0.65)
            }
        } else {
            ring(&context, Path(roundedRect: layout.floor.insetBy(dx: -1, dy: 0), cornerRadius: 7), width: 3)
        }
        var slot = table.floorItems(0).count
        if result.thimble, slot < 7 {
            let box = layout.floorSlot(slot)
            FuxicoArt.thimble(&context, center: CGPoint(x: box.midX, y: box.midY), size: box.width * 0.85)
            ring(&context, Path(roundedRect: box, cornerRadius: 6), width: 2, color: Theme.error)
            slot += 1
        }
        for _ in 0..<result.falls where slot < 7 {
            let box = layout.floorSlot(slot)
            FuxicoArt.rosette(&context, color: source.color, center: CGPoint(x: box.midX, y: box.midY),
                              diameter: box.width * 0.86, opacity: 0.65)
            ring(&context, Path(roundedRect: box, cornerRadius: 6), width: 2, color: Theme.error)
            slot += 1
        }
    }

    // MARK: Painel de pontos e avisos

    private var sewingSummary: String {
        state.lastSewing.indices.map { seat in
            let item = state.lastSewing[seat], gained = item.sewn.reduce(0) { $0 + $1.points }
            return "\(fuxicoNames[seat]) +\(gained)" + (item.floor > 0 ? " −\(item.floor)" : "")
        }.joined(separator: "\n")
    }

    private var message: (text: String, color: Color) {
        if let warning { return (warning, Theme.error) }
        if table.isOver {
            return (showsSewing ? "Última rodada:\n" + sewingSummary : "Fim de jogo.", Theme.ink)
        }
        if let source = held {
            let cloth = FuxicoCloth.all[source.color]
            if let target, state.canPlay(.init(basket: source.basket, color: source.color, row: target)) {
                let result = outcome(source, row: target)
                var text = target < 5 ? "Linha \(target + 1): \(result.fits == 1 ? "entra" : "entram") \(result.fits)"
                    : "Chão: nenhum entra"
                text += result.falls == 0 ? ", nada cai" : ", \(result.falls == 1 ? "cai" : "caem") \(result.falls)"
                if result.thimble { text += ", mais o dedal" }
                if result.cost > 0 { text += " (−\(result.cost))" }
                return (text + ".", Theme.ink)
            }
            return ("\(cloth.counted(table.count(source.basket, source.color))). Escolha a linha ou o chão.", Theme.ink)
        }
        if showsSewing { return ("Fim da rodada \(table.round - 1):\n" + sewingSummary, Theme.ink) }
        if canAct {
            // O último adversário a jogar, para acompanhar sem olhar os cartões.
            if let taken = state.lastTaken, taken.seat != 0 {
                return ("\(fuxicoNames[taken.seat]) pegou \(FuxicoCloth.all[taken.move.color].counted(taken.count)). Sua vez.",
                        Theme.ink)
            }
            return ("Sua vez: escolha uma cor num cesto ou no centro.", Theme.ink)
        }
        return ("Vez de \(fuxicoNames[table.turn]).", Theme.ink)
    }

    private func drawPanel(_ context: inout GraphicsContext) {
        let panel = layout.panel
        // Deixa lugar para os números das linhas.
        let box = CGRect(x: panel.minX, y: panel.minY, width: panel.width - 2, height: panel.height)
        FuxicoArt.patch(&context, box)
        let left = box.minX + 10
        context.draw(Text("\(table.score(0))").font(.system(size: 30, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.ink), at: CGPoint(x: left, y: box.minY + 24), anchor: .leading)
        let label = table.score(0) == 1 ? "seu ponto" : "seus pontos"
        context.draw(Text("\(label)\nrodada \(table.round)").font(.system(size: 11)).foregroundStyle(Theme.ink),
                     at: CGPoint(x: left + (table.score(0) > 99 ? 60 : table.score(0) > 9 ? 42 : 26), y: box.minY + 24),
                     anchor: .leading)
        let message = message
        context.draw(Text(message.text).font(.system(size: 12, weight: .medium)).foregroundStyle(message.color),
                     in: CGRect(x: left, y: box.minY + 46, width: box.width - 18, height: box.height - 52))
    }

    // MARK: VoiceOver

    private func element(_ rect: CGRect, _ label: String) -> some View {
        let box = layout.screen(rect)
        return Color.clear
            .frame(width: box.width, height: box.height)
            .accessibilityElement()
            .accessibilityLabel(label)
            .position(x: box.midX, y: box.midY)
    }

    private func contents(_ basket: Int) -> String {
        let parts = (0..<5).compactMap { color in
            table.count(basket, color) > 0 ? FuxicoCloth.all[color].counted(table.count(basket, color)) : nil
        }
        return parts.isEmpty ? "vazio" : parts.joined(separator: ", ")
    }

    private func quiltText(_ seat: Int) -> String {
        let rows = (0..<5).map { row in
            let sewn = (0..<5).filter { table.isSewn(seat, row, $0) }
                .map { FuxicoCloth.all[FuxicoTable.color(row: row, column: $0)].one }
            return "fileira \(row + 1): \(sewn.isEmpty ? "vazia" : sewn.joined(separator: ", "))"
        }
        return rows.joined(separator: "; ")
    }

    private func lineText(_ seat: Int, _ row: Int) -> String {
        guard let color = table.lineColor(seat, row) else { return "Linha \(row + 1), vazia" }
        return "Linha \(row + 1), \(table.lineCount(seat, row)) de \(row + 1), \(FuxicoCloth.all[color].many)"
    }

    private func finalText(_ seat: Int) -> String {
        let bonus = state.bonuses(seat), won = state.winners?.contains(seat) == true
        return "\(fuxicoNames[seat]): \(quantity(table.score(seat), "ponto", "pontos"))\(won ? ", venceu" : ""). Bônus: fileiras "
            + "\(bonus.rows * FuxicoTable.rowBonus), colunas \(bonus.columns * FuxicoTable.columnBonus), "
            + "cores \(bonus.colors * FuxicoTable.colorBonus)."
    }

    @ViewBuilder private var accessibility: some View {
        if table.isOver {
            ForEach(0..<layout.players, id: \.self) { seat in
                let row = layout.market.height / CGFloat(layout.players)
                element(CGRect(x: layout.market.minX, y: layout.market.minY + CGFloat(seat) * row,
                               width: layout.market.width, height: row), finalText(seat))
            }
        }
        ForEach(table.isOver ? [] : Array(0...table.center), id: \.self) { basket in
            element(basket == table.center ? layout.center : layout.basket(basket),
                    (basket == table.center ? "Centro" : "Cesto \(basket + 1)") + ": " + contents(basket)
                        + (basket == table.center && table.hasThimble ? ", com o dedal" : ""))
                .accessibilityActions {
                    ForEach(0..<5, id: \.self) { color in
                        if table.count(basket, color) > 0 {
                            Button("Escolher \(FuxicoCloth.all[color].many)") {
                                picked = Source(basket: basket, color: color)
                            }
                        }
                    }
                }
        }
        ForEach(0..<5, id: \.self) { row in
            element(layout.line(row), lineText(0, row))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { play(row) }
        }
        element(layout.floor, "Chão, \(table.floorItems(0).count) lugares ocupados")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { play(FuxicoRules.Move.floor) }
        element(layout.quiltArea, "Sua colcha. " + quiltText(0))
        element(layout.panel, "\(quantity(table.score(0), "ponto", "pontos")). \(message.text)")
        ForEach(1..<layout.players, id: \.self) { seat in
            element(layout.card(seat), "\(fuxicoNames[seat]), \(quantity(table.score(seat), "ponto", "pontos")). "
                    + (0..<5).map { lineText(seat, $0) }.joined(separator: "; ")
                    + ". Chão: \(table.floorItems(seat).count). Colcha, " + quiltText(seat))
        }
    }
}

/// Um fuxico a caminho.
private struct FuxicoFlightView: View {
    let flight: FuxicoBoard.Flight
    @State private var arrived = false

    var body: some View {
        let size = flight.fromSize
        Canvas { context, _ in
            FuxicoArt.rosette(&context, color: flight.color, center: CGPoint(x: size / 2 + 2, y: size / 2 + 2),
                              diameter: size)
        }
        .frame(width: size + 4, height: size + 4)
        .scaleEffect(arrived ? flight.toSize / size : 1)
        .position(arrived ? flight.to : flight.from)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { withAnimation(.easeInOut(duration: 0.42)) { arrived = true } }
    }
}
