import DefenseKit
import QuintalRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Caminhos já calculados. Só mudam quando uma torre entra ou sai, ou quando a prévia anda uma casa.
@MainActor
final class RouteBook {
    private struct Key: Equatable {
        var towers: [Int]
        var corner: GridPoint?
        var crossings: Int
    }

    private var key: Key?
    private var routes: [[Place]] = []

    /// O caminho de cada entrada, já contando uma torre em `corner`, se ela couber.
    func routes(_ state: QuintalState, with corner: GridPoint?) -> [[Place]] {
        let crossings = state.options.difficulty.crossings
        let key = Key(towers: state.towers.map(\.id), corner: corner, crossings: crossings.count)
        guard key != self.key else { return routes }
        self.key = key
        routes = state.routes(with: corner)
        return routes
    }
}

/// Tudo o que se move em uma posição. `ahead` é a fração do próximo passo.
@MainActor
struct FieldDrawing {
    /// Onde a próxima torre ficaria.
    struct Ghost {
        var kind: TowerKind
        var corner: GridPoint
        var refusal: Refusal?
    }

    let state: QuintalState
    let isPaused: Bool
    let ahead: Double
    let unit: CGFloat
    let sprites: SpriteBook
    let routeBook: RouteBook
    let ghost: Ghost?
    /// Torre escolhida.
    let selection: Int?
    /// Casa das setas do teclado, quando não há torre a construir.
    let cursor: GridPoint?

    private func point(_ place: Place) -> CGPoint { CGPoint(x: place.x * unit, y: place.y * unit) }

    private func ellipse(_ place: Place, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: (place.x - radius) * unit, y: (place.y - radius) * unit, width: radius * 2 * unit, height: radius * 2 * unit))
    }

    private func pen(_ context: GraphicsContext, at place: Place, turn: Double = 0) -> Pen {
        var local = context
        local.translateBy(x: place.x * unit, y: place.y * unit)
        if turn != 0 { local.rotate(by: .radians(turn)) }
        return Pen(context: local, unit: unit)
    }

    private func stamp(_ key: SpriteBook.Key, _ context: GraphicsContext, at place: Place, turn: Double = 0, size: Double = 1) {
        var local = context
        local.translateBy(x: place.x * unit, y: place.y * unit)
        if turn != 0 { local.rotate(by: .radians(turn)) }
        let side = SpriteBook.side * unit * size
        local.draw(sprites.image(key), in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
    }

    func draw(_ context: GraphicsContext) {
        var context = context
        context.translateBy(x: Layout.fence * unit, y: Layout.fence * unit)
        drawRoutes(context)
        let fallen = state.effects.filter { $0.look == .fall || $0.look == .leak }
        for effect in fallen { draw(effect, context) }
        drawWalkers(context)
        drawTowers(context)
        drawSelection(context)
        drawShots(context)
        drawFliers(context)
        for effect in state.effects where effect.look != .fall && effect.look != .leak {
            // Em pausa nada envelhece: a poeira cobriria a torre que acabou de ser posta.
            if isPaused, effect.look == .poof || effect.look == .upgrade { continue }
            draw(effect, context)
        }
        drawBars(context)
        drawGhost(context)
    }

    // MARK: Caminho

    /// Pontinhos por onde os bichos vão. Com uma torre a construir, mostra o caminho novo.
    private func drawRoutes(_ context: GraphicsContext) {
        guard ghost != nil || state.critters.isEmpty || cursor != nil else { return }
        let corner = ghost.flatMap { $0.refusal == nil || $0.refusal == .poor ? $0.corner : nil }
        let color = Color(light: 0x8A5A2B, dark: 0xF3DFAE)
        for route in routeBook.routes(state, with: corner) {
            var path = Path()
            path.addLines(route.map(point))
            context.stroke(path, with: .color(color.opacity(ghost == nil ? 0.5 : 0.85)),
                           style: StrokeStyle(lineWidth: unit * 0.13, lineCap: .round, lineJoin: .round, dash: [0.01, unit * 0.42]))
        }
    }

    // MARK: Torres

    private func drawTowers(_ context: GraphicsContext) {
        for tower in state.towers {
            switch tower.kind {
            case .slingshot, .sprinkler:
                // Um leve recuo logo depois do tiro.
                let since = Int((tower.stats.interval * 60).rounded()) - tower.cooldown
                let kick = tower.cooldown > 0 && since < 7 ? 0.08 * Double(7 - since) / 7 : 0
                let away = Place(cos(tower.angle), sin(tower.angle)) * -kick
                stamp(.head(tower.kind, level: tower.level), context, at: tower.center + away, turn: tower.angle)
            case .racket:
                stamp(.head(.racket, level: tower.level), context, at: tower.center, turn: tower.angle)
            case .slipper:
                // A chinelada: cresce e gira no golpe.
                let since = 60 - tower.cooldown
                let slap = tower.cooldown > 0 && since < 12 ? sin(Double(since) / 12 * .pi) : 0
                stamp(.head(.slipper, level: tower.level), context, at: tower.center, turn: slap * 0.5, size: 1 + slap * 0.28)
            case .jackfruit, .popsicle, .herb: break
            }
        }
    }

    private func drawSelection(_ context: GraphicsContext) {
        if let cursor {
            let rect = CGRect(x: Double(cursor.column) * unit, y: Double(cursor.row) * unit, width: 2 * unit, height: 2 * unit)
            context.stroke(Path(roundedRect: rect, cornerRadius: unit * 0.25), with: .color(.white),
                           style: StrokeStyle(lineWidth: 2.5, dash: [6, 4]))
        }
        guard let selection, let tower = state.tower(selection) else { return }
        let rect = CGRect(x: Double(tower.corner.column) * unit, y: Double(tower.corner.row) * unit, width: 2 * unit, height: 2 * unit)
        context.stroke(Path(roundedRect: rect, cornerRadius: unit * 0.28), with: .color(.white), lineWidth: 3)
        drawReach(context, tower.center, tower.stats.range)
    }

    private func drawReach(_ context: GraphicsContext, _ center: Place, _ radius: Double) {
        guard radius > 0 else { return }
        context.fill(ellipse(center, radius), with: .color(.white.opacity(0.16)))
        context.stroke(ellipse(center, radius), with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
    }

    private func drawGhost(_ context: GraphicsContext) {
        guard let ghost else { return }
        let corner = Place(Double(ghost.corner.column), Double(ghost.corner.row))
        let isAllowed = ghost.refusal == nil
        let rect = CGRect(x: corner.x * unit, y: corner.y * unit, width: 2 * unit, height: 2 * unit)
        let color = isAllowed ? Ink.hex(0x3FA35B) : Ink.hex(0xD8493F)
        if ghost.refusal != .outside {
            if isAllowed || ghost.refusal == .poor {
                var pale = context
                pale.opacity = isAllowed ? 0.85 : 0.45
                let pen = pen(pale, at: corner + Place(1, 1))
                TowerArt.base(ghost.kind, level: 1, with: pen)
                TowerArt.head(ghost.kind, level: 1, with: TowerArt.turns(ghost.kind) ? pen.turned(-90) : pen)
                drawReach(context, corner + Place(1, 1), ghost.kind.stats(level: 1).range)
            }
            context.fill(Path(roundedRect: rect, cornerRadius: unit * 0.28), with: .color(color.opacity(isAllowed ? 0.12 : 0.42)))
            context.stroke(Path(roundedRect: rect, cornerRadius: unit * 0.28), with: .color(color), lineWidth: 2.5)
        }
        // Em cima de uma torre o vermelho basta: clicar ali a escolhe.
        guard let refusal = ghost.refusal, refusal != .occupied else { return }
        let text = context.resolve(Text(refusal.message).font(.callout.weight(.semibold)).foregroundStyle(.white))
        let size = text.measure(in: CGSize(width: 400, height: 60))
        let width = Double(Field.columns) * unit
        let x = min(max(rect.midX, size.width / 2 + 10), width - size.width / 2 - 10)
        let y = rect.minY > size.height + 18 ? rect.minY - size.height / 2 - 10 : rect.maxY + size.height / 2 + 10
        let box = CGRect(x: x - size.width / 2 - 8, y: y - size.height / 2 - 4, width: size.width + 16, height: size.height + 8)
        context.fill(Path(roundedRect: box, cornerRadius: 8), with: .color(Ink.hex(0x9E2B25)))
        context.draw(text, at: CGPoint(x: x, y: y))
    }

    // MARK: Bichos

    private func place(of critter: Critter) -> Place {
        critter.position + critter.heading * (critter.stats.speed * critter.affliction.speedFactor / 60 * ahead)
    }

    private func step(of critter: Critter, _ pace: Double) -> Int {
        critter.affliction.isStunned ? 0 : Int(Double(state.tick + critter.id * 7) * pace / 60) % 2
    }

    private func drawWalkers(_ context: GraphicsContext) {
        var shade = Path()
        for critter in state.critters where !critter.stats.isFlying {
            let place = place(of: critter)
            shade.addPath(ellipse(place + Place(0.03, 0.08), critter.stats.radius * 1.05))
        }
        context.fill(shade, with: .color(.black.opacity(0.18)))
        for critter in state.critters where !critter.stats.isFlying {
            let place = place(of: critter)
            stamp(.critter(critter.kind, step: step(of: critter, 5 * critter.stats.speed)), context, at: place,
                  turn: atan2(critter.heading.y, critter.heading.x))
            drawAffliction(critter, at: place, context)
        }
    }

    private func drawFliers(_ context: GraphicsContext) {
        for critter in state.critters where critter.stats.isFlying {
            let place = place(of: critter)
            let sway = sin(Double(state.tick + critter.id * 13) / 14) * 0.12
            let shift = Place(critter.heading.y, critter.heading.x) * sway
            context.fill(ellipse(place + shift + Place(0.22, 0.5), 0.22), with: .color(.black.opacity(0.16)))
            stamp(.critter(critter.kind, step: step(of: critter, 24)), context, at: place + shift, turn: atan2(critter.heading.y, critter.heading.x), size: 1.12)
            drawAffliction(critter, at: place + shift, context)
        }
    }

    private func drawAffliction(_ critter: Critter, at place: Place, _ context: GraphicsContext) {
        let radius = critter.stats.radius
        if critter.affliction.isSlowed {
            context.fill(ellipse(place, radius * 1.15), with: .color(Ink.ice.opacity(0.42)))
            context.stroke(ellipse(place, radius * 1.15), with: .color(.white.opacity(0.8)), lineWidth: 1)
        }
        if critter.affliction.isStunned {
            for step in 0..<3 {
                let angle = Double(state.tick) / 9 + Double(step) * 2.1
                context.fill(ellipse(place + Place(cos(angle), sin(angle)) * (radius + 0.08), 0.07), with: .color(Ink.yellow))
            }
        }
    }

    /// Barras de vida só em quem está ferido, agrupadas em poucos traços.
    private func drawBars(_ context: GraphicsContext) {
        var back = Path(), front = Path()
        for critter in state.critters where critter.health < critter.maxHealth && critter.health > 0 {
            let place = place(of: critter)
            let radius = critter.stats.radius
            let width = (0.4 + radius * 0.9) * unit, height = max(3, 0.1 * unit)
            let x = place.x * unit - width / 2, y = (place.y - radius - 0.28) * unit
            back.addRect(CGRect(x: x - 1, y: y - 1, width: width + 2, height: height + 2))
            front.addRect(CGRect(x: x, y: y, width: width * critter.health / critter.maxHealth, height: height))
        }
        context.fill(back, with: .color(.black.opacity(0.6)))
        context.fill(front, with: .color(Ink.hex(0xF0604D)))
    }

    // MARK: Tiros e efeitos

    private func drawShots(_ context: GraphicsContext) {
        for shot in state.shots {
            let fraction = shot.fraction(ahead: ahead)
            let place = shot.origin.mixed(with: shot.aim, fraction)
            let run = shot.aim - shot.origin
            switch shot.look {
            case .pebble:
                context.fill(ellipse(place, 0.12), with: .color(Ink.dark))
                context.fill(ellipse(place + Place(-0.03, -0.03), 0.06), with: .color(Ink.steel))
            case .water:
                let pen = pen(context, at: place, turn: atan2(run.y, run.x))
                pen.oval(0, 0, 0.42, 0.15, Ink.water)
                pen.oval(0.06, -0.01, 0.22, 0.07, .white.opacity(0.9))
            case .ice:
                let pen = pen(context, at: place, turn: Double(shot.age) / 6)
                pen.box(0, 0, 0.26, 0.26, Ink.ice, round: 0.05)
                pen.box(0, 0, 0.14, 0.14, .white, round: 0.03)
            case .jackfruit:
                // A jaca sobe: a sombra fica no chão e o desenho cresce no meio do voo.
                let lift = 4 * fraction * (1 - fraction)
                context.fill(ellipse(place + Place(0.1, 0.12), 0.2), with: .color(.black.opacity(0.2)))
                let pen = pen(context, at: place - Place(0, lift * 0.9), turn: Double(shot.age) / 9)
                TowerArt.jackfruit(0, 0, 0.36 * (1 + lift * 0.5), with: pen)
            }
        }
    }

    private func draw(_ effect: Effect, _ context: GraphicsContext) {
        let t = min(1, (Double(effect.age) + ahead) / Double(effect.life))
        let fade = 1 - t
        let place = effect.position
        func ring(_ radius: Double, _ color: Color, _ width: Double) {
            context.stroke(ellipse(place, radius), with: .color(color.opacity(fade)), lineWidth: width * unit)
        }
        func burst(_ count: Int, _ reach: Double, _ size: Double, _ color: Color) {
            var dots = Path()
            for step in 0..<count {
                let angle = Double(step) * 6.283 / Double(count) + place.x
                dots.addPath(ellipse(place + Place(cos(angle), sin(angle)) * (reach * (0.3 + 0.7 * t)), size * (1 - t * 0.5)))
            }
            context.fill(dots, with: .color(color.opacity(fade)))
        }
        switch effect.look {
        case .coins:
            context.draw(
                Text("+\(Int(effect.size))").font(.system(size: max(10, unit * 0.44), weight: .bold, design: .rounded))
                    .foregroundStyle(Color(light: 0x6B4A00, dark: 0xFFE08A).opacity(min(1, fade * 2))),
                at: CGPoint(x: place.x * unit, y: (place.y - 0.5 - t * 0.7) * unit))
        case .splat:
            context.fill(ellipse(place, effect.size * (0.5 + 0.5 * t)), with: .color(Ink.jack.opacity(0.45 * fade)))
            burst(8, effect.size, 0.13, Ink.yellow)
        case .frost:
            context.fill(ellipse(place, effect.size * (0.5 + 0.5 * t)), with: .color(Ink.ice.opacity(0.6 * fade)))
            ring(effect.size * (0.5 + 0.5 * t), .white, 0.06)
        case .slap:
            ring(effect.size * (0.45 + 0.55 * t), .white, 0.14)
            ring(effect.size * (0.3 + 0.5 * t), Ink.yellow, 0.07)
        case .shock:
            var path = Path()
            let side = Place(-(effect.end - place).y, (effect.end - place).x).direction
            path.move(to: point(place))
            for step in 1..<6 {
                let jitter = Double((effect.age * 7 + step * 5) % 9 - 4) * 0.05
                path.addLine(to: point(place.mixed(with: effect.end, Double(step) / 6) + side * jitter))
            }
            path.addLine(to: point(effect.end))
            context.stroke(path, with: .color(Ink.hex(0x7FD4FF).opacity(0.8 * fade)), lineWidth: unit * 0.15)
            context.stroke(path, with: .color(.white.opacity(fade)), lineWidth: unit * 0.05)
        case .fall:
            context.fill(ellipse(place, effect.size * (0.8 + 0.3 * t)), with: .color(Ink.hex(0x8FA94A).opacity(0.5 * fade)))
            burst(6, effect.size + 0.35, 0.08, Ink.hex(0x8FA94A))
        case .poof: burst(9, 1.35, 0.2, Ink.hex(0xE9DCC0))
        case .upgrade:
            burst(8, 1.4, 0.1, Ink.gold)
            ring(0.9 + 0.5 * t, Ink.gold, 0.1)
        case .leak:
            context.fill(ellipse(place, 0.5 + t), with: .color(Ink.red.opacity(0.45 * fade)))
            ring(0.5 + t * 1.3, Ink.red, 0.14)
        }
    }
}
