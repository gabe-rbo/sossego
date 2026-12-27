import MancalaRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Casa sob o ponteiro. Só o anel que mostra o fim da semeadura lê, então mover o mouse não redesenha o tabuleiro.
@MainActor @Observable private final class MancalaHover {
    var house: Int?
}

struct MancalaBoard: View {
    let state: MancalaState
    let session: GameSession<MancalaRules>
    let sower: MancalaSower
    let layout: MancalaLayout

    @State private var hover = MancalaHover()

    private var position: MancalaPosition { state.position }
    private var canPlay: Bool {
        !position.isOver && session.acceptsInput && position.sideToMove.seat != state.computerSeat
    }

    var body: some View {
        let isReady = canPlay && !sower.isBusy
        ZStack(alignment: .topLeading) {
            Canvas { context, size in draw(&context, size, isReady: isReady) }
            MancalaSeeds(pits: sower.pits, layout: layout)
            if isReady { MancalaPreview(hover: hover, position: position, layout: layout) }
            GridBoard(
                size: GridSize(rows: 2, columns: 6),
                maximumCell: layout.cell,
                label: label,
                onPointer: { event in
                    guard event.button == .primary, event.phase == .began, let point = event.cell else { return }
                    act(layout.pit(at: point))
                },
                onKey: handle,
                draw: { _, _ in })
                .roundCursor(size: 0.96)
                .frame(width: layout.grid.width, height: layout.grid.height)
                .onContinuousHover { phase in
                    guard case .active(let location) = phase else { return hover.house = nil }
                    let point = GridPoint(Int(location.y / layout.cell), Int(location.x / layout.cell))
                    let house = GridSize(rows: 2, columns: 6).contains(point) ? layout.pit(at: point) : nil
                    if hover.house != house { hover.house = house }
                }
                .offset(x: layout.grid.minX, y: layout.grid.minY)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
    }

    // MARK: Jogar

    private func act(_ house: Int) {
        // Um clique durante a semeadura só a adianta: a pessoa ainda não viu a posição nova.
        if sower.isBusy { return sower.skip() }
        guard canPlay, position.isLegal(house) else { return }
        session.play(house)
    }

    private func handle(_ point: GridPoint, _ press: KeyPress) -> Bool {
        if press.key == .space {
            if press.phase == .down { act(layout.pit(at: point)) }
            return true
        }
        guard let digit = Int(press.characters), (1...6).contains(digit) else { return false }
        // Os números contam da esquerda para a direita, na fileira de quem tem a vez.
        if press.phase == .down { act(layout.pit(at: GridPoint(position.sideToMove == layout.bottom ? 1 : 0, digit - 1))) }
        return true
    }

    // MARK: Desenho

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, isReady: Bool) {
        let cell = layout.cell
        let board = Path(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 0.75, dy: 0.75), cornerRadius: cell * 0.5)
        context.fill(board, with: .color(MancalaStyle.wood))
        context.stroke(board, with: .color(MancalaStyle.woodEdge), lineWidth: 1.5)
        for pit in 0..<14 {
            let shape = MancalaLayout.shape(layout.rect(of: pit))
            context.fill(shape, with: .color(MancalaStyle.pit))
            let isLegal = isReady && position.isLegal(pit)
            context.stroke(shape, with: .color(isLegal ? MancalaStyle.mark : MancalaStyle.pitEdge),
                           lineWidth: max(1.5, cell * (isLegal ? 0.045 : 0.03)))
            let count = sower.pits[pit].count
            let isStore = pit == 6 || pit == 13
            context.draw(
                Text("\(count)").font(.system(size: cell * (isStore ? 0.38 : 0.28), weight: isStore ? .bold : .semibold, design: .rounded))
                    .foregroundStyle(MancalaStyle.ink.opacity(count == 0 && !isStore ? 0.5 : 1)),
                at: layout.label(of: pit))
        }
        // Um traço sob a casa de onde saíram as sementes e um anel onde a última caiu.
        if let origin = sower.origin {
            let label = layout.label(of: origin), reach = cell * 0.16
            let y = label.y + cell * 0.2
            var line = Path()
            line.move(to: CGPoint(x: label.x - reach, y: y))
            line.addLine(to: CGPoint(x: label.x + reach, y: y))
            context.stroke(line, with: .color(MancalaStyle.ink), style: StrokeStyle(lineWidth: max(2, cell * 0.045), lineCap: .round))
        }
        if let landing = sower.landing {
            let rect = layout.rect(of: landing).insetBy(dx: -cell * 0.035, dy: -cell * 0.035)
            context.stroke(MancalaLayout.shape(rect), with: .color(MancalaStyle.ink), lineWidth: max(1.5, cell * 0.03))
        }
    }

    private func label(for point: GridPoint) -> String {
        let house = layout.pit(at: point)
        let owner: MancalaSide = house < 6 ? .south : .north
        let whose = state.computerSeat == nil ? "casa do \(owner.name.lowercased())"
            : owner == state.humanSide ? "sua casa" : RoomNames.opponent.map { "casa de \($0)" } ?? "casa do computador"
        let count = position[house]
        var parts = ["\(whose) \(point.column + 1)", count == 1 ? "1 semente" : "\(count) sementes"]
        if canPlay, position.isLegal(house) {
            let end = position.landing(of: house)
            if end == position.sideToMove.store { parts.append("termina no armazém") }
            parts.append("pode jogar")
        }
        if state.lastMove == house { parts.append("última jogada") }
        return parts.joined(separator: ", ")
    }
}

/// Uma view por semente, para cada uma voar até a sua cova.
private struct MancalaSeeds: View {
    let pits: [[Int]]
    let layout: MancalaLayout

    private struct Seed: Identifiable {
        let id: Int
        let center: CGPoint
    }

    var body: some View {
        let seeds = pits.enumerated().flatMap { pit, ids in
            ids.enumerated().map { Seed(id: $1, center: layout.seedCenter(pit: pit, index: $0, count: ids.count)) }
        }.sorted { $0.id < $1.id }
        ZStack(alignment: .topLeading) {
            ForEach(seeds) { seed in
                Canvas { context, size in MancalaStyle.drawSeed(&context, seed.id, in: CGRect(origin: .zero, size: size)) }
                    .frame(width: layout.seed, height: layout.seed)
                    .position(seed.center)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Mostra onde cairia a última semente da casa sob o ponteiro.
private struct MancalaPreview: View {
    let hover: MancalaHover
    let position: MancalaPosition
    let layout: MancalaLayout

    var body: some View {
        if let house = hover.house, position.isLegal(house) {
            let rect = layout.rect(of: position.landing(of: house))
            RoundedRectangle(cornerRadius: rect.width / 2)
                .strokeBorder(MancalaStyle.mark, style: StrokeStyle(lineWidth: max(2, layout.cell * 0.05), dash: [5, 4]))
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
                .allowsHitTesting(false)
        }
    }
}
