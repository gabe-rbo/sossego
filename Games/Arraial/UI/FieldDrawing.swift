import ArraialRules
import DefenseKit
import SuiteUI
import SwiftUI

/// Tudo o que se move em uma posição. `ahead` é a fração do próximo passo.
@MainActor
struct FieldDrawing {
    let state: ArraialState
    let ahead: Double
    let unit: CGFloat
    let sprites: SpriteBook
    /// Ponto de construção escolhido.
    let selection: Int?
    /// Círculo de alcance a mostrar: centro e raio.
    let reach: (center: Place, radius: Double)?
    /// Ordem que espera um lugar no campo.
    let aim: Aim?
    let aimPlace: Place?

    private func point(_ place: Place, lift: Double = 0) -> CGPoint {
        CGPoint(x: place.x * unit, y: (place.y - lift) * unit)
    }

    private func ellipse(_ place: Place, _ radius: Double, flat: Double = 1) -> Path {
        Path(ellipseIn: CGRect(x: (place.x - radius) * unit, y: (place.y - radius * flat) * unit,
                               width: radius * 2 * unit, height: radius * 2 * flat * unit))
    }

    func draw(_ context: inout GraphicsContext) {
        let stage = state.stage
        if let reach {
            context.fill(ellipse(reach.center, reach.radius), with: .color(.white.opacity(0.16)))
            context.stroke(ellipse(reach.center, reach.radius), with: .color(.white.opacity(0.85)),
                           style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
        }
        if let selection { drawSelection(&context, stage.spots[selection]) }
        drawRallies(&context)
        drawSerpents(&context, stage)
        drawFigures(&context, stage)
        drawFliers(&context, stage)
        drawShots(&context)
        for bolt in state.bolts {
            context.stroke(ellipse(bolt.position, 0.35, flat: 0.6), with: .color(Ink.spark), lineWidth: 2)
        }
        for effect in state.effects { draw(effect, &context) }
        drawBars(&context)
        drawAim(&context)
    }

    private func drawSelection(_ context: inout GraphicsContext, _ spot: Place) {
        context.stroke(ellipse(spot, 0.8, flat: 0.72), with: .color(.white), lineWidth: 3)
        context.stroke(ellipse(spot, 0.86, flat: 0.72), with: .color(Theme.selection), lineWidth: 2)
    }

    /// A bandeira de reunião do quartel escolhido.
    private func drawRallies(_ context: inout GraphicsContext) {
        guard let selection, let tower = state.towers[selection], tower.kind == .barracks else { return }
        let pen = pen(context, at: tower.rally)
        pen.oval(0, 0, 0.3, 0.14, .black.opacity(0.25))
        pen.line([(0, 0), (0, -0.7)], 0.05, Ink.darkWood)
        pen.shape([(0, -0.7), (0.4, -0.56), (0, -0.4)], Ink.blue)
    }

    private func pen(_ context: GraphicsContext, at place: Place, lift: Double = 0) -> Pen {
        var local = context
        local.translateBy(x: place.x * unit, y: (place.y - lift) * unit)
        return Pen(context: local, unit: unit)
    }

    // MARK: Figuras

    /// Desenha uma figura com os pés em `place`.
    private func stamp(
        _ key: SpriteBook.Key, _ context: GraphicsContext, at place: Place, lift: Double = 0,
        facingLeft: Bool = false, angle: Angle = .zero, squash: Double = 1, opacity: Double = 1
    ) {
        var local = context
        local.translateBy(x: place.x * unit, y: (place.y - lift) * unit)
        if angle != .zero { local.rotate(by: angle) }
        if facingLeft || squash != 1 { local.scaleBy(x: (facingLeft ? -1 : 1) / squash.squareRoot(), y: squash) }
        if opacity < 1 { local.opacity = opacity }
        let side = SpriteBook.side * unit
        local.draw(sprites.image(key), in: CGRect(x: -side / 2, y: -SpriteBook.ground * unit, width: side, height: side))
    }

    private func drawFigures(_ context: inout GraphicsContext, _ stage: Stage) {
        enum Item { case tower(Int), enemy(Int), fighter(Int) }
        var items: [(y: Double, item: Item)] = []
        items.reserveCapacity(state.enemies.count + state.fighters.count + state.towers.count)
        for spot in state.towers.indices where state.towers[spot] != nil { items.append((stage.spots[spot].y + 0.1, .tower(spot))) }
        for index in state.enemies.indices where !state.enemies[index].stats.isFlying && state.enemies[index].kind != .boitata {
            items.append((state.enemies[index].position.y, .enemy(index)))
        }
        for index in state.fighters.indices where state.fighters[index].isStanding {
            items.append((state.fighters[index].position.y, .fighter(index)))
        }
        items.sort { $0.y < $1.y }
        for item in items {
            switch item.item {
            case .tower(let spot): draw(state.towers[spot]!, at: stage.spots[spot], context)
            case .enemy(let index): draw(state.enemies[index], stage, context)
            case .fighter(let index): draw(state.fighters[index], context)
            }
        }
    }

    private func draw(_ tower: Tower, at spot: Place, _ context: GraphicsContext) {
        // Um leve recuo logo depois do tiro.
        let total = Int(tower.stats(state.options.talents).interval * 60)
        let since = total - tower.cooldown
        let kick = tower.kind != .barracks && tower.cooldown > 0 && since < 9 ? 1 - 0.05 * Double(9 - since) / 9 : 1
        stamp(.tower(tower.kind, level: tower.level, path: tower.path), context, at: spot, squash: kick,
              opacity: tower.blindTicks > 0 ? 0.55 : 1)
        guard tower.blindTicks > 0 else { return }
        let pen = pen(context, at: spot, lift: 1.5)
        for step in 0..<3 {
            let angle = Double(state.tick) / 20 + Double(step) * 2.1
            pen.oval(cos(angle) * 0.4, sin(angle) * 0.15, 0.16, 0.16, Ink.fire)
        }
    }

    private func facesLeft(_ heading: Place) -> Bool { heading.x < -0.05 }

    private func draw(_ enemy: Enemy, _ stage: Stage, _ context: GraphicsContext) {
        let stats = enemy.stats
        let heading = stage.routes[enemy.route].heading(at: enemy.distance)
        var place = enemy.position
        let isMoving = !enemy.isHeld && !enemy.affliction.isStunned
        if isMoving { place += heading * (stats.speed * enemy.affliction.speedFactor / 60 * ahead) }
        let beat = Double(state.tick + enemy.id * 7) * stats.speed * 0.17
        let hop = isMoving ? abs(sin(beat)) * (enemy.kind == .saci ? 0.18 : 0.05) : 0
        // Quem luta avança o corpo no golpe.
        let lunge = enemy.isHeld && enemy.cooldown > 48 ? 8.0 : 0
        let left = facesLeft(heading)
        stamp(.enemy(enemy.kind, step: isMoving && sin(beat) > 0 ? 0 : 1), context, at: place, lift: hop,
              facingLeft: left, angle: .degrees(lunge * (left ? -1 : 1)))
        drawAfflictions(enemy, at: place, lift: stats.radius * 2 + 0.35, context)
    }

    private func drawFliers(_ context: inout GraphicsContext, _ stage: Stage) {
        for enemy in state.enemies where enemy.stats.isFlying {
            let heading = stage.routes[enemy.route].heading(at: enemy.distance)
            let place = enemy.position + heading * (enemy.stats.speed * enemy.affliction.speedFactor / 60 * ahead)
            context.fill(ellipse(place, 0.22, flat: 0.4), with: .color(.black.opacity(0.2)))
            let beat = Double(state.tick + enemy.id * 5) / 60
            let lift = 0.85 + sin(beat * 4) * 0.08
            let step = Int(beat * (enemy.kind == .morcego ? 12 : 6)) % 2
            stamp(.enemy(enemy.kind, step: step), context, at: place, lift: lift, facingLeft: facesLeft(heading))
            drawAfflictions(enemy, at: place, lift: lift + 0.4, context)
        }
    }

    /// O corpo do Boitatá segue o caminho que a cabeça fez.
    private func drawSerpents(_ context: inout GraphicsContext, _ stage: Stage) {
        for enemy in state.enemies where enemy.kind == .boitata {
            let route = stage.routes[enemy.route]
            let wave = Double(state.tick) / 14
            for step in (1...16).reversed() {
                let distance = enemy.distance - Double(step) * 0.3
                guard distance > 0 else { continue }
                let place = route.point(at: distance, offset: sin(wave - Double(step) * 0.6) * 0.16)
                let size = 0.46 - Double(step) * 0.02
                context.fill(ellipse(place + Place(0, 0.1), size * 1.05), with: .color(.black.opacity(0.16)))
                context.fill(ellipse(place, size), with: .color(step.isMultiple(of: 2) ? Ink.fire : Ink.ember))
                context.fill(ellipse(place + Place(-0.05, -0.08), size * 0.45), with: .color(Ink.gold.opacity(0.8)))
            }
            let heading = route.heading(at: enemy.distance)
            stamp(.enemy(.boitata, step: state.tick / 12 % 2), context, at: enemy.position,
                  angle: .radians(atan2(heading.y, heading.x)))
        }
    }

    private func drawAfflictions(_ enemy: Enemy, at place: Place, lift: Double, _ context: GraphicsContext) {
        let affliction = enemy.affliction
        guard affliction.isStunned || affliction.isPoisoned || affliction.isWeakened || affliction.isSlowed else { return }
        let pen = pen(context, at: place, lift: lift)
        if affliction.isStunned {
            for step in 0..<3 {
                let angle = Double(state.tick) / 9 + Double(step) * 2.1
                pen.oval(cos(angle) * 0.22, sin(angle) * 0.07, 0.1, 0.1, Ink.gold)
            }
        } else if affliction.isPoisoned {
            pen.oval(-0.12, 0.02, 0.1, 0.12, Ink.hex(0x7CCB4A))
            pen.oval(0.02, -0.06, 0.08, 0.1, Ink.hex(0x7CCB4A))
        }
        if affliction.isWeakened { pen.shape([(0.14, -0.12), (0.3, -0.12), (0.22, 0.06)], Ink.hex(0xC9A8F0)) }
        if affliction.isSlowed {
            pen.context.stroke(Path(ellipseIn: pen.rect(0, lift + 0.02, 0.6, 0.24)), with: .color(Ink.straw), lineWidth: 1.5)
        }
    }

    private func draw(_ fighter: Fighter, _ context: GraphicsContext) {
        let foe = fighter.target >= 0 ? state.enemies.first { $0.id == fighter.target } : nil
        let goal = foe?.position ?? fighter.home
        let left = goal.x < fighter.position.x - 0.05
        let isWalking = fighter.position.distance(to: fighter.home) > 0.05 && (foe == nil || fighter.isMarching)
        let beat = Double(state.tick + fighter.id * 11) * 0.28
        let look: FighterArt.Look = switch fighter.role {
        case .hero: state.hero.kind == .caipora ? .caipora : .jaci
        case .villager: .villager
        case .soldier(let spot, _):
            switch state.towers[spot]?.path {
            case .cowhands: .cowhand
            case .capoeira: .capoeira
            default: .guardsman(level: min(3, state.towers[spot]?.level ?? 1))
            }
        }
        let lunge = foe != nil && fighter.cooldown > fighter.interval - 10 ? 14.0 : 0
        if fighter.isHero {
            context.stroke(ellipse(fighter.position, 0.46, flat: 0.42), with: .color(Ink.gold), lineWidth: 2)
        }
        stamp(.fighter(look, step: isWalking && sin(beat) > 0 ? 0 : 1), context, at: fighter.position,
              lift: isWalking ? abs(sin(beat)) * 0.06 : 0, facingLeft: left, angle: .degrees(left ? -lunge : lunge))
    }

    /// Barras de vida só em quem está ferido, agrupadas em poucos traços.
    private func drawBars(_ context: inout GraphicsContext) {
        var back = Path(), foes = Path(), friends = Path()
        func bar(_ place: Place, _ lift: Double, _ width: Double, _ fraction: Double, _ fill: inout Path) {
            let origin = point(place, lift: lift)
            let (w, h) = (width * unit, max(3, 0.1 * unit))
            back.addRect(CGRect(x: origin.x - w / 2 - 1, y: origin.y - 1, width: w + 2, height: h + 2))
            fill.addRect(CGRect(x: origin.x - w / 2, y: origin.y, width: w * min(1, max(0, fraction)), height: h))
        }
        for enemy in state.enemies where enemy.health < enemy.maxHealth {
            let stats = enemy.stats
            bar(enemy.position, stats.isFlying ? 1.35 : stats.isBoss ? 2.0 : stats.radius * 2.4 + 0.42,
                0.5 + stats.radius * 0.8, enemy.health / enemy.maxHealth, &foes)
        }
        for fighter in state.fighters where fighter.isStanding && fighter.health < fighter.maxHealth {
            bar(fighter.position, fighter.isHero ? 1.4 : 1.0, fighter.isHero ? 0.8 : 0.5,
                fighter.health / fighter.maxHealth, &friends)
        }
        context.fill(back, with: .color(.black.opacity(0.65)))
        context.fill(foes, with: .color(Ink.hex(0xF0604D)))
        context.fill(friends, with: .color(Ink.hex(0x7ADB7F)))
    }

    // MARK: Tiros e efeitos

    private func drawShots(_ context: inout GraphicsContext) {
        for shot in state.shots {
            let fraction = shot.fraction(ahead: ahead)
            var place = shot.origin.mixed(with: shot.aim, fraction)
            // Bombas, foguetes e flechas sobem em arco.
            let arc = switch shot.look {
            case .bomb: 1.9
            case .rocket: 1.1
            case .arrow, .heavyArrow: 0.25
            default: 0.0
            }
            place.y -= arc * 4 * fraction * (1 - fraction)
            let run = shot.aim - shot.origin
            let angle = atan2(run.y - arc * 4 * (1 - 2 * fraction), run.x)
            var local = context
            local.translateBy(x: place.x * unit, y: place.y * unit)
            local.rotate(by: .radians(angle))
            let pen = Pen(context: local, unit: unit)
            switch shot.look {
            case .arrow, .heavyArrow:
                let size = shot.look == .heavyArrow ? 1.4 : 1
                pen.line([(-0.22 * size, 0), (0.12 * size, 0)], 0.045 * size, Ink.darkWood)
                pen.shape([(0.1 * size, -0.07 * size), (0.26 * size, 0), (0.1 * size, 0.07 * size)], Ink.lime)
            case .dart: pen.line([(-0.13, 0), (0.13, 0)], 0.05, Ink.hex(0x9BE060))
            case .spark:
                pen.glow(0, 0, 0.3, Ink.hex(0x9ED3FF))
                pen.oval(0, 0, 0.17, 0.17, .white)
            case .prayer:
                pen.glow(0, 0, 0.38, Ink.hex(0xC79CF5))
                pen.oval(0, 0, 0.2, 0.2, .white)
            case .bomb:
                pen.oval(0, 0, 0.28, 0.28, Ink.dark)
                pen.oval(-0.13, -0.08, 0.1, 0.1, Ink.fire)
            case .rocket:
                pen.glow(-0.24, 0, 0.26, Ink.fire)
                pen.line([(-0.16, 0), (0.12, 0)], 0.13, Ink.red)
                pen.shape([(0.1, -0.09), (0.28, 0), (0.1, 0.09)], Ink.lime)
            }
        }
    }

    private func draw(_ effect: Effect, _ context: inout GraphicsContext) {
        let t = min(1, (Double(effect.age) + ahead) / Double(effect.life))
        let fade = 1 - t
        let pen = pen(context, at: effect.position)
        func ring(_ radius: Double, _ color: Color, _ width: Double = 0.09, flat: Double = 0.7) {
            context.stroke(ellipse(effect.position, radius, flat: flat), with: .color(color.opacity(fade)), lineWidth: width * unit)
        }
        switch effect.look {
        case .coins:
            pen.oval(-0.18, -0.7 - t * 0.6, 0.18, 0.18, Ink.gold.opacity(min(1, fade * 2)))
            context.draw(
                Text("+\(Int(effect.size))").font(.system(size: max(10, unit * 0.36), weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(min(1, fade * 2))),
                at: CGPoint(x: (effect.position.x + 0.16) * unit, y: (effect.position.y - 0.7 - t * 0.6) * unit))
        case .blast:
            let radius = effect.size * (0.5 + 0.5 * t)
            context.fill(ellipse(effect.position, radius, flat: 0.8), with: .color(Ink.fire.opacity(0.55 * fade)))
            context.fill(ellipse(effect.position, radius * 0.55, flat: 0.8), with: .color(Ink.spark.opacity(fade)))
        case .zap:
            var path = Path()
            let (from, to) = (effect.position, effect.end)
            let side = Place(-(to - from).y, (to - from).x).direction
            path.move(to: point(from))
            for step in 1..<6 {
                let jitter = Double((effect.age * 7 + step * 5) % 9 - 4) * 0.045
                path.addLine(to: point(from.mixed(with: to, Double(step) / 6) + side * jitter))
            }
            path.addLine(to: point(to))
            context.stroke(path, with: .color(Ink.gold.opacity(0.7 * fade)), lineWidth: unit * 0.14)
            context.stroke(path, with: .color(.white.opacity(fade)), lineWidth: unit * 0.05)
        case .quake: ring(effect.size * t, Ink.darkWood, 0.16); ring(effect.size * t * 0.7, Ink.straw, 0.08)
        case .heal: ring(effect.size * t, Ink.hex(0x8BE07A))
        case .bolt:
            let place = effect.position
            context.fill(ellipse(place, effect.size, flat: 0.6), with: .color(Ink.spark.opacity(0.6 * fade)))
            pen.shape([(0.25, -7), (-0.28, -2.6), (0.02, -2.7), (-0.12, 0), (0.34, -3.2), (0.06, -3.1), (0.5, -7)],
                      .white.opacity(fade))
            pen.shape([(0.32, -7), (-0.16, -2.75), (0.08, -2.82), (-0.08, -0.4), (0.24, -3.05), (0, -2.95), (0.42, -7)],
                      Ink.gold.opacity(fade))
        case .whistle: for shift in [0.0, 0.2, 0.4] where t > shift { ring(effect.size * (t - shift) / (1 - shift), .white, 0.07) }
        case .levelUp:
            for step in 0..<6 {
                let angle = Double(step) * 1.05
                pen.oval(cos(angle) * 0.6, -0.3 - t * 1.1 + sin(angle) * 0.2, 0.11, 0.11, Ink.gold.opacity(fade))
            }
            ring(0.5 + 0.4 * t, Ink.gold)
        case .fall:
            for step in 0..<5 {
                let angle = Double(step) * 1.26 + 0.4
                pen.oval(cos(angle) * effect.size * (0.6 + t * 1.6), -0.2 + sin(angle) * effect.size * (0.4 + t),
                         0.26 * fade, 0.26 * fade, .white.opacity(0.75 * fade))
            }
        case .poof:
            for step in 0..<7 {
                let angle = Double(step) * 0.9
                pen.oval(cos(angle) * effect.size * (0.4 + 0.5 * t), sin(angle) * effect.size * (0.25 + 0.3 * t),
                         0.5 * fade, 0.4 * fade, Ink.lime.opacity(0.8 * fade))
            }
        case .glare:
            if effect.end != effect.position {
                var beam = Path()
                beam.move(to: point(effect.position))
                beam.addLine(to: point(effect.end, lift: 0.6))
                context.stroke(beam, with: .color(Ink.spark.opacity(0.7 * fade)), lineWidth: unit * 0.3 * fade)
            }
            ring(effect.size * t, Ink.spark, 0.12)
        case .spin: ring(effect.size, Ink.lime, 0.1)
        case .critical:
            for step in 0..<4 {
                let angle = Double(step) * .pi / 2 + 0.78
                pen.line([(cos(angle) * 0.2, -0.3 + sin(angle) * 0.2), (cos(angle) * 0.5, -0.3 + sin(angle) * 0.5)],
                         0.07 * fade, Ink.gold.opacity(fade))
            }
        case .leak: ring(0.4 + t, Ink.red, 0.14)
        }
    }

    // MARK: Mira

    private func drawAim(_ context: inout GraphicsContext) {
        guard let aim, let place = aimPlace else { return }
        let isValid = aim.isValid(place, in: state)
        let radius = switch aim {
        case .storm: ArraialState.stormRadius + 0.4
        case .militia, .rally: 0.8
        case .hero: 0.45
        }
        let color = isValid ? Color.white : Ink.red
        context.fill(ellipse(place, radius, flat: aim == .storm ? 1 : 0.7), with: .color(color.opacity(0.22)))
        context.stroke(ellipse(place, radius, flat: aim == .storm ? 1 : 0.7), with: .color(color), lineWidth: 2)
        if !isValid {
            // Um X, para não depender só da cor.
            let pen = pen(context, at: place)
            pen.line([(-0.22, -0.22), (0.22, 0.22)], 0.09, Ink.red)
            pen.line([(-0.22, 0.22), (0.22, -0.22)], 0.09, Ink.red)
        }
    }
}

/// Uma ordem que ainda precisa de um lugar no campo.
enum Aim: Equatable {
    case storm, militia, hero, rally(spot: Int)

    func input(at place: Place) -> ArraialInput {
        switch self {
        case .storm: .storm(place)
        case .militia: .militia(place)
        case .hero: .moveHero(place)
        case .rally(let spot): .setRally(spot: spot, place)
        }
    }

    func isValid(_ place: Place, in state: ArraialState) -> Bool {
        switch self {
        case .storm, .hero: true
        case .militia: (state.stage.nearestPath(to: place)?.gap ?? 9) < 1.6
        case .rally(let spot): state.rally(for: spot, near: place) != nil
        }
    }

    var prompt: String {
        switch self {
        case .storm: "Escolha onde o temporal cai"
        case .militia: "Escolha um trecho do caminho para o mutirão"
        case .hero: "Escolha aonde o herói vai"
        case .rally: "Escolha onde a guarda espera"
        }
    }
}
