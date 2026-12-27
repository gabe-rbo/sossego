import HoneycombRules
import SuiteUI
import SwiftUI

/// A paisagem, a peça da vez ao lado e os controles.
struct HoneycombBoard: View {
    let state: HoneycombState
    let session: GameSession<HoneycombRules>

    /// Quantas vezes a peça da vez foi girada.
    @State private var turns = 0
    /// A casa apontada, pelo mouse ou pelo teclado.
    @State private var cursor: HexCell?
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 16) {
            field
            sidebar
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
    }

    // MARK: Campo

    /// Encaixa na tela tudo o que já foi posto mais uma volta de casas livres.
    private func layout(in size: CGSize) -> HexLayout {
        let unit = HexLayout(radius: 1, origin: .zero)
        let points = (state.cells + state.openCells).map(unit.center)
        let minX = points.map(\.x).min()! - sqrt(3) / 2, maxX = points.map(\.x).max()! + sqrt(3) / 2
        let minY = points.map(\.y).min()! - 1, maxY = points.map(\.y).max()! + 1
        let radius = max(6, min(size.width / (maxX - minX), size.height / (maxY - minY), 46))
        return HexLayout(radius: radius, origin: CGPoint(x: size.width / 2 - (minX + maxX) / 2 * radius,
                                                         y: size.height / 2 - (minY + maxY) / 2 * radius))
    }

    private var field: some View {
        GeometryReader { proxy in
            let layout = layout(in: proxy.size)
            Canvas { context, _ in draw(layout, &context) }
                .contentShape(.rect)
                .onContinuousHover { phase in
                    if case .active(let location) = phase { cursor = layout.cell(at: location) }
                }
                .onTapGesture { location in
                    isFocused = true
                    cursor = layout.cell(at: location)
                    place()
                }
                .overlay { RightClick { rotate(1) } }
                .accessibilityElement()
                .accessibilityLabel("Paisagem com \(state.tiles.count) peças, \(state.score) pontos")
                .accessibilityAddTraits(.allowsDirectInteraction)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func draw(_ layout: HexLayout, _ context: inout GraphicsContext) {
        var spots = Path()
        if state.remaining > 0 {
            for cell in state.openCells { spots.addPath(layout.outline(cell, reach: 0.9)) }
        }
        context.fill(spots, with: .color(Theme.cell.opacity(0.55)))
        context.stroke(spots, with: .color(Theme.line), lineWidth: 1)
        HoneycombDrawing.draw(Array(zip(state.cells, state.tiles)), in: layout, &context)

        for (number, tile) in state.tiles.enumerated() {
            guard let quest = tile.quest, !quest.isDone else { continue }
            HoneycombDrawing.badge(
                "\(HoneycombRules.progress(of: number, in: state))/\(quest.target)", terrain: quest.terrain,
                at: layout.center(state.cells[number]), size: layout.radius * 0.9, &context)
        }

        // A peça da vez, como ficaria, e quanto ela renderia.
        guard let cursor, let current = state.current else { return }
        let move = HexMove(cursor, turns: turns)
        guard let after = HoneycombRules.applying(move, to: state) else { return }
        var ghost = context
        ghost.opacity = 0.85
        HoneycombDrawing.draw([(cursor, current.turned(turns))], in: layout, &ghost)
        context.stroke(layout.outline(cursor), with: .color(Theme.selection), lineWidth: max(2, layout.radius * 0.1))
        let gain = after.score - state.score
        let middle = layout.center(cursor)
        let above = CGPoint(x: middle.x, y: middle.y - layout.radius * 1.15)
        let text = Text("+\(gain)").font(.system(size: max(12, layout.radius * 0.45), weight: .bold, design: .rounded))
            .foregroundStyle(Theme.ink)
        let resolved = context.resolve(text)
        let size = resolved.measure(in: CGSize(width: 200, height: 100))
        context.fill(
            Path(roundedRect: CGRect(x: above.x - size.width / 2 - 8, y: above.y - size.height / 2 - 3,
                                     width: size.width + 16, height: size.height + 6), cornerRadius: 9),
            with: .color(Theme.cell))
        context.draw(resolved, at: above)
    }

    // MARK: Lateral

    private var sidebar: some View {
        VStack(spacing: 14) {
            Text(state.remaining == 1 ? "Última peça" : "\(state.remaining) peças")
                .font(.headline)
                .monospacedDigit()
            if let current = state.current {
                HexTileView(tile: current.turned(turns))
                    .frame(width: 104, height: 120)
                    .contentShape(.rect)
                    .onTapGesture { rotate(1) }
                    .accessibilityLabel(describe(current.turned(turns)))
                GlassEffectContainer {
                    HStack(spacing: 8) {
                        Button("Girar para a esquerda", systemImage: "rotate.left") { rotate(-1) }
                        Button("Girar para a direita", systemImage: "rotate.right") { rotate(1) }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                }
                if state.remaining > 1, state.queue.count > 1 {
                    Text("Depois").font(.caption).foregroundStyle(.secondary)
                    HexTileView(tile: state.queue[1])
                        .frame(width: 58, height: 66)
                        .opacity(0.8)
                        .accessibilityLabel("Depois: " + describe(state.queue[1]))
                }
            }
        }
        .frame(width: 130)
    }

    private func describe(_ tile: HexTile) -> String {
        let names = Terrain.allCases.compactMap { terrain in
            let count = tile.sides.count { $0 == terrain }
            return count > 0 ? "\(terrain.name) em \(count)" : nil
        }
        let quest = tile.quest.map { ". Pede \($0.target) peças de \($0.terrain.name)" } ?? ""
        return "Peça: " + names.joined(separator: ", ") + quest
    }

    // MARK: Ações

    private func rotate(_ step: Int) {
        turns = (turns + step + 6) % 6
    }

    private func place() {
        guard session.acceptsInput, let cursor else { return }
        if session.play(HexMove(cursor, turns: turns)) {
            turns = 0
            self.cursor = nil
        }
    }

    /// Leva o cursor do teclado à casa livre mais próxima na direção da seta.
    private func move(_ dx: CGFloat, _ dy: CGFloat) {
        let unit = HexLayout(radius: 1, origin: .zero)
        let open = state.openCells
        let from = unit.center(cursor.flatMap { open.contains($0) ? $0 : nil } ?? open[0])
        guard let current = cursor, open.contains(current) else {
            cursor = open.first
            return
        }
        cursor = open.filter { cell in
            let to = unit.center(cell)
            return (to.x - from.x) * dx + (to.y - from.y) * dy > 0.3
        }
        .min { a, b in
            // Desviar para o lado custa o dobro.
            func cost(_ cell: HexCell) -> CGFloat {
                let to = unit.center(cell)
                let along = (to.x - from.x) * dx + (to.y - from.y) * dy
                return along + 2 * abs((to.x - from.x) * dy - (to.y - from.y) * dx)
            }
            return cost(a) < cost(b)
        } ?? current
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), state.remaining > 0 else {
            return .ignored
        }
        switch press.key {
        case .leftArrow: move(-1, 0)
        case .rightArrow: move(1, 0)
        case .upArrow: move(0, -1)
        case .downArrow: move(0, 1)
        case .space, .return: place()
        default:
            switch press.characters.lowercased() {
            case "r", "e": rotate(1)
            case "q": rotate(-1)
            default: return .ignored
            }
        }
        return .handled
    }
}

/// Recebe só o botão direito; todo o resto passa para a view de baixo.
private struct RightClick: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.action = action }

    final class Catcher: NSView {
        var action: (() -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .rightMouseDown ? super.hitTest(point) : nil
        }

        override func rightMouseDown(with event: NSEvent) { action?() }
    }
}
