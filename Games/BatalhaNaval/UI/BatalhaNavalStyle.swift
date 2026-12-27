import BatalhaNavalRules
import SuiteCore
import SuiteUI
import SwiftUI

enum BatalhaNavalStyle {
    static let side = BatalhaNavalRules.side
    static let water = Color(light: 0xBEDCEB, dark: 0x1D3A4D)
    static let line = Color(light: 0x8DB5CB, dark: 0x35586E)
    static let hull = Color(light: 0x5B6875, dark: 0x9BA9B6)
    static let hullEdge = Color(light: 0x333D47, dark: 0xD5DEE6)
    static let porthole = Color(light: 0xAEBAC5, dark: 0x57636F)
    static let wreck = Color(light: 0x6E3A36, dark: 0x8A4640)
    static let wreckEdge = Color(light: 0x3F1C1A, dark: 0xF0A39B)
    static let miss = Color(light: 0x24546F, dark: 0xD3E8F4)
    static let hit = Color(light: 0xC8362B, dark: 0xE5554A)
    static let spark = Color(light: 0xFFB43C, dark: 0xFFC257)

    /// "B4": letra da coluna e número da linha.
    static func name(_ point: GridPoint) -> String { letter(point.column) + "\(point.row + 1)" }
    static func letter(_ column: Int) -> String { String(UnicodeScalar(UInt8(65 + column))) }

    static func rect(_ point: GridPoint, _ cell: CGFloat) -> CGRect {
        CGRect(x: CGFloat(point.column) * cell, y: CGFloat(point.row) * cell, width: cell, height: cell)
    }

    static func rect(_ ship: Ship, _ cell: CGFloat) -> CGRect {
        rect(ship.bow, cell).union(rect(ship.points.last!, cell))
    }

    // MARK: Desenho

    static func drawWater(_ context: inout GraphicsContext, _ cell: CGFloat) {
        let length = cell * CGFloat(side)
        context.fill(Path(CGRect(x: 0, y: 0, width: length, height: length)), with: .color(water))
        var lines = Path()
        for index in 0...side {
            let offset = CGFloat(index) * cell
            lines.move(to: CGPoint(x: offset, y: 0))
            lines.addLine(to: CGPoint(x: offset, y: length))
            lines.move(to: CGPoint(x: 0, y: offset))
            lines.addLine(to: CGPoint(x: length, y: offset))
        }
        context.stroke(lines, with: .color(line), lineWidth: 1)
    }

    /// Casco com a proa em ponta, à esquerda ou em cima. Um bote é redondo.
    static func hullPath(_ frame: CGRect, horizontal: Bool) -> Path {
        let cell = min(frame.width, frame.height)
        let box = frame.insetBy(dx: cell * 0.1, dy: cell * 0.1)
        let length = max(box.width, box.height), beam = min(box.width, box.height)
        if length <= beam * 1.01 { return Path(ellipseIn: box) }
        // Desenhado deitado e, se preciso, virado.
        var path = Path()
        let nose = beam * 0.75, round = beam * 0.3
        path.move(to: CGPoint(x: 0, y: beam / 2))
        path.addQuadCurve(to: CGPoint(x: nose, y: 0), control: CGPoint(x: nose * 0.25, y: 0))
        path.addLine(to: CGPoint(x: length - round, y: 0))
        path.addQuadCurve(to: CGPoint(x: length, y: round), control: CGPoint(x: length, y: 0))
        path.addLine(to: CGPoint(x: length, y: beam - round))
        path.addQuadCurve(to: CGPoint(x: length - round, y: beam), control: CGPoint(x: length, y: beam))
        path.addLine(to: CGPoint(x: nose, y: beam))
        path.addQuadCurve(to: CGPoint(x: 0, y: beam / 2), control: CGPoint(x: nose * 0.25, y: beam))
        path.closeSubpath()
        let turn = horizontal ? CGAffineTransform.identity : CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
        return path.applying(turn).offsetBy(dx: box.minX, dy: box.minY)
    }

    static func drawShip(_ context: inout GraphicsContext, _ ship: Ship, _ cell: CGFloat, sunk: Bool = false) {
        let path = hullPath(rect(ship, cell), horizontal: ship.isHorizontal)
        context.fill(path, with: .color(sunk ? wreck : hull))
        context.stroke(path, with: .color(sunk ? wreckEdge : hullEdge), lineWidth: max(1, cell * (sunk ? 0.08 : 0.05)))
        guard !sunk else { return }
        for point in ship.points {
            context.fill(Path(ellipseIn: rect(point, cell).insetBy(dx: cell * 0.39, dy: cell * 0.39)),
                         with: .color(porthole))
        }
    }

    /// Navio do adversário que sobrou, mostrado no fim: só o contorno, tracejado.
    static func drawSurvivor(_ context: inout GraphicsContext, _ ship: Ship, _ cell: CGFloat) {
        let path = hullPath(rect(ship, cell), horizontal: ship.isHorizontal)
        context.fill(path, with: .color(hull.opacity(0.35)))
        context.stroke(path, with: .color(hullEdge),
                       style: StrokeStyle(lineWidth: max(1.5, cell * 0.08), dash: [cell * 0.2, cell * 0.12]))
    }

    static func drawMiss(_ context: inout GraphicsContext, _ point: GridPoint, _ cell: CGFloat) {
        let inset = cell * 0.37
        context.fill(Path(ellipseIn: rect(point, cell).insetBy(dx: inset, dy: inset)), with: .color(miss))
    }

    /// Água certa em volta de um afundado: um ponto bem mais fraco que o do tiro na água.
    static func drawWake(_ context: inout GraphicsContext, _ point: GridPoint, _ cell: CGFloat) {
        let inset = cell * 0.42
        context.fill(Path(ellipseIn: rect(point, cell).insetBy(dx: inset, dy: inset)), with: .color(miss.opacity(0.35)))
    }

    /// Marca pessoal de "água aqui": uma onda.
    static func drawNote(_ context: inout GraphicsContext, _ point: GridPoint, _ cell: CGFloat) {
        let box = rect(point, cell).insetBy(dx: cell * 0.2, dy: cell * 0.2)
        var wave = Path()
        for offset in [-0.16, 0.16] {
            let y = box.midY + box.height * offset
            wave.move(to: CGPoint(x: box.minX, y: y))
            wave.addCurve(to: CGPoint(x: box.maxX, y: y),
                          control1: CGPoint(x: box.minX + box.width * 0.35, y: y - box.height * 0.4),
                          control2: CGPoint(x: box.minX + box.width * 0.65, y: y + box.height * 0.4))
        }
        context.stroke(wave, with: .color(miss.opacity(0.85)),
                       style: StrokeStyle(lineWidth: max(1, cell * 0.07), lineCap: .round))
    }

    /// Acerto: quadrado vermelho com um X. Sobre um navio afundado, só o X sobre o casco.
    static func drawHit(_ context: inout GraphicsContext, _ point: GridPoint, _ cell: CGFloat, sunk: Bool = false) {
        let box = rect(point, cell)
        if !sunk {
            context.fill(Path(roundedRect: box.insetBy(dx: cell * 0.14, dy: cell * 0.14), cornerRadius: cell * 0.18),
                         with: .color(hit))
        }
        let inner = box.insetBy(dx: cell * 0.3, dy: cell * 0.3)
        var cross = Path()
        cross.move(to: CGPoint(x: inner.minX, y: inner.minY))
        cross.addLine(to: CGPoint(x: inner.maxX, y: inner.maxY))
        cross.move(to: CGPoint(x: inner.maxX, y: inner.minY))
        cross.addLine(to: CGPoint(x: inner.minX, y: inner.maxY))
        context.stroke(cross, with: .color(.white), style: StrokeStyle(lineWidth: max(1.5, cell * 0.1), lineCap: .round))
    }

    static func drawLastShot(_ context: inout GraphicsContext, _ point: GridPoint, _ cell: CGFloat) {
        context.stroke(Path(roundedRect: rect(point, cell).insetBy(dx: 1.5, dy: 1.5), cornerRadius: cell * 0.14),
                       with: .color(spark), lineWidth: max(2, cell * 0.08))
    }
}

/// O mar com as letras em cima e os números à esquerda.
struct BatalhaNavalSeaFrame<Content: View>: View {
    static var margin: CGFloat { 16 }
    let cell: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        let length = cell * CGFloat(BatalhaNavalStyle.side)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<BatalhaNavalStyle.side, id: \.self) {
                    Text(BatalhaNavalStyle.letter($0)).frame(width: cell, height: Self.margin)
                }
            }
            .padding(.leading, Self.margin)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    ForEach(1...BatalhaNavalStyle.side, id: \.self) {
                        Text("\($0)").frame(width: Self.margin, height: cell)
                    }
                }
                content.frame(width: length, height: length)
            }
        }
        .font(.system(size: cell < 24 ? 9 : 11, weight: .semibold, design: .rounded))
        .foregroundStyle(Theme.quietInk)
    }
}

/// Respingo ou clarão sobre a casa do tiro. Só aparece em tiro novo e some sozinho.
struct BatalhaNavalShotLayer: View {
    let shots: [GridPoint]
    let isHit: Bool
    let cell: CGFloat
    @State private var effect: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let length = cell * CGFloat(BatalhaNavalStyle.side)
        ZStack {
            if effect == shots.count, let point = shots.last {
                let box = BatalhaNavalStyle.rect(point, cell)
                Burst(isHit: isHit)
                    .frame(width: cell, height: cell)
                    .position(x: box.midX, y: box.midY)
                    .id(effect)
            }
        }
        .frame(width: length, height: length)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: shots.count) { old, new in effect = new > old && !reduceMotion ? new : nil }
    }

    private struct Burst: View {
        let isHit: Bool
        @State private var isDone = false

        var body: some View {
            ZStack {
                Circle().strokeBorder(isHit ? BatalhaNavalStyle.spark : BatalhaNavalStyle.miss, lineWidth: 3)
                    .scaleEffect(isDone ? 2.2 : 0.3)
                if isHit {
                    Circle().fill(BatalhaNavalStyle.spark.opacity(0.7)).scaleEffect(isDone ? 1.5 : 0.4)
                }
            }
            .opacity(isDone ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 0.55)) { isDone = true } }
        }
    }
}

struct BatalhaNavalArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(BatalhaNavalStyle.water))
            let cell = size.height / 5.6
            var lines = Path()
            for x in stride(from: cell * 0.3, to: size.width, by: cell) {
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: cell * 0.3, to: size.height, by: cell) {
                lines.move(to: CGPoint(x: 0, y: y))
                lines.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(lines, with: .color(BatalhaNavalStyle.line), lineWidth: 1.2)
            context.translateBy(x: size.width / 2 - cell * 3.2, y: cell * 0.3)
            // Colunas além do cartão ficam de fora; o desenho ocupa o meio.
            let ship = Ship(bow: GridPoint(1, 0), length: 4, isHorizontal: true)
            BatalhaNavalStyle.drawShip(&context, ship, cell)
            let wreck = Ship(bow: GridPoint(1, 5), length: 3, isHorizontal: false)
            BatalhaNavalStyle.drawShip(&context, wreck, cell, sunk: true)
            for point in wreck.points { BatalhaNavalStyle.drawHit(&context, point, cell, sunk: true) }
            BatalhaNavalStyle.drawShip(&context, Ship(bow: GridPoint(3, 2), length: 2, isHorizontal: true), cell)
            BatalhaNavalStyle.drawHit(&context, GridPoint(3, 3), cell)
            for point in [GridPoint(0, 3), GridPoint(2, 6), GridPoint(3, 0), GridPoint(2, 1)] {
                BatalhaNavalStyle.drawMiss(&context, point, cell)
            }
        }
    }
}
