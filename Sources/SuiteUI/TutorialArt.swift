import SwiftUI

/// O quadro de um desenho de tutorial. O tamanho não muda, então cada coisa tem um lugar fixo: `.at(x, y)`.
public struct TutorialScene<Content: View>: View {
    public static var width: CGFloat { 480 }
    public static var height: CGFloat { 230 }

    private let backdrop: Color
    private let content: Content

    public init(_ backdrop: Color = Theme.backdrop, @ViewBuilder content: () -> Content) {
        self.backdrop = backdrop
        self.content = content()
    }

    public var body: some View {
        ZStack { content }
            .frame(width: Self.width, height: Self.height)
            .background(backdrop)
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line, lineWidth: 1) }
            .allowsHitTesting(false)
    }
}

extension View {
    /// Põe o centro desta view em um ponto da `TutorialScene`.
    public func at(_ x: CGFloat, _ y: CGFloat) -> some View { position(x: x, y: y) }
}

/// Uma legenda curta dentro do desenho.
public struct SceneLabel: View {
    private let text: String
    private let color: Color
    private let isStrong: Bool

    public init(_ text: String, color: Color = Theme.ink, isStrong: Bool = false) {
        (self.text, self.color, self.isStrong) = (text, color, isStrong)
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 12.5, weight: isStrong ? .bold : .semibold, design: .rounded))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(Theme.cell, in: .rect(cornerRadius: 11, style: .continuous))
    }
}

/// O número de um passo.
public struct SceneStep: View {
    private let number: Int
    public init(_ number: Int) { self.number = number }

    public var body: some View {
        Text("\(number)")
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.cell)
            .frame(width: 24, height: 24)
            .background(Theme.selection, in: .circle)
    }
}

/// Uma seta entre dois pontos da `TutorialScene`, reta ou arqueada.
public struct SceneArrow: View {
    private let start: CGPoint, end: CGPoint
    private let bend: CGFloat
    private let color: Color
    private let isDashed: Bool

    /// - Parameter bend: quanto o meio se afasta da reta; positivo, para a esquerda de quem vai.
    public init(_ x1: CGFloat, _ y1: CGFloat, to x2: CGFloat, _ y2: CGFloat, bend: CGFloat = 0, color: Color = Theme.selection, isDashed: Bool = false) {
        start = CGPoint(x: x1, y: y1)
        end = CGPoint(x: x2, y: y2)
        (self.bend, self.color, self.isDashed) = (bend, color, isDashed)
    }

    public var body: some View {
        Canvas { [start, end, bend, color, isDashed] context, _ in
            let length = max(1, hypot(end.x - start.x, end.y - start.y))
            let middle = CGPoint(
                x: (start.x + end.x) / 2 + (end.y - start.y) / length * bend * 2,
                y: (start.y + end.y) / 2 - (end.x - start.x) / length * bend * 2)
            let angle = atan2(end.y - middle.y, end.x - middle.x), head: CGFloat = 11
            let neck = CGPoint(x: end.x - cos(angle) * head * 0.7, y: end.y - sin(angle) * head * 0.7)
            var line = Path()
            line.move(to: start)
            line.addQuadCurve(to: neck, control: middle)
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: isDashed ? [2, 7] : []))
            var tip = Path()
            tip.move(to: end)
            for side in [0.5, -0.5] {
                tip.addLine(to: CGPoint(x: end.x - cos(angle + side) * head * 1.2, y: end.y - sin(angle + side) * head * 1.2))
            }
            tip.closeSubpath()
            context.fill(tip, with: .color(color))
        }
        .frame(width: TutorialScene<EmptyView>.width, height: TutorialScene<EmptyView>.height)
    }
}

/// O ponteiro do mouse, para mostrar onde clicar. `at` marca a ponta dele.
public struct ScenePointer: View {
    public init() {}

    public var body: some View {
        Canvas { context, _ in
            var path = Path()
            path.addLines([
                CGPoint(x: 20, y: 20), CGPoint(x: 20, y: 38), CGPoint(x: 24.2, y: 34.4), CGPoint(x: 27.2, y: 40.6),
                CGPoint(x: 30.4, y: 39.1), CGPoint(x: 27.5, y: 33.1), CGPoint(x: 33, y: 32.4),
            ])
            path.closeSubpath()
            context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 4, lineJoin: .round))
            context.fill(path, with: .color(.black))
        }
        .frame(width: 40, height: 46)
        .offset(y: 3)
    }
}

/// Uma carinha para pôr em cima de uma peça, uma carta ou um bicho: dois olhos e uma boca.
public struct Face: View {
    public enum Mood: Sendable { case happy, sad, angry, surprised, sleepy }

    private let mood: Mood
    private let size: CGFloat
    private let color: Color

    public init(_ mood: Mood = .happy, size: CGFloat, color: Color = Color(light: 0x2A3037, dark: 0x1B1D20)) {
        (self.mood, self.size, self.color) = (mood, size, color)
    }

    public var body: some View {
        Canvas { [mood, size, color] context, _ in Self.draw(mood, in: CGRect(x: 0, y: 0, width: size, height: size), color, context) }
            .frame(width: size, height: size)
    }

    /// Para quem desenha tudo em um `Canvas`.
    public static func draw(_ mood: Mood, in box: CGRect, _ color: Color, _ context: GraphicsContext) {
        let side = box.width, ink = GraphicsContext.Shading.color(color)
        let style = StrokeStyle(lineWidth: max(1.4, side * 0.085), lineCap: .round, lineJoin: .round)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: box.minX + side * x, y: box.minY + side * y) }
        func line(_ a: CGPoint, _ b: CGPoint, _ control: CGPoint) {
            var path = Path()
            path.move(to: a)
            path.addQuadCurve(to: b, control: control)
            context.stroke(path, with: ink, style: style)
        }
        for x in [0.27, 0.73] {
            if mood == .sleepy {
                line(point(x - 0.1, 0.38), point(x + 0.1, 0.38), point(x, 0.5))
            } else {
                let radius = side * (mood == .surprised ? 0.1 : 0.085), eye = point(x, 0.4)
                context.fill(Path(ellipseIn: CGRect(x: eye.x - radius, y: eye.y - radius, width: radius * 2, height: radius * 2)), with: ink)
            }
        }
        switch mood {
        case .happy: line(point(0.3, 0.64), point(0.7, 0.64), point(0.5, 0.9))
        case .sleepy: line(point(0.42, 0.7), point(0.58, 0.7), point(0.5, 0.78))
        case .sad: line(point(0.33, 0.8), point(0.67, 0.8), point(0.5, 0.58))
        case .angry:
            line(point(0.33, 0.8), point(0.67, 0.8), point(0.5, 0.62))
            line(point(0.12, 0.16), point(0.38, 0.28), point(0.25, 0.22))
            line(point(0.88, 0.16), point(0.62, 0.28), point(0.75, 0.22))
        case .surprised:
            let radius = side * 0.1, mouth = point(0.5, 0.74)
            context.stroke(Path(ellipseIn: CGRect(x: mouth.x - radius, y: mouth.y - radius, width: radius * 2, height: radius * 2)), with: ink, style: style)
        }
    }
}

/// Um quadro claro, para separar as partes de um desenho.
public struct ScenePanel: View {
    private let width: CGFloat, height: CGFloat
    private let color: Color
    public init(_ width: CGFloat, _ height: CGFloat, color: Color = Theme.cell) { (self.width, self.height, self.color) = (width, height, color) }

    public var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(color).frame(width: width, height: height)
    }
}

/// Um dado com o valor para cima.
public struct SceneDie: View {
    private let value: Int
    private let size: CGFloat
    private let color: Color, pips: Color

    public init(_ value: Int, size: CGFloat = 34, color: Color = Color(light: 0xFFFFFF, dark: 0xF1EEE6), pips: Color = Color(light: 0x2A3037, dark: 0x1B1D20)) {
        (self.value, self.size, self.color, self.pips) = (value, size, color, pips)
    }

    public var body: some View {
        Canvas { [value, size, color, pips] context, _ in
            let box = Path(roundedRect: CGRect(x: 1, y: 1, width: size - 2, height: size - 2), cornerRadius: size * 0.22)
            context.fill(box, with: .color(color))
            context.stroke(box, with: .color(pips.opacity(0.45)), lineWidth: 1.2)
            var spots: [(CGFloat, CGFloat)] = value % 2 == 1 ? [(0.5, 0.5)] : []
            if value >= 2 { spots += [(0.27, 0.27), (0.73, 0.73)] }
            if value >= 4 { spots += [(0.73, 0.27), (0.27, 0.73)] }
            if value == 6 { spots += [(0.27, 0.5), (0.73, 0.5)] }
            let radius = size * 0.09
            for (x, y) in spots {
                context.fill(Path(ellipseIn: CGRect(x: size * x - radius, y: size * y - radius, width: radius * 2, height: radius * 2)), with: .color(pips))
            }
        }
        .frame(width: size, height: size)
    }
}

/// Um retângulo com os dois cantos de cima redondos: ombros, chapéus, portas.
public struct RoundedTop: Shape {
    private let radius: CGFloat
    public init(_ radius: CGFloat) { self.radius = radius }

    public func path(in rect: CGRect) -> Path {
        let radius = min(radius, rect.width / 2, rect.height)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + radius), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Um símbolo claro em um círculo de cor: certo, errado, mais.
public struct SceneBadge: View {
    private let symbol: String
    private let color: Color
    private let size: CGFloat
    public init(_ symbol: String, color: Color, size: CGFloat = 24) { (self.symbol, self.color, self.size) = (symbol, color, size) }

    public var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.52, weight: .heavy)).foregroundStyle(Theme.cell)
            .frame(width: size, height: size).background(color, in: .circle)
    }
}
