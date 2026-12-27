import Foundation
import PortDraw
import SwiftCrossUI

/// Uma forma que preenche o espaço que recebe. Sozinha, sai com a cor do texto.
public protocol Shape: View, Sendable {
    nonisolated func path(in rect: CGRect) -> Path
}

public protocol InsettableShape: Shape {
    nonisolated func inset(by amount: CGFloat) -> Self
}

extension Shape {
    @ViewBuilder @MainActor public var body: some View { fill(Color.portPrimary) }

    @MainActor public func fill(_ color: Color) -> FilledShape<Self> { FilledShape(shape: self, color: color) }
    @MainActor public func fill(_ gradient: LinearGradient) -> some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.fill(path(in: rect), with: .linearGradient(
                gradient.gradient, startPoint: gradient.start.point(in: rect), endPoint: gradient.end.point(in: rect)))
        }
    }
    @MainActor public func stroke(_ color: Color, lineWidth: CGFloat = 1) -> some View {
        stroke(color, style: StrokeStyle(lineWidth: lineWidth))
    }
    /// O traço pode passar da borda, então o desenho tem folga em volta.
    @MainActor public func stroke(_ color: Color, style: StrokeStyle) -> some View {
        let margin = (style.lineWidth / 2).rounded(.up) + 1
        return Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: margin, dy: margin)
            context.stroke(path(in: rect), with: .color(color), style: style)
        }
        .padding(Int(-margin))
    }

    @MainActor func painted(_ draw: @escaping (inout GraphicsContext, Path) -> Void) -> some View {
        Canvas { context, size in draw(&context, path(in: CGRect(origin: .zero, size: size))) }
    }
}

extension InsettableShape {
    @MainActor public func strokeBorder(_ color: Color, lineWidth: CGFloat = 1) -> some View {
        strokeBorder(color, style: StrokeStyle(lineWidth: lineWidth))
    }
    @MainActor public func strokeBorder(_ color: Color, style: StrokeStyle) -> some View {
        let shape = inset(by: style.lineWidth / 2)
        return Canvas { context, size in
            context.stroke(shape.path(in: CGRect(origin: .zero, size: size)), with: .color(color), style: style)
        }
    }
}

/// Uma forma qualquer, para escolher entre duas.
public struct AnyShape: Shape {
    private let make: @Sendable (CGRect) -> Path
    public nonisolated init<S: Shape>(_ shape: S) { make = { shape.path(in: $0) } }
    public nonisolated func path(in rect: CGRect) -> Path { make(rect) }
}

/// Uma forma pintada, que ainda pode ganhar uma borda.
public struct FilledShape<S: Shape>: View {
    let shape: S
    let color: Color
    public var body: some View { shape.painted { [color] in $0.fill($1, with: .color(color)) } }

    public func stroke(_ color: Color, lineWidth: CGFloat = 1) -> some View { stroke(color, style: StrokeStyle(lineWidth: lineWidth)) }
    public func stroke(_ color: Color, style: StrokeStyle) -> some View { overlay { shape.stroke(color, style: style) } }
}

extension FilledShape where S: InsettableShape {
    public func strokeBorder(_ color: Color, lineWidth: CGFloat = 1) -> some View {
        strokeBorder(color, style: StrokeStyle(lineWidth: lineWidth))
    }
    public func strokeBorder(_ color: Color, style: StrokeStyle) -> some View { overlay { shape.strokeBorder(color, style: style) } }
}

/// Um contorno já pronto fica onde foi desenhado, seja qual for o espaço.
extension Path: Shape {
    public nonisolated func path(in rect: CGRect) -> Path { offsetBy(dx: rect.minX, dy: rect.minY) }
    @MainActor public func trim(from: CGFloat = 0, to: CGFloat = 1) -> Path { trimmedPath(from: from, to: to) }
}

public enum RoundedCornerStyle: Sendable { case circular, continuous }

public struct Rectangle: InsettableShape {
    var margin: CGFloat = 0
    public nonisolated init() {}
    public func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: margin, dy: margin)) }
    public func inset(by amount: CGFloat) -> Rectangle {
        var copy = self
        copy.margin += amount
        return copy
    }
}

public struct RoundedRectangle: InsettableShape {
    public var cornerRadius: CGFloat
    var margin: CGFloat = 0
    public nonisolated init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) { self.cornerRadius = cornerRadius }
    public func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect.insetBy(dx: margin, dy: margin), cornerRadius: max(0, cornerRadius - margin))
    }
    public func inset(by amount: CGFloat) -> RoundedRectangle {
        var copy = self
        copy.margin += amount
        return copy
    }
}

public struct Capsule: InsettableShape {
    var margin: CGFloat = 0
    public nonisolated init(style: RoundedCornerStyle = .continuous) {}
    public func path(in rect: CGRect) -> Path {
        let inner = rect.insetBy(dx: margin, dy: margin)
        return Path(roundedRect: inner, cornerRadius: min(inner.width, inner.height) / 2)
    }
    public func inset(by amount: CGFloat) -> Capsule {
        var copy = self
        copy.margin += amount
        return copy
    }
}

public struct Circle: InsettableShape {
    var margin: CGFloat = 0
    public nonisolated init() {}
    public func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height) - margin * 2
        return Path(ellipseIn: CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side))
    }
    public func inset(by amount: CGFloat) -> Circle {
        var copy = self
        copy.margin += amount
        return copy
    }
}

public struct Ellipse: InsettableShape {
    var margin: CGFloat = 0
    public nonisolated init() {}
    public func path(in rect: CGRect) -> Path { Path(ellipseIn: rect.insetBy(dx: margin, dy: margin)) }
    public func inset(by amount: CGFloat) -> Ellipse {
        var copy = self
        copy.margin += amount
        return copy
    }
}

public struct LinearGradient: View {
    let gradient: Gradient
    let start: UnitPoint
    let end: UnitPoint
    public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint)
    }
    public init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint)
    }
    public init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) {
        (self.gradient, start, end) = (gradient, startPoint, endPoint)
    }
    public var body: some View { Rectangle().fill(self) }
}

extension UnitPoint {
    func point(in rect: CGRect) -> CGPoint { CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y) }
}

extension Path {
    public mutating func addArc(center: CGPoint, radius: CGFloat, startAngle: Angle, endAngle: Angle, clockwise: Bool) {
        addArc(
            center: center, radius: radius, startRadians: startAngle.radians, endRadians: endAngle.radians,
            clockwise: clockwise)
    }
}
