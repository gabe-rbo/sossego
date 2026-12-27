import Foundation

/// Um contorno, com os mesmos nomes do `Path` do SwiftUI. É só geometria: quem desenha é cada sistema.
public struct Path: Equatable, Sendable {
    public enum Element: Equatable, Sendable {
        case move(to: CGPoint)
        case line(to: CGPoint)
        case quadCurve(to: CGPoint, control: CGPoint)
        case curve(to: CGPoint, control1: CGPoint, control2: CGPoint)
        case closeSubpath
    }

    /// Formas que só quem desenha sabe calcular direito.
    public indirect enum Derived: Equatable, Sendable {
        case stroked(Path, StrokeStyle)
        case union(Path, Path)
    }

    public private(set) var elements: [Element] = []
    public private(set) var derived: [Derived] = []
    /// Começo do contorno atual, para onde `closeSubpath` volta.
    private var start: CGPoint?
    public private(set) var currentPoint: CGPoint?

    public init() {}
    public init(_ build: (inout Path) -> Void) { build(&self) }
    public init(_ rect: CGRect) { addRect(rect) }
    public init(ellipseIn rect: CGRect) { addEllipse(in: rect) }
    public init(roundedRect rect: CGRect, cornerRadius: CGFloat) {
        addRoundedRect(in: rect, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
    }
    /// Cada canto com o seu raio.
    public init(roundedRect rect: CGRect, cornerRadii radii: RectangleCornerRadii) {
        let r = rect.standardized
        let corners = [
            (CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), radii.topTrailing),
            (CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY), radii.bottomTrailing),
            (CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY), radii.bottomLeading),
            (CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), radii.topLeading),
        ]
        move(to: CGPoint(x: r.midX, y: r.minY))
        for (corner, next, radius) in corners {
            addArc(tangent1End: corner, tangent2End: next, radius: min(radius, r.width / 2, r.height / 2))
        }
        closeSubpath()
    }
    public init(roundedRect rect: CGRect, cornerSize: CGSize) { addRoundedRect(in: rect, cornerSize: cornerSize) }

    public var isEmpty: Bool { elements.isEmpty && derived.isEmpty }

    // MARK: Montar

    public mutating func move(to point: CGPoint) {
        elements.append(.move(to: point))
        start = point
        currentPoint = point
    }

    public mutating func addLine(to point: CGPoint) {
        guard currentPoint != nil else { return }
        reopen()
        elements.append(.line(to: point))
        currentPoint = point
    }

    public mutating func addLines(_ points: [CGPoint]) {
        guard let first = points.first else { return }
        move(to: first)
        for point in points.dropFirst() { addLine(to: point) }
    }

    public mutating func addQuadCurve(to point: CGPoint, control: CGPoint) {
        guard currentPoint != nil else { return }
        reopen()
        elements.append(.quadCurve(to: point, control: control))
        currentPoint = point
    }

    public mutating func addCurve(to point: CGPoint, control1: CGPoint, control2: CGPoint) {
        guard currentPoint != nil else { return }
        reopen()
        elements.append(.curve(to: point, control1: control1, control2: control2))
        currentPoint = point
    }

    public mutating func closeSubpath() {
        guard let start, elements.last != .closeSubpath else { return }
        elements.append(.closeSubpath)
        currentPoint = start
    }

    /// Depois de fechar, o traço seguinte sai do começo do contorno fechado.
    private mutating func reopen() {
        if elements.last == .closeSubpath, let start { elements.append(.move(to: start)) }
    }

    public mutating func addRect(_ rect: CGRect) {
        let r = rect.standardized
        move(to: CGPoint(x: r.minX, y: r.minY))
        addLine(to: CGPoint(x: r.maxX, y: r.minY))
        addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        addLine(to: CGPoint(x: r.minX, y: r.maxY))
        closeSubpath()
    }

    /// Distância dos controles que faz uma curva passar por um quarto de círculo.
    private static let quarter: CGFloat = 0.5522847498307936

    public mutating func addEllipse(in rect: CGRect) {
        let r = rect.standardized
        addRoundedRect(in: r, cornerSize: CGSize(width: r.width / 2, height: r.height / 2))
    }

    public mutating func addRoundedRect(in rect: CGRect, cornerSize: CGSize) {
        let r = rect.standardized
        let w = max(0, min(cornerSize.width, r.width / 2)), h = max(0, min(cornerSize.height, r.height / 2))
        guard w > 0, h > 0 else { return addRect(r) }
        let kx = w * (1 - Self.quarter), ky = h * (1 - Self.quarter)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        move(to: at(r.maxX, r.midY))
        if r.midY < r.maxY - h { addLine(to: at(r.maxX, r.maxY - h)) }
        addCurve(to: at(r.maxX - w, r.maxY), control1: at(r.maxX, r.maxY - ky), control2: at(r.maxX - kx, r.maxY))
        if r.minX + w < r.maxX - w { addLine(to: at(r.minX + w, r.maxY)) }
        addCurve(to: at(r.minX, r.maxY - h), control1: at(r.minX + kx, r.maxY), control2: at(r.minX, r.maxY - ky))
        if r.minY + h < r.maxY - h { addLine(to: at(r.minX, r.minY + h)) }
        addCurve(to: at(r.minX + w, r.minY), control1: at(r.minX, r.minY + ky), control2: at(r.minX + kx, r.minY))
        if r.minX + w < r.maxX - w { addLine(to: at(r.maxX - w, r.minY)) }
        addCurve(to: at(r.maxX, r.minY + h), control1: at(r.maxX - kx, r.minY), control2: at(r.maxX, r.minY + ky))
        closeSubpath()
    }

    /// Com o eixo y para baixo, como no SwiftUI, `clockwise: false` é o sentido em que o ângulo cresce.
    /// Mais de uma volta é desenhada inteira, como faz o CoreGraphics.
    public mutating func addArc(
        center: CGPoint, radius: CGFloat, startRadians: CGFloat, endRadians: CGFloat, clockwise: Bool
    ) {
        let full = 2 * CGFloat.pi
        var sweep = endRadians - startRadians
        if clockwise {
            while sweep > 0 { sweep -= full }
        } else {
            while sweep < 0 { sweep += full }
        }
        func at(_ angle: CGFloat, _ distance: CGFloat = 1) -> CGPoint {
            CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }
        let first = at(startRadians)
        if currentPoint == nil { move(to: first) } else if currentPoint != first { addLine(to: first) }
        let count = max(1, Int((abs(sweep) / (.pi / 2)).rounded(.up)))
        guard sweep != 0 else { return }
        let step = sweep / CGFloat(count)
        let reach = 4 / 3 * tan(step / 4) * radius
        for i in 0..<count {
            let a = startRadians + CGFloat(i) * step, b = a + step
            let (p, q) = (at(a), at(b))
            addCurve(to: q,
                     control1: CGPoint(x: p.x - reach * sin(a), y: p.y + reach * cos(a)),
                     control2: CGPoint(x: q.x + reach * sin(b), y: q.y - reach * cos(b)))
        }
    }

    /// O canto arredondado entre duas retas.
    public mutating func addArc(tangent1End corner: CGPoint, tangent2End end: CGPoint, radius: CGFloat) {
        guard let from = currentPoint else { return }
        let (ux, uy) = (from.x - corner.x, from.y - corner.y), (vx, vy) = (end.x - corner.x, end.y - corner.y)
        let (u, v) = (hypot(ux, uy), hypot(vx, vy))
        guard u > 0, v > 0, radius > 0 else { return addLine(to: corner) }
        let angle = acos(max(-1, min(1, (ux * vx + uy * vy) / (u * v))))
        guard angle > 1e-6, abs(angle - .pi) > 1e-6 else { return addLine(to: corner) }
        let distance = radius / tan(angle / 2)
        let a = CGPoint(x: corner.x + ux / u * distance, y: corner.y + uy / u * distance)
        let b = CGPoint(x: corner.x + vx / v * distance, y: corner.y + vy / v * distance)
        let reach = 4 / 3 * tan((.pi - angle) / 4) * radius
        addLine(to: a)
        addCurve(to: b,
                 control1: CGPoint(x: a.x - ux / u * reach, y: a.y - uy / u * reach),
                 control2: CGPoint(x: b.x - vx / v * reach, y: b.y - vy / v * reach))
    }

    public mutating func addPath(_ path: Path, transform: CGAffineTransform = .identity) {
        let path = transform == .identity ? path : path.applying(transform)
        guard !path.isEmpty else { return }
        elements += path.elements
        derived += path.derived
        if !path.elements.isEmpty { (start, currentPoint) = (path.start, path.currentPoint) }
    }

    // MARK: Derivar

    public func applying(_ t: CGAffineTransform) -> Path {
        var copy = self
        copy.elements = elements.map { element in
            switch element {
            case .move(let p): .move(to: p.applying(t))
            case .line(let p): .line(to: p.applying(t))
            case .quadCurve(let p, let c): .quadCurve(to: p.applying(t), control: c.applying(t))
            case .curve(let p, let c, let d):
                .curve(to: p.applying(t), control1: c.applying(t), control2: d.applying(t))
            case .closeSubpath: .closeSubpath
            }
        }
        // A largura do traço cresce junto. Só vale para escala igual nos dois eixos, a única que os jogos usam.
        let scale = abs(t.a * t.d - t.b * t.c).squareRoot()
        copy.derived = derived.map { item in
            switch item {
            case .stroked(let path, var style):
                style.lineWidth *= scale
                style.dash = style.dash.map { $0 * scale }
                style.dashPhase *= scale
                return .stroked(path.applying(t), style)
            case .union(let a, let b): return .union(a.applying(t), b.applying(t))
            }
        }
        copy.start = start?.applying(t)
        copy.currentPoint = currentPoint?.applying(t)
        return copy
    }

    public func offsetBy(dx: CGFloat, dy: CGFloat) -> Path { applying(CGAffineTransform(translationX: dx, y: dy)) }

    public func strokedPath(_ style: StrokeStyle) -> Path {
        var path = Path()
        path.derived = [.stroked(self, style)]
        return path
    }

    /// A parte do contorno entre duas frações do seu comprimento, em retas curtas.
    public func trimmedPath(from: CGFloat, to: CGFloat) -> Path {
        let (from, to) = (max(0, from), min(1, to))
        if from == 0, to == 1 { return self }
        let lines = polylines(closing: true)
        let lengths = lines.map { line in zip(line, line.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) } }
        let whole = lengths.joined().reduce(0, +)
        let (start, end) = (from * whole, to * whole)
        var path = Path()
        guard end > start else { return path }
        var walked: CGFloat = 0
        for (line, steps) in zip(lines, lengths) {
            var isDrawing = false
            for (index, step) in steps.enumerated() where step > 0 {
                let (a, b) = (line[index], line[index + 1])
                let (low, high) = (max(0, (start - walked) / step), min(1, (end - walked) / step))
                walked += step
                guard low < high else { continue }
                if !isDrawing { path.move(to: CGPoint(x: a.x + (b.x - a.x) * low, y: a.y + (b.y - a.y) * low)) }
                isDrawing = true
                path.addLine(to: CGPoint(x: a.x + (b.x - a.x) * high, y: a.y + (b.y - a.y) * high))
            }
        }
        return path
    }

    // No lugar do `CGPath`, que só existe nos sistemas da Apple.
    public init(_ path: Path) { self = path }
    public var cgPath: Path { self }
    public func normalized(using rule: PathFillRule) -> Path { self }
    public func copy(strokingWithWidth width: CGFloat, lineCap: CGLineCap, lineJoin: CGLineJoin, miterLimit: CGFloat) -> Path {
        strokedPath(StrokeStyle(lineWidth: width, lineCap: lineCap, lineJoin: lineJoin, miterLimit: miterLimit))
    }

    public func union(_ other: Path) -> Path {
        var path = Path()
        path.derived = [.union(self, other)]
        return path
    }

    // MARK: Medir

    /// O menor retângulo que contém a curva, e não os pontos de controle.
    public var boundingRect: CGRect {
        var (low, high) = (CGPoint(x: CGFloat.infinity, y: .infinity), CGPoint(x: -CGFloat.infinity, y: -.infinity))
        func include(_ p: CGPoint) {
            low = CGPoint(x: min(low.x, p.x), y: min(low.y, p.y))
            high = CGPoint(x: max(high.x, p.x), y: max(high.y, p.y))
        }
        var last = CGPoint.zero
        for element in elements {
            switch element {
            case .move(let p), .line(let p):
                include(p)
                last = p
            case .quadCurve(let p, let c):
                include(p)
                for t in [Self.turn(last.x, c.x, p.x), Self.turn(last.y, c.y, p.y)] where t > 0 && t < 1 {
                    include(Self.quad(last, c, p, t))
                }
                last = p
            case .curve(let p, let c, let d):
                include(p)
                for t in Self.turns(last.x, c.x, d.x, p.x) + Self.turns(last.y, c.y, d.y, p.y) where t > 0 && t < 1 {
                    include(Self.cubic(last, c, d, p, t))
                }
                last = p
            case .closeSubpath: break
            }
        }
        for item in derived {
            let rect = switch item {
            case .stroked(let path, let style): path.boundingRect.insetBy(dx: -style.lineWidth / 2, dy: -style.lineWidth / 2)
            case .union(let a, let b): a.boundingRect.union(b.boundingRect)
            }
            guard !rect.isNull else { continue }
            include(CGPoint(x: rect.minX, y: rect.minY))
            include(CGPoint(x: rect.maxX, y: rect.maxY))
        }
        guard low.x <= high.x else { return .null }
        return CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
    }

    public func contains(_ point: CGPoint, eoFill: Bool = false) -> Bool {
        var winding = 0
        for line in polylines() where line.count > 1 {
            for i in line.indices {
                let (a, b) = (line[i], line[(i + 1) % line.count])
                guard (a.y <= point.y) != (b.y <= point.y) else { continue }
                let x = a.x + (point.y - a.y) / (b.y - a.y) * (b.x - a.x)
                if x > point.x { winding += a.y < b.y ? 1 : -1 }
            }
        }
        if eoFill ? winding % 2 != 0 : winding != 0 { return true }
        return derived.contains { item in
            switch item {
            case .stroked(let path, let style): path.distance(to: point) <= style.lineWidth / 2
            case .union(let a, let b): a.contains(point) || b.contains(point)
            }
        }
    }

    /// Distância até o contorno, para saber se um ponto está em cima de um traço.
    private func distance(to point: CGPoint) -> CGFloat {
        var best = CGFloat.infinity
        for line in polylines(closing: true) {
            if line.count == 1 { best = min(best, hypot(point.x - line[0].x, point.y - line[0].y)) }
            for (a, b) in zip(line, line.dropFirst()) {
                let (dx, dy) = (b.x - a.x, b.y - a.y)
                let length = dx * dx + dy * dy
                let t = length == 0 ? 0 : max(0, min(1, ((point.x - a.x) * dx + (point.y - a.y) * dy) / length))
                best = min(best, hypot(point.x - a.x - t * dx, point.y - a.y - t * dy))
            }
        }
        return best
    }

    /// Cada contorno como uma sequência de retas.
    func polylines(closing: Bool = false) -> [[CGPoint]] {
        var lines: [[CGPoint]] = []
        var line: [CGPoint] = []
        for element in elements {
            switch element {
            case .move(let p):
                if !line.isEmpty { lines.append(line) }
                line = [p]
            case .line(let p): line.append(p)
            case .quadCurve(let p, let c):
                let from = line.last ?? p
                for i in 1...16 { line.append(Self.quad(from, c, p, CGFloat(i) / 16)) }
            case .curve(let p, let c, let d):
                let from = line.last ?? p
                for i in 1...24 { line.append(Self.cubic(from, c, d, p, CGFloat(i) / 24)) }
            case .closeSubpath: if closing, let first = line.first { line.append(first) }
            }
        }
        if !line.isEmpty { lines.append(line) }
        return lines
    }

    private static func mix(_ values: [(CGFloat, CGPoint)]) -> CGPoint {
        values.reduce(.zero) { CGPoint(x: $0.x + $1.0 * $1.1.x, y: $0.y + $1.0 * $1.1.y) }
    }
    private static func quad(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ t: CGFloat) -> CGPoint {
        let s = 1 - t
        return mix([(s * s, a), (2 * s * t, b), (t * t, c)])
    }
    private static func cubic(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, _ t: CGFloat) -> CGPoint {
        let s = 1 - t
        return mix([(s * s * s, a), (3 * s * s * t, b), (3 * s * t * t, c), (t * t * t, d)])
    }
    /// Onde uma curva de três pontos para de crescer.
    private static func turn(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat) -> CGFloat {
        let slope = a - 2 * b + c
        return slope == 0 ? -1 : (a - b) / slope
    }
    private static func turns(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> [CGFloat] {
        let x = -a + 3 * b - 3 * c + d, y = 2 * (a - 2 * b + c), z = b - a
        if abs(x) < 1e-9 { return y == 0 ? [] : [-z / y] }
        let inside = y * y - 4 * x * z
        guard inside >= 0 else { return [] }
        let root = inside.squareRoot()
        return [(-y + root) / (2 * x), (-y - root) / (2 * x)]
    }
}

public enum PathFillRule: Sendable { case winding, evenOdd }

public struct RectangleCornerRadii: Equatable, Sendable {
    public var topLeading, bottomLeading, bottomTrailing, topTrailing: CGFloat
    public init(topLeading: CGFloat = 0, bottomLeading: CGFloat = 0, bottomTrailing: CGFloat = 0, topTrailing: CGFloat = 0) {
        (self.topLeading, self.bottomLeading, self.bottomTrailing, self.topTrailing) = (topLeading, bottomLeading, bottomTrailing, topTrailing)
    }
}
