import LatinKit
import SuiteCore
import SuiteUI
import SwiftUI
import TowersRules

/// Onde ficam as casas e as pistas em volta delas.
struct TowersLayout {
    let side: Int
    let cell: CGFloat
    let margin: CGFloat

    init(side: Int, fitting size: CGSize, maximumCell: CGFloat = GridMetrics.largestCell) {
        self.side = side
        // A margem das pistas mede sete décimos de casa de cada lado.
        cell = max(1, min(maximumCell, min(size.width, size.height) / (CGFloat(side) + 1.4)).rounded(.down))
        margin = (cell * 0.7).rounded(.down)
    }

    var length: CGFloat { cell * CGFloat(side) + margin * 2 }
    var bounds: CGRect { CGRect(x: margin, y: margin, width: cell * CGFloat(side), height: cell * CGFloat(side)) }

    func rect(_ index: Int) -> CGRect {
        CGRect(x: margin + CGFloat(index % side) * cell, y: margin + CGFloat(index / side) * cell, width: cell, height: cell)
    }

    func rect(ofClue index: Int) -> CGRect {
        let along = margin + CGFloat(index % side) * cell
        let far = margin + cell * CGFloat(side)
        return switch TowersEdge(rawValue: index / side)! {
        case .top: CGRect(x: along, y: 0, width: cell, height: margin)
        case .bottom: CGRect(x: along, y: far, width: cell, height: margin)
        case .left: CGRect(x: 0, y: along, width: margin, height: cell)
        case .right: CGRect(x: far, y: along, width: margin, height: cell)
        }
    }

    func cell(at point: CGPoint) -> Int? {
        guard bounds.contains(point) else { return nil }
        let row = Int((point.y - margin) / cell), column = Int((point.x - margin) / cell)
        return min(side - 1, row) * side + min(side - 1, column)
    }
}

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct TowersPainter {
    let state: TowersState
    let layout: TowersLayout
    var selected: Int?
    var hint: LatinHint?

    private static let written = Color(light: 0x1F5F9E, dark: 0xA9D2FA)

    private var side: Int { state.board.side }
    private var cell: CGFloat { layout.cell }

    func draw(_ context: inout GraphicsContext) {
        let bounds = layout.bounds
        let corner = cell * 0.16
        var inner = context
        inner.clip(to: Path(roundedRect: bounds, cornerRadius: corner))
        inner.fill(Path(bounds), with: .color(Theme.cell))
        if let selected, selected < side * side {
            for peer in LatinPuzzle.peers(of: selected, side: side) {
                inner.fill(Path(layout.rect(peer)), with: .color(Theme.selection.opacity(0.09)))
            }
            inner.fill(Path(layout.rect(selected)), with: .color(Theme.selection.opacity(0.28)))
        }
        if let hint {
            for index in hint.evidence { inner.fill(Path(layout.rect(index)), with: .color(Theme.glow.opacity(0.75))) }
        }

        var lines = Path()
        for k in 1..<side {
            let offset = CGFloat(k) * cell
            lines.move(to: CGPoint(x: bounds.minX + offset, y: bounds.minY))
            lines.addLine(to: CGPoint(x: bounds.minX + offset, y: bounds.maxY))
            lines.move(to: CGPoint(x: bounds.minX, y: bounds.minY + offset))
            lines.addLine(to: CGPoint(x: bounds.maxX, y: bounds.minY + offset))
        }
        inner.stroke(lines, with: .color(Theme.line), lineWidth: 1)

        let conflicts = state.entries.conflicts
        for index in state.entries.values.indices {
            if state.entries.values[index] != 0 {
                tower(&inner, index, isConflicting: conflicts.contains(index))
            } else {
                notes(&inner, index)
            }
        }
        marks(&inner)
        context.stroke(Path(roundedRect: bounds.insetBy(dx: 1, dy: 1), cornerRadius: corner),
                       with: .color(Theme.ink.opacity(0.55)), lineWidth: 2)
        for index in state.board.clues.indices { clue(&context, index) }
    }

    /// O telhado sobe com a altura e mostra mais parede; a cor também escurece. O número diz o resto.
    private func tower(_ context: inout GraphicsContext, _ index: Int, isConflicting: Bool) {
        let height = state.entries.values[index]
        let isGiven = state.board.givens[index] != 0
        let frame = layout.rect(index)
        let share = CGFloat(height) / CGFloat(side)
        let lift = cell * 0.24 * share
        let foot = frame.maxY - cell * 0.1
        let block = CGRect(x: frame.midX - cell * 0.33, y: foot - lift - cell * 0.55, width: cell * 0.66, height: cell * 0.55 + lift)
        let roof = CGRect(x: block.minX, y: block.minY, width: block.width, height: cell * 0.55)
        let radius = cell * 0.09
        let steps = Double(share)
        context.fill(Path(roundedRect: block, cornerRadius: radius), with: .color(Color(light: 0x7F98B0, dark: 0x1B2836)))
        context.fill(Path(roundedRect: roof, cornerRadius: radius), with: .color(Color(light: 0xE9F0F7, dark: 0x33475C)))
        context.fill(Path(roundedRect: roof, cornerRadius: radius),
                     with: .color(Color(light: 0x8FB4D8, dark: 0x5C8AB8).opacity(0.75 * steps)))
        context.stroke(Path(roundedRect: roof, cornerRadius: radius),
                       with: .color(isConflicting ? Theme.error : Color(light: 0x7F98B0, dark: 0x1B2836)),
                       lineWidth: isConflicting ? max(2, cell * 0.05) : 1)
        // O sublinhado avisa do número repetido sem depender da cor.
        context.draw(
            Text(verbatim: "\(height)")
                .font(.system(size: cell * 0.42, weight: isGiven ? .heavy : .medium, design: .rounded))
                .underline(isConflicting)
                .foregroundStyle(isConflicting ? Theme.error : isGiven ? Theme.ink : Self.written),
            at: CGPoint(x: roof.midX, y: roof.midY))
    }

    private func notes(_ context: inout GraphicsContext, _ index: Int) {
        let frame = layout.rect(index)
        let columns = side > 4 ? 3 : 2
        let rows = (side + columns - 1) / columns
        for digit in state.entries.notes[index].digits {
            let x = frame.minX + cell * (0.06 + 0.88 * (CGFloat((digit - 1) % columns) + 0.5) / CGFloat(columns))
            let y = frame.minY + cell * (0.06 + 0.88 * (CGFloat((digit - 1) / columns) + 0.5) / CGFloat(rows))
            context.draw(
                Text(verbatim: "\(digit)").font(.system(size: max(10, cell * 0.24), weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.75)),
                at: CGPoint(x: x, y: y))
        }
    }

    /// Contorno cheio nas casas que mudam, tracejado nas que justificam, e a casa escolhida.
    private func marks(_ context: inout GraphicsContext) {
        func outline(_ index: Int) -> Path {
            Path(roundedRect: layout.rect(index).insetBy(dx: 2, dy: 2), cornerRadius: cell * 0.14)
        }
        let width = max(2, cell * 0.05)
        if let hint {
            for index in hint.targets { context.stroke(outline(index), with: .color(Theme.selection), lineWidth: width) }
            for index in hint.evidence where !hint.targets.contains(index) {
                context.stroke(outline(index), with: .color(Theme.selection),
                               style: StrokeStyle(lineWidth: max(1.5, cell * 0.035), dash: [cell * 0.12, cell * 0.1]))
            }
        } else if let selected, selected < side * side {
            context.stroke(outline(selected), with: .color(Theme.selection), lineWidth: width)
        }
    }

    /// Mais clara quando a fileira a cumpre; em vermelho e sublinhada quando a contraria.
    private func clue(_ context: inout GraphicsContext, _ index: Int) {
        guard let number = state.board.clues[index] else { return }
        let frame = layout.rect(ofClue: index)
        let center = CGPoint(x: frame.midX, y: frame.midY)
        if hint?.clues.contains(index) == true {
            let radius = layout.margin * 0.46
            let disc = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            context.fill(disc, with: .color(Theme.glow))
            context.stroke(disc, with: .color(Theme.selection), lineWidth: max(2, cell * 0.05))
        }
        let status = state.status(ofClue: index)
        let color = switch status {
        case .open: Theme.ink
        case .satisfied: Theme.faintInk
        case .wrong: Theme.error
        }
        context.draw(
            Text(verbatim: "\(number)").font(.system(size: cell * 0.38, weight: .semibold, design: .rounded)).foregroundStyle(color),
            at: center)
        if status == .wrong {
            let bar = CGRect(x: center.x - cell * 0.14, y: center.y + cell * 0.2, width: cell * 0.28, height: max(2, cell * 0.05))
            context.fill(Path(roundedRect: bar, cornerRadius: bar.height / 2), with: .color(color))
        }
    }
}

/// Um 4 × 4 pela metade.
struct TowersArtwork: View {
    private static let state: TowersState = {
        let board = TowersBoard(rows: [".3.1..", "2.....", "..4..2", ".....4", "4.....", "..3.1."])!
        return TowersState(board: board, values: [
            2, 1, 4, 3,
            3, 4, 0, 2,
            4, 3, 2, 1,
            1, 0, 3, 4,
        ])!
    }()

    var body: some View {
        GeometryReader { proxy in
            let layout = TowersLayout(side: 4, fitting: CGSize(width: proxy.size.width * 0.92, height: proxy.size.height * 0.92))
            Canvas { context, _ in TowersPainter(state: Self.state, layout: layout).draw(&context) }
                .frame(width: layout.length, height: layout.length)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
