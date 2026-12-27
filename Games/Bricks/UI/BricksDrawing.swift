import ArcadeKit
import BricksRules
import SuiteUI
import SwiftUI

/// Desenha uma posição, adiantando as bolas a fração do próximo passo.
struct BricksDrawing {
    let state: BricksState
    let progress: Double
    let unit: CGFloat

    static let tough: [Color] = [
        Color(light: 0x4E9A87, dark: 0x5FB8A2),
        Color(light: 0xD08A2E, dark: 0xE3A652),
        Color(light: 0xB65A73, dark: 0xD2758F),
    ]
    static let steel = Color(light: 0x8C949C, dark: 0x666D75)

    private func scaled(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
        CGRect(x: x * unit, y: y * unit, width: width * unit, height: height * unit)
    }

    func draw(_ context: inout GraphicsContext) {
        Self.drawWall(&context, bricks: state.bricks, unit: unit)
        drawPlay(&context)
    }

    /// O fundo e o muro, que só mudam quando um tijolo leva um golpe.
    static func drawWall(_ context: inout GraphicsContext, bricks: [Brick], unit: CGFloat) {
        let board = CGRect(x: 0, y: 0, width: BricksState.width * unit, height: BricksState.height * unit)
        context.fill(Path(roundedRect: board, cornerRadius: unit * 0.3), with: .color(Theme.cell))
        context.stroke(Path(roundedRect: board, cornerRadius: unit * 0.3), with: .color(Theme.line), lineWidth: 1)
        drawBricks(&context, bricks: bricks, unit: unit)
    }

    /// Tudo o que se mexe.
    func drawPlay(_ context: inout GraphicsContext) {
        let board = scaled(0, 0, BricksState.width, BricksState.height)
        drawPaddle(&context)
        drawCapsules(&context)
        drawBalls(&context)
        drawLives(&context)
        if state.isServing, state.end == nil {
            let text = Text("Clique ou aperte Espaço para lançar").font(.headline).foregroundStyle(Theme.faintInk)
            context.draw(text, at: CGPoint(x: board.midX, y: board.height * 0.74))
        }
    }

    private static func drawBricks(_ context: inout GraphicsContext, bricks: [Brick], unit: CGFloat) {
        // Um caminho por cor mantém o desenho barato mesmo com o muro cheio.
        var fills = [Path(), Path(), Path()]
        var steel = Path()
        var marks = Path()
        for brick in bricks {
            let rect = CGRect(x: (brick.center.x - 0.5) * unit,
                              y: (brick.center.y - BricksState.brickHeight / 2) * unit,
                              width: unit, height: BricksState.brickHeight * unit)
                .insetBy(dx: unit * 0.04, dy: unit * 0.04)
            let shape = Path(roundedRect: rect, cornerRadius: unit * 0.1)
            if let hits = brick.hits {
                fills[hits - 1].addPath(shape)
                // Um risco por golpe a mais, para não depender da cor.
                for mark in 1..<hits {
                    let x = rect.minX + rect.width * CGFloat(mark) / CGFloat(hits)
                    marks.move(to: CGPoint(x: x + unit * 0.06, y: rect.minY + rect.height * 0.2))
                    marks.addLine(to: CGPoint(x: x - unit * 0.06, y: rect.maxY - rect.height * 0.2))
                }
            } else {
                steel.addPath(shape)
                for x in [rect.minX + rect.width * 0.18, rect.maxX - rect.width * 0.18] {
                    let size = unit * 0.1
                    marks.addEllipse(in: CGRect(x: x - size / 2, y: rect.midY - size / 2, width: size, height: size))
                }
            }
        }
        for (index, path) in fills.enumerated() { context.fill(path, with: .color(Self.tough[index])) }
        context.fill(steel, with: .color(Self.steel))
        context.stroke(marks, with: .color(Theme.cell), lineWidth: max(1, unit * 0.04))
    }

    private func drawPaddle(_ context: inout GraphicsContext) {
        let rect = scaled(state.paddleX - state.paddleWidth / 2, BricksState.paddleTop,
                          state.paddleWidth, BricksState.paddleHeight)
        context.fill(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(Theme.selection))
    }

    private func drawBalls(_ context: inout GraphicsContext) {
        let ahead = state.isServing || state.end != nil ? 0 : state.speed * progress
        var path = Path()
        for ball in state.balls {
            let x = min(max(ball.position.x + ball.direction.x * ahead, BricksState.ballRadius),
                        BricksState.width - BricksState.ballRadius)
            let y = ball.position.y + ball.direction.y * ahead
            path.addEllipse(in: scaled(x - BricksState.ballRadius, y - BricksState.ballRadius,
                                       BricksState.ballRadius * 2, BricksState.ballRadius * 2))
        }
        context.fill(path, with: .color(Theme.ink))
    }

    private func drawCapsules(_ context: inout GraphicsContext) {
        for capsule in state.capsules {
            let rect = scaled(capsule.position.x - 0.42, capsule.position.y - 0.24, 0.84, 0.48)
            context.fill(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(Theme.glow))
            context.stroke(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(Theme.ink),
                           lineWidth: 1)
            let symbol = switch capsule.kind {
            case .wide: "↔"
            case .triple: "∴"
            case .slow: "½"
            case .life: "+1"
            }
            context.draw(Text(symbol).font(.system(size: unit * 0.3, weight: .bold)).foregroundStyle(Theme.ink),
                         at: CGPoint(x: rect.midX, y: rect.midY))
        }
    }

    private func drawLives(_ context: inout GraphicsContext) {
        var path = Path()
        for index in 0..<min(state.lives, 10) {
            path.addEllipse(in: scaled(0.25 + Double(index) * 0.38, BricksState.height - 0.35, 0.24, 0.24))
        }
        context.fill(path, with: .color(Theme.faintInk))
    }
}

/// A camada parada do campo: refeita só quando o muro ou o tamanho muda.
struct BrickWall: View, Equatable {
    let bricks: [Brick]
    let unit: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (a: Self, b: Self) -> Bool { a.unit == b.unit && a.bricks == b.bricks }

    var body: some View {
        Canvas { context, _ in BricksDrawing.drawWall(&context, bricks: bricks, unit: unit) }
            .id(colorScheme)
    }
}
