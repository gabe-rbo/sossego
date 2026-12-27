import SignpostRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct SignpostPainter {
    let state: SignpostState
    let analysis: SignpostAnalysis
    var hint: SignpostHint?
    /// A casa de onde sai a próxima ligação. Os destinos possíveis ficam marcados.
    var source: Int?
    /// A ligação que o arrasto vai fazer.
    var preview: (from: Int, to: Int)?

    /// Tons dos trechos já ligados. O número, e não a cor, diz a ordem.
    private static let grounds = [
        Color(light: 0xD5E7CB, dark: 0x3B4D38), Color(light: 0xF1E3BF, dark: 0x514629), Color(light: 0xCFE2EC, dark: 0x30465A),
        Color(light: 0xEED6CC, dark: 0x54403A), Color(light: 0xDDD6EC, dark: 0x433D58), Color(light: 0xCDE6E0, dark: 0x2E4C49),
    ]
    private static let derived = Color(light: 0x2C6AA3, dark: 0x8EC3F2)

    /// a, b, c… e, depois do z, a2, b2…
    static func letter(_ chain: Int) -> String {
        let letter = String(UnicodeScalar(UInt8(97 + chain % 26)))
        return chain < 26 ? letter : "\(letter)\(chain / 26 + 1)"
    }

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let board = state.board
        let side = metrics.cell
        func center(_ cell: Int) -> CGPoint { metrics.center(board.size.point(cell)) }
        func tile(_ cell: Int) -> Path {
            Path(roundedRect: metrics.rect(board.size.point(cell)).insetBy(dx: side * 0.035, dy: side * 0.035), cornerRadius: side * 0.16)
        }
        let targets = Set(source.map { source in board.targets(of: source).filter { state.canLink(source, $0) } } ?? [])

        for cell in 0..<board.count {
            let chain = state.chain(of: cell)
            // A cor sai da última casa do trecho, para não mudar quando ele cresce para trás.
            let last = board.size.point(chain.last!)
            let color = if analysis.isSolved {
                // Pronta a fila, a cor caminha do 1 ao último.
                Self.grounds[1].mix(with: Self.grounds[2], by: Double(chain.firstIndex(of: cell)!) / Double(board.count - 1))
            } else {
                chain.count > 1 && !analysis.conflicts.contains(cell) ? Self.grounds[(last.row * 2 + last.column) % Self.grounds.count] : Theme.cell
            }
            context.fill(tile(cell), with: .color(color))
            if analysis.conflicts.contains(cell) { context.fill(tile(cell), with: .color(Theme.error.opacity(0.16))) }
            if targets.contains(cell) { context.fill(tile(cell), with: .color(Theme.selection.opacity(0.16))) }
            // O fundo cheio separa a casa escolhida, e as da dica, do cursor do teclado, que é só um contorno.
            if cell == source || (preview == nil && (cell == hint?.from || cell == hint?.to)) {
                context.fill(tile(cell), with: .color((hint?.reason == .mistake && cell != source ? Theme.error : Theme.selection).opacity(0.36)))
            }
            context.stroke(tile(cell), with: .color(Theme.line), lineWidth: 1)
        }

        for cell in 0..<board.count {
            let rect = metrics.rect(board.size.point(cell))
            label(cell, rect, &context)
            let spot = CGPoint(x: rect.minX + side * 0.69, y: rect.minY + side * 0.69)
            if let arrow = board.arrows[cell] {
                let isLinked = state.next[cell] != nil
                self.arrow(arrow, at: spot, side * 0.4, color: isLinked ? Theme.faintInk.opacity(0.6) : Theme.ink, &context)
            } else {
                star(at: CGPoint(x: rect.minX + side * 0.74, y: rect.minY + side * 0.74), side * 0.17, &context)
            }
            // Ainda falta saber quem vem antes.
            if state.previous(of: cell) == nil, board.numbers[cell] != 1 {
                let radius = max(1.5, side * 0.045)
                let dot = CGRect(x: rect.minX + side * 0.2 - radius, y: rect.minY + side * 0.8 - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: dot), with: .color(Theme.faintInk))
            }
        }

        let thick = max(2, side * 0.05)
        for cell in targets {
            context.stroke(tile(cell), with: .color(Theme.selection.opacity(0.6)), lineWidth: max(1.5, side * 0.025))
        }
        if let source { context.stroke(tile(source), with: .color(Theme.selection), lineWidth: thick) }
        if let preview {
            context.stroke(tile(preview.from), with: .color(Theme.selection), lineWidth: thick)
            context.stroke(tile(preview.to), with: .color(Theme.selection), lineWidth: thick)
            connection(center(preview.from), center(preview.to), side, color: Theme.selection, &context)
        } else if let hint {
            for cell in hint.rejected {
                context.stroke(
                    tile(cell), with: .color(Theme.faintInk),
                    style: StrokeStyle(lineWidth: thick * 0.8, lineCap: .round, dash: [side * 0.07, side * 0.1]))
            }
            let color = hint.reason == .mistake ? Theme.error : Theme.selection
            context.stroke(tile(hint.from), with: .color(color), lineWidth: thick)
            context.stroke(tile(hint.to), with: .color(color), lineWidth: thick)
            connection(center(hint.from), center(hint.to), side, color: color, &context)
        }
    }

    // MARK: Partes

    private func label(_ cell: Int, _ rect: CGRect, _ context: inout GraphicsContext) {
        let side = rect.width
        let isPrinted = state.board.numbers[cell] != nil
        let isWrong = analysis.conflicts.contains(cell)
        let text: String, size: CGFloat
        switch analysis.labels[cell] {
        case .number(let number): (text, size) = ("\(number)", 0.4)
        case .step(let chain, let place): (text, size) = (Self.letter(chain) + (place == 1 ? "" : "+\(place - 1)"), 0.29)
        case .blank: return
        }
        let color = isWrong ? Theme.error : isPrinted ? Theme.ink : Self.derived
        // O sublinhado avisa do conflito sem depender da cor.
        let label = Text(verbatim: text).font(.system(size: side * size, weight: isPrinted ? .bold : .medium, design: .rounded))
            .underline(isWrong).foregroundStyle(color)
        let resolved = context.resolve(label)
        let measured = resolved.measure(in: CGSize(width: side * 2, height: side))
        // Encostado à esquerda, com a mesma folga dos dois lados do canto.
        let origin = CGPoint(x: rect.minX + side * 0.13, y: rect.minY + side * 0.31 - measured.height / 2)
        context.draw(resolved, at: origin, anchor: .topLeading)
    }

    private func arrow(_ arrow: SignpostArrow, at center: CGPoint, _ length: CGFloat, color: Color, _ context: inout GraphicsContext) {
        var turned = context
        turned.translateBy(x: center.x, y: center.y)
        turned.rotate(by: .degrees(Double(arrow.rawValue) * 45))
        let half = length / 2
        var path = Path()
        path.move(to: CGPoint(x: 0, y: half))
        path.addLine(to: CGPoint(x: 0, y: -half * 0.85))
        path.move(to: CGPoint(x: -half * 0.6, y: -half * 0.25))
        path.addLine(to: CGPoint(x: 0, y: -half * 0.85))
        path.addLine(to: CGPoint(x: half * 0.6, y: -half * 0.25))
        turned.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: max(1.5, length * 0.17), lineCap: .round, lineJoin: .round))
    }

    private func star(at center: CGPoint, _ radius: CGFloat, _ context: inout GraphicsContext) {
        var path = Path()
        path.addLines((0..<10).map { point in
            let angle = Double(point) * .pi / 5 - .pi / 2
            let reach = point % 2 == 0 ? radius : radius * 0.46
            return CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach)
        })
        path.closeSubpath()
        context.fill(path, with: .color(Color(light: 0xD79A1E, dark: 0xF0BE55)))
        context.stroke(path, with: .color(Color(light: 0xD79A1E, dark: 0xF0BE55)), style: StrokeStyle(lineWidth: radius * 0.2, lineJoin: .round))
    }

    /// Uma linha com ponta, de perto do meio de uma casa a perto do meio da outra.
    private func connection(_ start: CGPoint, _ end: CGPoint, _ side: CGFloat, color: Color, _ context: inout GraphicsContext) {
        let length = hypot(end.x - start.x, end.y - start.y)
        let (dx, dy) = ((end.x - start.x) / length, (end.y - start.y) / length)
        let head = side * 0.16
        let tip = CGPoint(x: end.x - dx * side * 0.1, y: end.y - dy * side * 0.1)
        var path = Path()
        path.move(to: CGPoint(x: start.x + dx * side * 0.1, y: start.y + dy * side * 0.1))
        path.addLine(to: tip)
        path.move(to: CGPoint(x: tip.x - (dx + dy) * head, y: tip.y - (dy - dx) * head))
        path.addLine(to: tip)
        path.addLine(to: CGPoint(x: tip.x - (dx - dy) * head, y: tip.y - (dy + dx) * head))
        context.stroke(path, with: .color(color.opacity(0.75)), style: StrokeStyle(lineWidth: max(2, side * 0.06), lineCap: .round, lineJoin: .round))
    }
}

/// Uma fila pela metade, com um trecho ainda sem número.
struct SignpostArtwork: View {
    private static let state: SignpostState = {
        let board = SignpostBoard(
            arrows: ["2556", "2440", "4664", "211*"],
            numbers: [1, 0, 0, 0, 0, 0, 9, 0, 0, 0, 0, 0, 0, 0, 0, 16])!
        var next: [Int?] = Array(repeating: nil, count: 16)
        for (from, to) in [(0, 2), (2, 5), (5, 13), (13, 7), (6, 10), (10, 9), (9, 8), (12, 14)] { next[from] = to }
        return SignpostState(board: board, next: next)!
    }()
    private static let analysis = SignpostAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.86, height: proxy.size.height * 0.86),
                maximumCell: 80)
            let painter = SignpostPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
