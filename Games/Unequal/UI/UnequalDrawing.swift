import LatinKit
import SuiteCore
import SuiteUI
import SwiftUI
import UnequalRules

/// Onde ficam as casas. Os sinais moram nos vãos entre elas.
struct UnequalLayout {
    let side: Int
    let cell: CGFloat
    let gap: CGFloat

    init(side: Int, fitting size: CGSize, maximumCell: CGFloat = GridMetrics.largestCell) {
        self.side = side
        // O vão mede 36 centésimos de casa.
        cell = max(1, min(maximumCell, min(size.width, size.height) / (CGFloat(side) * 1.36 - 0.36)).rounded(.down))
        gap = (cell * 0.36).rounded(.down)
    }

    var length: CGFloat { cell * CGFloat(side) + gap * CGFloat(side - 1) }

    func rect(_ index: Int) -> CGRect {
        CGRect(x: CGFloat(index % side) * (cell + gap), y: CGFloat(index / side) * (cell + gap), width: cell, height: cell)
    }

    /// O meio do vão entre as duas casas.
    func center(ofSign index: Int) -> CGPoint {
        let (first, second) = UnequalBoard.cells(ofSign: index, side: side)
        let (a, b) = (rect(first), rect(second))
        return CGPoint(x: (a.midX + b.midX) / 2, y: (a.midY + b.midY) / 2)
    }

    /// A casa sob o ponto; o vão conta para a mais próxima.
    func cell(at point: CGPoint) -> Int? {
        guard CGRect(x: 0, y: 0, width: length, height: length).contains(point) else { return nil }
        let row = Int((point.y + gap / 2) / (cell + gap)), column = Int((point.x + gap / 2) / (cell + gap))
        return min(side - 1, row) * side + min(side - 1, column)
    }
}

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct UnequalPainter {
    let state: UnequalState
    let layout: UnequalLayout
    var selected: Int?
    var hint: LatinHint?

    private static let written = Color(light: 0x1F5F9E, dark: 0xA9D2FA)

    private var side: Int { state.board.side }
    private var cell: CGFloat { layout.cell }

    private func square(_ index: Int, inset: CGFloat = 0) -> Path {
        Path(roundedRect: layout.rect(index).insetBy(dx: inset, dy: inset), cornerRadius: cell * 0.16)
    }

    func draw(_ context: inout GraphicsContext) {
        let conflicts = state.entries.conflicts
        let peers = selected.map { $0 < side * side ? Set(LatinPuzzle.peers(of: $0, side: side)) : [] } ?? []
        for index in state.entries.values.indices {
            // As casas impressas têm o fundo um pouco mais escuro.
            context.fill(square(index), with: .color(Theme.cell))
            if state.board.givens[index] != 0 { context.fill(square(index), with: .color(Theme.ink.opacity(0.08))) }
            if selected == index {
                context.fill(square(index), with: .color(Theme.selection.opacity(0.28)))
            } else if peers.contains(index) {
                context.fill(square(index), with: .color(Theme.selection.opacity(0.09)))
            }
            if hint?.evidence.contains(index) == true { context.fill(square(index), with: .color(Theme.glow.opacity(0.75))) }
            context.stroke(square(index, inset: 0.75), with: .color(Theme.ink.opacity(0.4)), lineWidth: 1.5)
            if state.entries.values[index] != 0 {
                number(&context, index, isConflicting: conflicts.contains(index))
            } else {
                notes(&context, index)
            }
        }
        marks(&context)
        for index in state.board.signs.indices { sign(&context, index) }
    }

    private func number(_ context: inout GraphicsContext, _ index: Int, isConflicting: Bool) {
        let frame = layout.rect(index)
        let isGiven = state.board.givens[index] != 0
        context.draw(
            Text(verbatim: "\(state.entries.values[index])")
                .font(.system(size: cell * 0.54, weight: isGiven ? .bold : .medium, design: .rounded))
                .foregroundStyle(isConflicting ? Theme.error : isGiven ? Theme.ink : Self.written),
            at: CGPoint(x: frame.midX, y: frame.midY))
        if isConflicting {
            let bar = CGRect(x: frame.midX - cell * 0.18, y: frame.maxY - cell * 0.17, width: cell * 0.36, height: max(2, cell * 0.05))
            context.fill(Path(roundedRect: bar, cornerRadius: bar.height / 2), with: .color(Theme.error))
        }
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
        let width = max(2, cell * 0.05)
        if let hint {
            for index in hint.targets { context.stroke(square(index, inset: 1), with: .color(Theme.selection), lineWidth: width) }
            for index in hint.evidence where !hint.targets.contains(index) {
                context.stroke(square(index, inset: 1), with: .color(Theme.selection),
                               style: StrokeStyle(lineWidth: max(1.5, cell * 0.035), dash: [cell * 0.12, cell * 0.1]))
            }
        } else if let selected, selected < side * side {
            context.stroke(square(selected, inset: 1), with: .color(Theme.selection), lineWidth: width)
        }
    }

    /// Mais claro quando está certo; em vermelho e cortado quando está errado.
    private func sign(_ context: inout GraphicsContext, _ index: Int) {
        guard let sign = state.board.signs[index], let status = state.status(ofSign: index) else { return }
        let center = layout.center(ofSign: index)
        let (first, second) = state.board.cells(ofSign: index)
        if hint?.clues.contains(index) == true {
            let radius = layout.gap * 0.62
            let disc = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            context.fill(disc, with: .color(Theme.glow))
            context.stroke(disc, with: .color(Theme.selection), lineWidth: max(1.5, cell * 0.04))
        }
        // Um bico para a direita, girado: ele aponta para o número menor.
        let isAcross = second == first + 1
        let angle: Angle = switch (isAcross, sign) {
        case (true, .less): .degrees(180)
        case (true, .greater): .zero
        case (false, .less): .degrees(-90)
        case (false, .greater): .degrees(90)
        }
        let depth = layout.gap * 0.24, half = layout.gap * 0.42
        var beak = Path()
        beak.addLines([CGPoint(x: -depth, y: -half), CGPoint(x: depth, y: 0), CGPoint(x: -depth, y: half)])
        var place = context
        place.translateBy(x: center.x, y: center.y)
        place.rotate(by: angle)
        let color = switch status {
        case .open: Theme.ink
        case .satisfied: Theme.faintInk
        case .wrong: Theme.error
        }
        let width = max(2, cell * 0.055)
        place.stroke(beak, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        if status == .wrong {
            var slash = Path()
            slash.addLines([CGPoint(x: -half * 0.75, y: half * 1.3), CGPoint(x: half * 0.75, y: -half * 1.3)])
            place.stroke(slash, with: .color(color), style: StrokeStyle(lineWidth: max(1.5, cell * 0.035), lineCap: .round))
        }
    }
}

/// Um 4 × 4 pela metade.
struct UnequalArtwork: View {
    private static let state: UnequalState = {
        let board = UnequalBoard(rows: [
            ".>. .<.",
            "^      ",
            ". 4 .>.",
            "      ^",
            ".>. .>.",
            "  v ^  ",
            ".<.<. .",
        ])!
        return UnequalState(board: board, values: [
            2, 1, 0, 4,
            3, 4, 2, 1,
            4, 0, 3, 2,
            1, 2, 4, 3,
        ])!
    }()

    var body: some View {
        GeometryReader { proxy in
            let layout = UnequalLayout(side: 4, fitting: CGSize(width: proxy.size.width * 0.84, height: proxy.size.height * 0.84))
            Canvas { context, _ in UnequalPainter(state: Self.state, layout: layout).draw(&context) }
                .frame(width: layout.length, height: layout.length)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
