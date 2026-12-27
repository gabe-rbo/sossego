import Foundation
import PortDraw

/// Os ícones da suíte, desenhados em uma grade de 24 por 24 pontos. Um nome ainda sem desenho vira um quadrado
/// vazado, que se nota nas telas de prova.
enum Symbols {
    private static let grid: CGFloat = 24

    static func size(of run: TextRun) -> CGSize { CGSize(width: run.size * 1.25, height: run.size * 1.25) }

    static func commands(for run: TextRun, paint: Paint, in box: CGRect) -> [DrawCommand] {
        let side = min(box.width, box.height)
        var state = DrawState()
        state.transform = CGAffineTransform(translationX: box.midX - side / 2, y: box.midY - side / 2)
            .scaledBy(x: side / grid, y: side / grid)
        let style = StrokeStyle(lineWidth: run.weight >= 600 ? 2.6 : 2, lineCap: .round, lineJoin: .round)
        let shape = shapes[run.string] ?? missing
        return [
            shape.filled.isEmpty ? nil : DrawCommand(.fill(shape.filled, paint, isEvenOdd: true), state),
            shape.lines.isEmpty ? nil : DrawCommand(.stroke(shape.lines, paint, style), state),
        ].compactMap { $0 }
    }

    private struct Shape {
        var filled = Path()
        var lines = Path()
    }

    private static let missing = Shape(lines: Path(roundedRect: CGRect(x: 5, y: 5, width: 14, height: 14), cornerRadius: 2))

    private static func lines(_ strokes: [(CGFloat, CGFloat)]...) -> Shape {
        Shape(lines: Path { path in
            for stroke in strokes { path.addLines(stroke.map { CGPoint(x: $0.0, y: $0.1) }) }
        })
    }

    nonisolated(unsafe) private static let shapes: [String: Shape] = [
        "plus": lines([(12, 5), (12, 19)], [(5, 12), (19, 12)]),
        "xmark": lines([(6, 6), (18, 18)], [(18, 6), (6, 18)]),
        "checkmark": lines([(5, 13), (10, 18), (19, 7)]),
        "chevron.left": lines([(15, 5), (8, 12), (15, 19)]),
        "chevron.right": lines([(9, 5), (16, 12), (9, 19)]),
        "arrow.uturn.backward": Shape(lines: Path { path in
            path.addLines([CGPoint(x: 8, y: 4), CGPoint(x: 4, y: 8), CGPoint(x: 8, y: 12)])
            path.move(to: CGPoint(x: 4, y: 8))
            path.addLine(to: CGPoint(x: 14, y: 8))
            path.addCurve(to: CGPoint(x: 14, y: 19), control1: CGPoint(x: 21.3, y: 8), control2: CGPoint(x: 21.3, y: 19))
            path.addLine(to: CGPoint(x: 9, y: 19))
        }),
        "arrow.uturn.forward": Shape(lines: Path { path in
            path.addLines([CGPoint(x: 16, y: 4), CGPoint(x: 20, y: 8), CGPoint(x: 16, y: 12)])
            path.move(to: CGPoint(x: 20, y: 8))
            path.addLine(to: CGPoint(x: 10, y: 8))
            path.addCurve(to: CGPoint(x: 10, y: 19), control1: CGPoint(x: 2.7, y: 8), control2: CGPoint(x: 2.7, y: 19))
            path.addLine(to: CGPoint(x: 15, y: 19))
        }),
        "questionmark": Shape(lines: Path { path in
            path.move(to: CGPoint(x: 8, y: 9))
            path.addCurve(to: CGPoint(x: 12, y: 14.5), control1: CGPoint(x: 8, y: 2.5), control2: CGPoint(x: 20, y: 5))
            path.move(to: CGPoint(x: 12, y: 19))
            path.addLine(to: CGPoint(x: 12, y: 19.1))
        }),
        "lightbulb": Shape(lines: Path { path in
            path.move(to: CGPoint(x: 9.5, y: 17))
            path.addCurve(to: CGPoint(x: 12, y: 3), control1: CGPoint(x: 9.5, y: 13), control2: CGPoint(x: 1, y: 3))
            path.addCurve(to: CGPoint(x: 14.5, y: 17), control1: CGPoint(x: 23, y: 3), control2: CGPoint(x: 14.5, y: 13))
            path.closeSubpath()
            path.addLines([CGPoint(x: 10, y: 20.5), CGPoint(x: 14, y: 20.5)])
        }),
    ]
}
