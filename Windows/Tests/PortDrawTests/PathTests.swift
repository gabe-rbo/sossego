import Foundation
import PortDraw
import Testing

private func near(_ a: CGPoint, _ b: CGPoint, _ limit: CGFloat = 0.02) -> Bool { hypot(a.x - b.x, a.y - b.y) < limit }

@Test func arcsPassThroughTheirAngles() {
    var path = Path()
    path.addArc(center: CGPoint(x: 10, y: 20), radius: 8, startRadians: 0, endRadians: .pi / 2, clockwise: false)
    #expect(near(path.currentPoint!, CGPoint(x: 10, y: 28)))
    let box = path.boundingRect
    #expect(abs(box.minX - 10) < 0.02 && abs(box.maxX - 18) < 0.02 && abs(box.minY - 20) < 0.02)
}

@Test func closingReturnsToTheStart() {
    var path = Path()
    path.move(to: CGPoint(x: 1, y: 2))
    path.addLine(to: CGPoint(x: 5, y: 2))
    path.closeSubpath()
    #expect(path.currentPoint == CGPoint(x: 1, y: 2))
}

@Test func strokedPathContainsOnlyTheLine() {
    let line = Path { $0.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0)]) }.strokedPath(StrokeStyle(lineWidth: 4))
    #expect(line.contains(CGPoint(x: 5, y: 1.9)))
    #expect(!line.contains(CGPoint(x: 5, y: 2.1)))
}

#if canImport(CoreGraphics)
import CoreGraphics

/// O CoreGraphics é o juiz: as duas formas são feitas dos mesmos números sorteados.
struct AgainstCoreGraphics {
    private func check(_ ours: Path, _ theirs: CGPath, _ random: inout SystemRandomNumberGenerator, _ name: String) {
        let (a, b) = (ours.boundingRect, theirs.boundingBoxOfPath)
        #expect(abs(a.minX - b.minX) < 0.1 && abs(a.minY - b.minY) < 0.1 && abs(a.maxX - b.maxX) < 0.1
            && abs(a.maxY - b.maxY) < 0.1, "\(name): \(a) e \(b)")
        var misses = 0
        // As curvas são aproximadas por retas, então um ponto a menos de meio ponto da borda pode divergir.
        let edge = ours.strokedPath(StrokeStyle(lineWidth: 1))
        for _ in 0..<60 {
            let p = CGPoint(x: .random(in: b.minX - 5...b.maxX + 5, using: &random),
                            y: .random(in: b.minY - 5...b.maxY + 5, using: &random))
            if edge.contains(p) { continue }
            for even in [false, true] where ours.contains(p, eoFill: even) != theirs.contains(p, using: even ? .evenOdd : .winding) {
                misses += 1
            }
        }
        #expect(misses == 0, "\(name): \(misses) pontos diferentes")
    }

    /// Dividido em partes, que rodam ao mesmo tempo.
    @Test(arguments: 0..<8) func shapesMatch(part: Int) {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<10 {
            func value(_ range: ClosedRange<CGFloat>) -> CGFloat { .random(in: range, using: &random) }
            func point() -> CGPoint { CGPoint(x: value(-50...50), y: value(-50...50)) }
            let rect = CGRect(x: value(-50...50), y: value(-50...50), width: value(5...80), height: value(5...80))
            check(Path(ellipseIn: rect), CGPath(ellipseIn: rect, transform: nil), &random, "elipse")
            let corner = value(1...2.4)
            check(Path(roundedRect: rect, cornerRadius: corner),
                  CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil), &random, "cantos")

            let (center, radius, a, b, clockwise) = (point(), value(5...40), value(-7...7), value(-7...7), Bool.random())
            var arc = Path()
            arc.move(to: center)
            arc.addArc(center: center, radius: radius, startRadians: a, endRadians: b, clockwise: clockwise)
            arc.closeSubpath()
            let theirArc = CGMutablePath()
            theirArc.move(to: center)
            theirArc.addArc(center: center, radius: radius, startAngle: a, endAngle: b, clockwise: clockwise)
            theirArc.closeSubpath()
            check(arc, theirArc, &random, "arco de \(a) a \(b), \(clockwise)")

            let points = (0..<7).map { _ in point() }
            var curve = Path()
            curve.move(to: points[0])
            curve.addCurve(to: points[1], control1: points[2], control2: points[3])
            curve.addQuadCurve(to: points[4], control: points[5])
            curve.addArc(tangent1End: points[6], tangent2End: points[0], radius: 3)
            curve.closeSubpath()
            let theirCurve = CGMutablePath()
            theirCurve.move(to: points[0])
            theirCurve.addCurve(to: points[1], control1: points[2], control2: points[3])
            theirCurve.addQuadCurve(to: points[4], control: points[5])
            theirCurve.addArc(tangent1End: points[6], tangent2End: points[0], radius: 3)
            theirCurve.closeSubpath()
            check(curve, theirCurve, &random, "curvas")

            let turn = CGAffineTransform(translationX: 3, y: 9).rotated(by: value(-3...3)).scaledBy(x: 1.5, y: 1.5)
            check(curve.applying(turn), theirCurve.copy(using: [turn])!, &random, "girada")
        }
    }
}
#endif
