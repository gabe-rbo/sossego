import HexRules
import SuiteUI
import SwiftUI

/// Cores e desenho comuns ao tabuleiro e à ilustração. A pedra vermelha é lisa e a azul tem um anel.
enum HexStyle {
    static let red = Color(light: 0xD4493C, dark: 0xE8695B)
    static let blue = Color(light: 0x23549F, dark: 0x4F8BDD)
    private static let mark = Color(light: 0xF4F7FC, dark: 0xF4F7FC)

    static func color(_ color: HexColor) -> Color { color == .red ? red : blue }

    static func drawCell(_ context: inout GraphicsContext, _ path: Path) {
        context.fill(path, with: .color(Theme.cell))
        context.stroke(path, with: .color(Theme.line), lineWidth: 1)
    }

    /// `radius` é o da casa, não o da pedra.
    static func drawStone(
        _ context: inout GraphicsContext, _ color: HexColor, at center: CGPoint, radius: CGFloat,
        scale: CGFloat = 1, opacity: Double = 1
    ) {
        var layer = context
        layer.opacity *= opacity
        let size = radius * scale
        let stone = circle(center, size * 0.66)
        layer.fill(stone, with: .color(self.color(color)))
        layer.stroke(stone, with: .color(.black.opacity(0.25)), lineWidth: max(1, size * 0.05))
        if color == .blue { drawRing(&layer, at: center, radius: size * 0.3, width: size * 0.13) }
    }

    /// A marca do azul, repetida nas bordas dele.
    static func drawRing(_ context: inout GraphicsContext, at center: CGPoint, radius: CGFloat, width: CGFloat) {
        context.stroke(circle(center, radius), with: .color(mark), lineWidth: width)
    }

    static func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}
