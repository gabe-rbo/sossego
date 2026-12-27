import ArcadeKit
import BeltRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Desenha uma posição, adiantando tudo a fração do próximo passo.
struct BeltDrawing {
    let state: BeltState
    let progress: Double
    let unit: CGFloat

    static let stone = Color(light: 0xA89F93, dark: 0x6E675E)
    static let crater = Color(light: 0x8D8479, dark: 0x58524B)
    static let hull = Color(light: 0x2F6FB0, dark: 0x7FB8F0)
    static let flame = Color(light: 0xD9861A, dark: 0xF2B04E)

    private func point(_ position: Vector) -> CGPoint { CGPoint(x: position.x * unit, y: position.y * unit) }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private var board: CGRect {
        CGRect(x: 0, y: 0, width: BeltState.width * unit, height: BeltState.height * unit)
    }

    /// Desenha também do outro lado o que está atravessando a borda.
    private func wrapping(_ position: Vector, radius: Double, _ draw: (CGPoint) -> Void) {
        for dx in [-BeltState.width, 0, BeltState.width] {
            for dy in [-BeltState.height, 0, BeltState.height] {
                let x = position.x + dx
                let y = position.y + dy
                if x > -radius, x < BeltState.width + radius, y > -radius, y < BeltState.height + radius {
                    draw(point(Vector(x, y)))
                }
            }
        }
    }

    func draw(_ context: inout GraphicsContext) {
        var inside = context
        inside.clip(to: Path(roundedRect: board, cornerRadius: unit * 0.6))
        drawRocks(&inside)
        drawShots(&inside)
        drawDrone(&inside)
        drawShip(&inside)
        drawSparks(&inside)
        drawStatus(&inside)
    }

    /// Só as coisas, sem o campo, para a ilustração da biblioteca.
    func drawScene(_ context: inout GraphicsContext) {
        drawRocks(&context)
        drawShots(&context)
        drawShip(&context)
    }

    private func drawRocks(_ context: inout GraphicsContext) {
        var bodies = Path()
        var holes = Path()
        for rock in state.rocks {
            let position = rock.position + rock.velocity * progress
            wrapping(position, radius: rock.radius) { center in
                let radius = rock.radius * unit
                var shape = rock.shape &* 7919 &+ 13
                for corner in 0..<10 {
                    shape = (shape &* 75 &+ 74) % 65_537
                    let reach = radius * (0.84 + CGFloat(abs(shape) % 100) / 400)
                    let angle = CGFloat(corner) / 10 * 2 * .pi
                    let tip = CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach)
                    corner == 0 ? bodies.move(to: tip) : bodies.addLine(to: tip)
                }
                bodies.closeSubpath()
                let turn = CGFloat(rock.shape % 63) / 10
                holes.addPath(circle(CGPoint(x: center.x + cos(turn) * radius * 0.38,
                                             y: center.y + sin(turn) * radius * 0.38), radius * 0.2))
                holes.addPath(circle(CGPoint(x: center.x + cos(turn + 2.6) * radius * 0.45,
                                             y: center.y + sin(turn + 2.6) * radius * 0.45), radius * 0.12))
            }
        }
        context.fill(bodies, with: .color(Self.stone))
        context.fill(holes, with: .color(Self.crater))
    }

    private func drawShots(_ context: inout GraphicsContext) {
        var mine = Path()
        for shot in state.shots {
            mine.addPath(circle(point(BeltRules.wrapped(shot.position + shot.velocity * progress)), unit * 0.14))
        }
        context.fill(mine, with: .color(Theme.ink))
        // Os tiros do drone são anéis, diferentes dos seus também na forma.
        var theirs = Path()
        for shot in state.enemyShots {
            theirs.addPath(circle(point(BeltRules.wrapped(shot.position + shot.velocity * progress)), unit * 0.2))
        }
        context.stroke(theirs, with: .color(Theme.error), lineWidth: max(1.5, unit * 0.1))
    }

    private func drawDrone(_ context: inout GraphicsContext) {
        guard let drone = state.drone else { return }
        let center = point(drone.position + drone.velocity * progress)
        let radius = BeltState.droneRadius * unit
        var body = Path()
        for corner in 0..<6 {
            let angle = CGFloat(corner) / 6 * 2 * .pi
            let tip = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius * 0.75)
            corner == 0 ? body.move(to: tip) : body.addLine(to: tip)
        }
        body.closeSubpath()
        context.fill(body, with: .color(Theme.error))
        context.fill(circle(center, radius * 0.3), with: .color(Theme.cell))
    }

    private func drawShip(_ context: inout GraphicsContext) {
        guard state.isShipPresent else { return }
        let ship = state.ship
        let center = point(BeltRules.wrapped(ship.position + ship.velocity * progress))
        wrapping(Vector(center.x / unit, center.y / unit), radius: 1) { middle in
            var layer = context
            layer.translateBy(x: middle.x, y: middle.y)
            layer.rotate(by: .radians(ship.angle))
            if state.isThrusting {
                var flame = Path()
                flame.move(to: CGPoint(x: -unit * 0.45, y: -unit * 0.22))
                flame.addLine(to: CGPoint(x: -unit * 1.05, y: 0))
                flame.addLine(to: CGPoint(x: -unit * 0.45, y: unit * 0.22))
                layer.fill(flame, with: .color(Self.flame))
            }
            // Um besouro de asas curtas, com a cabine à frente.
            var hull = Path()
            hull.move(to: CGPoint(x: unit * 0.8, y: 0))
            hull.addQuadCurve(to: CGPoint(x: -unit * 0.6, y: -unit * 0.62),
                              control: CGPoint(x: unit * 0.25, y: -unit * 0.55))
            hull.addQuadCurve(to: CGPoint(x: -unit * 0.6, y: unit * 0.62),
                              control: CGPoint(x: -unit * 0.15, y: 0))
            hull.addQuadCurve(to: CGPoint(x: unit * 0.8, y: 0), control: CGPoint(x: unit * 0.25, y: unit * 0.55))
            layer.fill(hull, with: .color(Self.hull))
            layer.fill(circle(CGPoint(x: unit * 0.22, y: 0), unit * 0.16), with: .color(Theme.cell))
            if state.shield > 0 {
                layer.stroke(circle(.zero, unit), with: .color(Self.hull),
                             style: StrokeStyle(lineWidth: 1.5, dash: [3, 4]))
            }
        }
    }

    private func drawSparks(_ context: inout GraphicsContext) {
        for spark in state.sparks {
            let age = 1 - Double(spark.ticksLeft) / Double(Spark.lifetime)
            let center = point(spark.position)
            var pieces = Path()
            for index in 0..<8 {
                let angle = CGFloat(index) / 8 * 2 * .pi + 0.3
                let reach = spark.radius * unit * (0.5 + age * 1.2)
                pieces.addPath(circle(CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach),
                                      unit * 0.12 * (1 - age)))
            }
            context.fill(pieces, with: .color(Theme.faintInk))
        }
    }

    private func drawStatus(_ context: inout GraphicsContext) {
        var lives = Path()
        for index in 0..<min(state.lives, 10) {
            lives.addPath(circle(CGPoint(x: unit * (0.8 + CGFloat(index) * 0.8), y: unit * 0.8), unit * 0.25))
        }
        context.fill(lives, with: .color(Self.hull))
        // Barra do salto: cheia quando ele está pronto.
        let ready = 1 - Double(state.jumpReload) / 240
        let bar = CGRect(x: unit * 0.55, y: unit * 1.4, width: unit * 3 * ready, height: max(2, unit * 0.15))
        context.fill(Path(roundedRect: bar, cornerRadius: bar.height / 2), with: .color(Theme.faintInk))
    }
}

/// O céu atrás de tudo. Só muda com o tamanho da janela.
struct BeltSky: View, Equatable {
    let unit: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (a: Self, b: Self) -> Bool { a.unit == b.unit }

    /// Poeira do fundo: sorteada uma vez, sempre igual.
    private static let dust: [CGPoint] = {
        var random = SeededGenerator(seed: 1)
        return (0..<60).map { _ in
            CGPoint(x: Double(random.int(below: 3200)) / 100, y: Double(random.int(below: 2200)) / 100)
        }
    }()

    var body: some View {
        Canvas { context, size in
            let shape = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: unit * 0.6)
            context.fill(shape, with: .color(Theme.cell))
            var dust = Path()
            for (index, position) in Self.dust.enumerated() {
                let radius: CGFloat = index % 5 == 0 ? 1.6 : 1
                dust.addEllipse(in: CGRect(x: position.x * unit - radius, y: position.y * unit - radius,
                                           width: radius * 2, height: radius * 2))
            }
            context.fill(dust, with: .color(Theme.faintInk.opacity(0.45)))
            context.stroke(shape, with: .color(Theme.line), lineWidth: 1)
        }
        .id(colorScheme)
    }
}
