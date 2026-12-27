import Foundation
import PortDraw

/// Os ícones da suíte, pelos nomes que os jogos usam no Mac, em uma grade de 24 por 24 pontos. As figuras vêm da
/// fonte de emoji que todo Windows tem, em uma cor só; o resto é desenhado. Um nome desconhecido vira um quadrado
/// vazado, que se nota nas telas de prova.
enum Symbols {
    private static let grid: CGFloat = 24

    static func size(of run: TextRun) -> CGSize { CGSize(width: run.size * 1.25, height: run.size * 1.25) }

    static func commands(for run: TextRun, paint: Paint, in box: CGRect) -> [DrawCommand] {
        let side = min(box.width, box.height)
        var state = DrawState()
        state.transform = CGAffineTransform(translationX: box.midX - side / 2, y: box.midY - side / 2)
            .scaledBy(x: side / grid, y: side / grid)
        var commands: [DrawCommand] = []
        draw(run.string, paint, state, isBold: run.weight >= 600, into: &commands)
        return commands
    }

    /// Desenha um ícone na grade já posta em `state`.
    private static func draw(
        _ name: String, _ paint: Paint, _ state: DrawState, isBold: Bool, into commands: inout [DrawCommand]
    ) {
        func fill(_ path: Path, _ paint: Paint) { commands.append(DrawCommand(.fill(path, paint, isEvenOdd: true), state)) }
        func stroke(_ path: Path, _ paint: Paint) {
            let style = StrokeStyle(lineWidth: isBold ? 2.6 : 2, lineCap: .round, lineJoin: .round)
            commands.append(DrawCommand(.stroke(path, paint, style), state))
        }
        func write(_ run: TextRun, _ paint: Paint) {
            let size = DrawingSystem.measurer.size(of: run, width: .infinity)
            let box = CGRect(x: 12 - size.width / 2, y: 12 - size.height / 2, width: size.width, height: size.height)
            commands.append(DrawCommand(.text(run, paint, box: box), state))
        }
        let white = Paint.solid(RGBA(red: 1, green: 1, blue: 1, alpha: 1))
        /// Outro ícone, menor, no meio deste.
        func inner(_ name: String, _ paint: Paint, scale: CGFloat = 0.62, y: CGFloat = 12) {
            var small = state
            small.transform = state.transform.translatedBy(x: 12, y: y).scaledBy(x: scale, y: scale).translatedBy(x: -12, y: -12)
            draw(name, paint, small, isBold: true, into: &commands)
        }

        if let shape = SymbolShapes.all[name] {
            if let path = shape.filled { fill(path, paint) }
            if let path = shape.lines { stroke(path, paint) }
        } else if let glyph = SymbolShapes.pictures[name] {
            write(TextRun(string: glyph, size: 17, design: .pictures), paint)
        } else if let number = name.split(separator: ".").first, Int(number) != nil {
            fill(SymbolShapes.path("O12 12 10.5"), paint)
            write(TextRun(string: String(number), size: 11, weight: 700), white)
        } else if name.hasSuffix(".circle.fill") {
            fill(SymbolShapes.path("O12 12 10.5"), paint)
            inner(String(name.dropLast(12)), white)
        } else if name.hasSuffix(".square.fill") {
            fill(SymbolShapes.path("R2 2 20 20 4"), paint)
            inner(String(name.dropLast(12)), white)
        } else if name.hasSuffix(".circle") {
            stroke(SymbolShapes.path("O12 12 10"), paint)
            inner(String(name.dropLast(7)), paint)
        } else if name.hasSuffix(".slash.fill") {
            draw(String(name.dropLast(11)) + ".slash", paint, state, isBold: isBold, into: &commands)
        } else if name.hasSuffix(".slash") {
            let base = String(name.dropLast(6))
            draw(SymbolShapes.has(base) ? base : base + ".fill", paint, state, isBold: isBold, into: &commands)
            stroke(SymbolShapes.path("M3 3L21 21"), paint)
        } else if name.hasSuffix(".fill"), SymbolShapes.has(String(name.dropLast(5))) {
            draw(String(name.dropLast(5)), paint, state, isBold: isBold, into: &commands)
        } else if SymbolShapes.has(name + ".fill") {
            draw(name + ".fill", paint, state, isBold: isBold, into: &commands)
        } else {
            stroke(SymbolShapes.path("R5 5 14 14 2"), paint)
        }
    }
}
