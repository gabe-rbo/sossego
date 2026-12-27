import ArcadeKit
import InvasionRules
import SuiteUI
import SwiftUI

/// Desenha uma posição, adiantando o que se move a fração do próximo passo.
struct InvasionDrawing {
    let state: InvasionState
    let progress: Double
    let unit: CGFloat

    static let wasp = Color(light: 0xD9961A, dark: 0xF2C14E)
    static let moth = Color(light: 0x8566B8, dark: 0xB39BE0)
    static let beetle = Color(light: 0x3E8E62, dark: 0x6FC193)
    static let cannon = Color(light: 0x2F6FB0, dark: 0x7FB8F0)

    private func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }

    private func oval(_ center: CGPoint, _ width: CGFloat, _ height: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height))
    }

    func draw(_ context: inout GraphicsContext) {
        let board = CGRect(x: 0, y: 0, width: InvasionState.width * unit, height: InvasionState.height * unit)
        let shape = Path(roundedRect: board, cornerRadius: unit * 0.6)
        context.fill(shape, with: .color(Theme.cell))
        context.stroke(shape, with: .color(Theme.line), lineWidth: 1)
        drawGround(&context)
        drawBarriers(&context)
        drawBugs(&context)
        drawFirefly(&context)
        drawProjectiles(&context)
        drawCannon(&context)
    }

    /// Só os insetos, o tiro e o canhão, numa altura qualquer, para a ilustração da biblioteca.
    func drawScene(_ context: inout GraphicsContext, cannonY: Double) {
        drawBugs(&context)
        drawProjectiles(&context)
        drawCannon(&context, y: cannonY)
    }

    private func drawGround(_ context: inout GraphicsContext) {
        var line = Path()
        line.move(to: point(0.5, InvasionState.playerY + 0.75))
        line.addLine(to: point(InvasionState.width - 0.5, InvasionState.playerY + 0.75))
        context.stroke(line, with: .color(Theme.line), lineWidth: 2)
        var lives = Path()
        for index in 0..<min(state.lives, 10) {
            lives.addPath(oval(point(0.9 + Double(index) * 0.8, InvasionState.height - 0.45), unit * 0.5, unit * 0.5))
        }
        context.fill(lives, with: .color(Self.cannon))
    }

    private func drawBarriers(_ context: inout GraphicsContext) {
        var stones = Path()
        let size = InvasionState.cellSize * unit
        for cell in state.barriers {
            let middle = point(cell.x, cell.y)
            stones.addRoundedRect(
                in: CGRect(x: middle.x - size / 2, y: middle.y - size / 2, width: size, height: size).insetBy(dx: 0.5, dy: 0.5),
                cornerSize: CGSize(width: size * 0.2, height: size * 0.2))
        }
        context.fill(stones, with: .color(Theme.faintInk))
    }

    /// Cada tipo de inseto tem uma forma própria, além da cor.
    private func drawBugs(_ context: inout GraphicsContext) {
        var wasps = Path()
        var stripes = Path()
        var wings = Path()
        var moths = Path()
        var mothBodies = Path()
        var beetles = Path()
        var seams = Path()
        var eyes = Path()
        // As asas batem conforme a fileira anda.
        let flap: CGFloat = Int(state.origin.x * 2.5).isMultiple(of: 2) ? 1 : 0.7
        let ahead = state.marchSpeed * progress * state.march
        for bug in state.bugs {
            let position = state.position(of: bug)
            let center = point(position.x + ahead, position.y)
            let u = unit
            switch bug.row {
            case 0:
                wings.addPath(oval(CGPoint(x: center.x - u * 0.5, y: center.y - u * 0.25 * flap), u * 0.65, u * 0.35))
                wings.addPath(oval(CGPoint(x: center.x + u * 0.5, y: center.y - u * 0.25 * flap), u * 0.65, u * 0.35))
                wasps.addPath(oval(CGPoint(x: center.x, y: center.y + u * 0.05), u * 0.8, u * 1.05))
                for offset in [0.12, 0.36] {
                    stripes.move(to: CGPoint(x: center.x - u * 0.36, y: center.y + u * offset))
                    stripes.addLine(to: CGPoint(x: center.x + u * 0.36, y: center.y + u * offset))
                }
                for side in [-1.0, 1.0] {
                    eyes.addPath(oval(CGPoint(x: center.x + side * u * 0.17, y: center.y - u * 0.2), u * 0.17, u * 0.17))
                }
            case 1, 2:
                for side in [-1.0, 1.0] {
                    var wing = Path()
                    wing.move(to: center)
                    wing.addQuadCurve(
                        to: CGPoint(x: center.x + side * u * 0.8 * flap, y: center.y + u * 0.1),
                        control: CGPoint(x: center.x + side * u * 0.75 * flap, y: center.y - u * 0.85))
                    wing.addQuadCurve(to: center,
                                      control: CGPoint(x: center.x + side * u * 0.55 * flap, y: center.y + u * 0.75))
                    moths.addPath(wing)
                }
                mothBodies.addPath(oval(center, u * 0.28, u * 0.95))
            default:
                beetles.addPath(oval(CGPoint(x: center.x, y: center.y + u * 0.08), u * 1.25, u * 0.95))
                beetles.addPath(oval(CGPoint(x: center.x, y: center.y - u * 0.4), u * 0.6, u * 0.4))
                seams.move(to: CGPoint(x: center.x, y: center.y - u * 0.2))
                seams.addLine(to: CGPoint(x: center.x, y: center.y + u * 0.52))
                for side in [-1.0, 1.0] {
                    for leg in [-0.15, 0.3] {
                        seams.move(to: CGPoint(x: center.x + side * u * 0.6, y: center.y + u * leg))
                        seams.addLine(to: CGPoint(x: center.x + side * u * 0.82, y: center.y + u * (leg + 0.18 * flap)))
                    }
                }
            }
        }
        context.fill(wings, with: .color(Theme.line))
        context.fill(wasps, with: .color(Self.wasp))
        context.stroke(stripes, with: .color(Theme.block), lineWidth: max(1, unit * 0.12))
        context.fill(moths, with: .color(Self.moth))
        context.fill(mothBodies, with: .color(Theme.ink))
        context.fill(beetles, with: .color(Self.beetle))
        context.stroke(seams, with: .color(Theme.ink), lineWidth: max(1, unit * 0.08))
        context.fill(eyes, with: .color(Theme.block))
    }

    private func drawFirefly(_ context: inout GraphicsContext) {
        guard let firefly = state.firefly else { return }
        let center = point(firefly.x + firefly.velocity * progress, InvasionState.fireflyY)
        context.fill(oval(center, unit * 2.2, unit * 1.4), with: .color(Theme.glow.opacity(0.6)))
        context.fill(oval(center, unit * 1.1, unit * 0.7), with: .color(Self.wasp))
        context.fill(oval(CGPoint(x: center.x + unit * (firefly.velocity > 0 ? 0.6 : -0.6), y: center.y),
                          unit * 0.45, unit * 0.45), with: .color(Theme.ink))
    }

    private func drawProjectiles(_ context: inout GraphicsContext) {
        var shots = Path()
        for shot in state.shots {
            let center = point(shot.x, shot.y - 0.55 * progress)
            shots.addRoundedRect(
                in: CGRect(x: center.x - unit * 0.1, y: center.y - unit * 0.35, width: unit * 0.2, height: unit * 0.7),
                cornerSize: CGSize(width: unit * 0.1, height: unit * 0.1))
        }
        context.fill(shots, with: .color(Theme.ink))
        var seeds = Path()
        let fall = state.difficulty == .easy ? 0.11 : state.difficulty == .normal ? 0.15 : 0.19
        for seed in state.seeds {
            let center = point(seed.x, seed.y + fall * progress)
            var drop = Path()
            drop.move(to: CGPoint(x: center.x, y: center.y - unit * 0.45))
            drop.addQuadCurve(to: CGPoint(x: center.x, y: center.y + unit * 0.3),
                              control: CGPoint(x: center.x + unit * 0.45, y: center.y + unit * 0.3))
            drop.addQuadCurve(to: CGPoint(x: center.x, y: center.y - unit * 0.45),
                              control: CGPoint(x: center.x - unit * 0.45, y: center.y + unit * 0.3))
            seeds.addPath(drop)
        }
        context.fill(seeds, with: .color(Theme.error))
    }

    private func drawCannon(_ context: inout GraphicsContext, y: Double = InvasionState.playerY) {
        // Pisca enquanto está protegido.
        if state.shield > 0, (state.shield / 8).isMultiple(of: 2) { return }
        let center = point(state.playerX, y)
        let base = CGRect(x: center.x - unit * InvasionState.playerHalfWidth, y: center.y,
                          width: unit * InvasionState.playerHalfWidth * 2, height: unit * 0.55)
        var shape = Path(roundedRect: base, cornerRadius: unit * 0.25)
        shape.addPath(oval(CGPoint(x: center.x, y: center.y), unit * 1.1, unit * 0.9))
        shape.addRoundedRect(
            in: CGRect(x: center.x - unit * 0.17, y: center.y - unit * 0.85, width: unit * 0.34, height: unit * 0.8),
            cornerSize: CGSize(width: unit * 0.12, height: unit * 0.12))
        context.fill(shape, with: .color(Self.cannon))
    }
}
