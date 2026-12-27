import DefenseKit
import SuiteUI
import SwiftUI
import XepaRules

/// Um quadro do campo, com o herói sempre no meio.
@MainActor
struct FieldDrawing {
    let state: XepaState
    /// Fração do próximo passo que já passou.
    let ahead: Double
    let unit: CGFloat
    let isDark: Bool
    let sprites: SpriteBook

    private var camera: Place {
        let hero = state.hero
        return hero.isWalking ? hero.position + hero.heading * (state.power.speed / 60 * ahead) : hero.position
    }

    func draw(_ context: GraphicsContext, _ size: CGSize) {
        let camera = camera
        let half = Place(size.width / unit / 2, size.height / unit / 2)
        func screen(_ place: Place) -> CGPoint {
            CGPoint(x: (place.x - camera.x + half.x) * unit, y: (place.y - camera.y + half.y) * unit)
        }
        func sees(_ place: Place, _ margin: Double) -> Bool {
            abs(place.x - camera.x) < half.x + margin && abs(place.y - camera.y) < half.y + margin
        }
        // Cada figura é resolvida uma vez por quadro, e não uma vez por bichado.
        var resolved: [SpriteBook.Key: GraphicsContext.ResolvedImage] = [:]
        func stamp(_ key: SpriteBook.Key, at place: Place, scale: Double = 1, in target: GraphicsContext? = nil) {
            let image: GraphicsContext.ResolvedImage
            if let known = resolved[key] { image = known } else {
                image = context.resolve(sprites.image(key))
                resolved[key] = image
            }
            let point = screen(place), side = key.side * scale * unit
            (target ?? context).draw(image, in: CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side))
        }
        func circle(_ center: Place, _ radius: Double) -> Path {
            let point = screen(center), r = radius * unit
            return Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: 2 * r, height: 2 * r))
        }

        // O chão e o que se espalha nele param na parede.
        let venue = state.options.venue
        var floor = context
        if venue.bounds.x != nil || venue.bounds.y != nil {
            drawTiles(camera, half, { _, _ in .wall(venue, isDark: isDark) }) { stamp($0, at: $1) }
            let reach = Place(min(venue.bounds.x ?? .infinity, abs(camera.x) + half.x + 1), min(venue.bounds.y ?? .infinity, abs(camera.y) + half.y + 1))
            let (low, high) = (screen(Place(-reach.x, -reach.y)), screen(reach))
            floor.clip(to: Path(CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)))
        }
        drawTiles(camera, half, { .ground(venue, variant: Ground.variant($0, $1), isDark: isDark) }) { stamp($0, at: $1, in: floor) }
        drawAwnings(context, camera, half, screen)

        for puddle in state.puddles where sees(puddle.position, puddle.radius) {
            let fade = min(1, Double(puddle.age) / 8, Double(puddle.life - puddle.age) / 20)
            let shape = circle(puddle.position, puddle.radius * (0.7 + 0.3 * min(1, Double(puddle.age) / 8)))
            floor.fill(shape, with: .color(Ink.oil.opacity(0.55 * fade)))
            floor.stroke(shape, with: .color(Ink.darkStraw.opacity(0.9 * fade)), lineWidth: 0.07 * unit)
            for step in 0..<4 {
                let beat = Double((puddle.age + step * 11) % 40) / 40
                let spot = puddle.position + Place([0.4, -0.45, 0.1, -0.2][step], [0.2, -0.1, -0.5, 0.45][step]) * puddle.radius
                context.stroke(circle(spot, 0.08 + beat * 0.16), with: .color(Ink.white.opacity((1 - beat) * fade)), lineWidth: 0.04 * unit)
            }
        }
        for seed in state.seeds where sees(seed.position, 0.4) { stamp(.seed(seed.value < 4 ? 0 : seed.value < 16 ? 1 : 2), at: seed.position, scale: 1.35) }
        let bob = Double(state.tick % 60 < 30 ? state.tick % 30 : 30 - state.tick % 30) / 30 * 0.12
        for item in state.pickups where sees(item.position, 1) {
            if item.kind == .crate { context.fill(circle(item.position, 0.95), with: .color(Ink.yellow.opacity(0.35))) }
            stamp(.pickup(item.kind), at: item.position - Place(0, item.kind == .coin ? 0 : bob), scale: 1.25)
        }
        if let radius = state.shoutRadius {
            context.stroke(circle(camera, radius), with: .color(Ink.red.opacity(0.35)),
                           style: StrokeStyle(lineWidth: 0.06 * unit, dash: [0.3 * unit, 0.25 * unit]))
        }

        // Quem está mais embaixo cobre quem está mais acima.
        var isHeroDrawn = false
        let visible = state.mobs.filter { sees($0.position, $0.radius + 0.5) }.sorted { $0.position.y < $1.position.y }
        for mob in visible {
            if !isHeroDrawn, mob.position.y > state.hero.position.y {
                drawHero(at: camera, stamp)
                isHeroDrawn = true
            }
            drawMob(mob, context, screen, circle, stamp)
        }
        if !isHeroDrawn { drawHero(at: camera, stamp) }

        for place in state.coconuts(ahead: ahead) { stamp(.coconut, at: place + camera - state.hero.position) }
        for shot in state.missiles where sees(shot.position, 1.5) { drawMissile(shot, context, screen, circle, stamp) }
        for effect in state.effects where sees(effect.position, effect.size + 1) { drawEffect(effect, context, camera, screen, circle, stamp) }
        drawPointers(context, camera, half, screen)
        if state.hero.health < state.power.maxHealth * 0.3 {
            let radius = max(size.width, size.height) * 0.62
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(colors: [.clear, Ink.red.opacity(0.45)]), center: CGPoint(x: size.width / 2, y: size.height / 2),
                startRadius: radius * 0.6, endRadius: radius))
        }
    }

    private typealias Stamp = (SpriteBook.Key, Place, Double, GraphicsContext?) -> Void

    private func drawTiles(_ camera: Place, _ half: Place, _ key: (Int, Int) -> SpriteBook.Key, _ stamp: (SpriteBook.Key, Place) -> Void) {
        let side = Ground.side
        func index(_ value: Double) -> Int { Int((value / side).rounded(.down)) }
        for row in index(camera.y - half.y)...index(camera.y + half.y) {
            for column in index(camera.x - half.x)...index(camera.x + half.x) {
                stamp(key(column, row), Place((Double(column) + 0.5) * side, (Double(row) + 0.5) * side))
            }
        }
    }

    /// Toldos listrados na beirada dos lugares fechados.
    private func drawAwnings(_ context: GraphicsContext, _ camera: Place, _ half: Place, _ screen: (Place) -> CGPoint) {
        let bounds = state.options.venue.bounds
        let stripes = [GraphicsContext.Shading.color(Ink.red), .color(Ink.white)]
        let depth = 0.45
        func run(_ from: Double, _ to: Double, _ corner: (Double) -> Place, _ size: CGSize) {
            for step in Int(from.rounded(.down))..<max(Int(from.rounded(.down)), Int(to.rounded(.up))) {
                context.fill(Path(CGRect(origin: screen(corner(Double(step))), size: size)), with: stripes[abs(step) % 2])
            }
        }
        if let x = bounds.x {
            let (from, to) = (max(camera.y - half.y, -(bounds.y ?? .infinity)), min(camera.y + half.y, bounds.y ?? .infinity))
            let size = CGSize(width: depth * unit, height: unit + 0.5)
            if camera.x - half.x < -x { run(from, to, { Place(-x - depth, $0) }, size) }
            if camera.x + half.x > x { run(from, to, { Place(x, $0) }, size) }
        }
        if let y = bounds.y {
            let (from, to) = (max(camera.x - half.x, -(bounds.x ?? .infinity)), min(camera.x + half.x, bounds.x ?? .infinity))
            let size = CGSize(width: unit + 0.5, height: depth * unit)
            if camera.y - half.y < -y { run(from, to, { Place($0, -y - depth) }, size) }
            if camera.y + half.y > y { run(from, to, { Place($0, y) }, size) }
        }
    }

    private func drawHero(at camera: Place, _ stamp: Stamp) {
        let hero = state.hero
        // Pisca enquanto ninguém pode acertá-lo.
        guard hero.grace == 0 || hero.grace % 10 < 6 else { return }
        let step = hero.isWalking ? (state.tick / 9) % 2 : 0
        stamp(.hero(state.options.hero, step: step, isHurt: hero.flash > 4, isLeft: hero.heading.x < 0), camera, 1.3, nil)
    }

    private func drawMob(
        _ mob: Mob, _ context: GraphicsContext, _ screen: (Place) -> CGPoint, _ circle: (Place, Double) -> Path, _ stamp: Stamp
    ) {
        // As figuras passam um pouco do corpo que conta para as batidas: ficam mais legíveis e a batida, justa.
        let scale = mob.isGiant ? 1.9 : mob.kind.isBoss ? 1 : 1.25
        var place = mob.position
        if mob.dash == 0 { place += mob.heading * (mob.kind.stats.speed / 60 * ahead) }
        // Antes de investir ele treme, e uma faixa mostra para onde vai.
        if mob.isPreparing {
            let start = screen(mob.position), end = screen(mob.position + mob.heading * (mob.kind.isBoss ? 5 : 4))
            var path = Path()
            path.move(to: start)
            path.addLine(to: end)
            context.stroke(path, with: .color(Ink.red.opacity(0.28)), style: StrokeStyle(lineWidth: mob.radius * 1.6 * unit, lineCap: .round))
            place.x += state.tick % 4 < 2 ? 0.05 : -0.05
        }
        stamp(.mob(mob.kind, step: (state.tick / 10 + mob.id) % 2, isHurt: mob.flash > 2, isLeft: mob.heading.x < 0), place, scale, nil)
        if mob.slowTicks > 0 { context.stroke(circle(place + Place(0, mob.radius * 0.9), mob.radius * 0.7), with: .color(Ink.blue.opacity(0.7)), lineWidth: 0.05 * unit) }
        guard mob.isGiant else { return }
        let corner = screen(place - Place(mob.radius, mob.radius + 0.35))
        let width = mob.radius * 2 * unit
        context.fill(Path(CGRect(x: corner.x, y: corner.y, width: width, height: 0.16 * unit)), with: .color(Ink.dark))
        context.fill(Path(CGRect(x: corner.x, y: corner.y, width: width * max(0, mob.health / mob.maxHealth), height: 0.16 * unit)), with: .color(Ink.red))
    }

    private func drawMissile(
        _ shot: Missile, _ context: GraphicsContext, _ screen: (Place) -> CGPoint, _ circle: (Place, Double) -> Path, _ stamp: Stamp
    ) {
        let place = shot.position + shot.velocity * ahead
        func turned(_ key: SpriteBook.Key, _ angle: Angle, scale: Double = 1) {
            var local = context
            let point = screen(place)
            local.translateBy(x: point.x, y: point.y)
            local.rotate(by: angle)
            local.translateBy(x: -point.x, y: -point.y)
            stamp(key, place, scale, local)
        }
        switch shot.look {
        case .tomato: stamp(.tomato, place, 1.2, nil)
        case .kernel: stamp(.kernel, place, 1, nil)
        case .chunk: stamp(.chunk, place, 1, nil)
        case .thorn: turned(.thorn, .radians(atan2(shot.velocity.y, shot.velocity.x)))
        case .fish: turned(.fish, .degrees(Double(shot.age) * 24), scale: shot.size / 0.5)
        case .pineapple:
            // Sobe e desce; a sombra mostra onde vai cair.
            let way = min(1, (Double(shot.age) + ahead) / Double(shot.life))
            context.fill(circle(place, 0.2), with: .color(.black.opacity(0.25)))
            stamp(.pineapple, place - Place(0, 4 * way * (1 - way) * 3), 1.1, nil)
        }
    }

    private func drawEffect(
        _ effect: Effect, _ context: GraphicsContext, _ camera: Place, _ screen: (Place) -> CGPoint,
        _ circle: (Place, Double) -> Path, _ stamp: Stamp
    ) {
        let way = min(1, (Double(effect.age) + ahead) / Double(effect.life))
        let fade = 1 - way
        switch effect.look {
        case .juice(let kind):
            let shade = GraphicsContext.Shading.color(MobArt.juice(kind).opacity(fade))
            var drops = Path()
            for step in 0..<6 {
                let angle = Double(step) * 1.047 + effect.position.x
                drops.addPath(circle(effect.position + Place(cos(angle), sin(angle)) * (effect.size * (0.4 + way * 1.3)), 0.13 * (1 - way * 0.5)))
            }
            context.fill(drops, with: shade)
        case .sweep, .spin:
            // Meia-lua que corre de um lado ao outro.
            let middle = atan2(effect.heading.y, effect.heading.x), reach = effect.look == .spin ? Double.pi : 1.2
            let center = screen(camera)
            var path = Path()
            path.addArc(center: center, radius: effect.size * 0.8 * unit, startAngle: .radians(middle - reach + way * reach * 0.8),
                        endAngle: .radians(middle - reach + min(1, way * 1.6 + 0.2) * reach * 2), clockwise: false)
            context.stroke(path, with: .color(Ink.straw.opacity(fade * 0.8)), style: StrokeStyle(lineWidth: effect.size * 0.42 * unit * fade, lineCap: .round))
        case .burst:
            context.fill(circle(effect.position, effect.size * (0.5 + way * 0.5)), with: .color(Ink.orange.opacity(fade * 0.5)))
            context.stroke(circle(effect.position, effect.size * (0.4 + way * 0.6)), with: .color(Ink.yellow.opacity(fade)), lineWidth: 0.12 * unit)
        case .peck:
            // O pombo mergulha e sai.
            let place = effect.position + Place((way - 0.5) * 5, -abs(way - 0.5) * 5)
            stamp(.pigeon, place, 0.9, nil)
            if way > 0.45 { context.stroke(circle(effect.position, effect.size * way * 0.8), with: .color(Ink.white.opacity(fade)), lineWidth: 0.08 * unit) }
        case .ring:
            context.stroke(circle(camera, effect.size * (0.35 + way * 0.65)), with: .color(Ink.red.opacity(fade * 0.7)), lineWidth: 0.14 * unit)
        case .heal:
            for step in 0..<3 {
                let place = camera + Place(Double(step - 1) * 0.45, -0.3 - way * 1.2)
                let point = screen(place)
                let arm = 0.14 * unit
                context.fill(Path(CGRect(x: point.x - arm, y: point.y - arm / 3, width: arm * 2, height: arm / 1.5)), with: .color(Ink.leaf.opacity(fade)))
                context.fill(Path(CGRect(x: point.x - arm / 3, y: point.y - arm, width: arm / 1.5, height: arm * 2)), with: .color(Ink.leaf.opacity(fade)))
            }
        case .flash:
            context.stroke(circle(effect.position, effect.size * way), with: .color(Ink.yellow.opacity(fade)), lineWidth: 0.5 * unit * fade)
        }
    }

    /// Setas na beirada para caixotes e chefes fora da tela.
    private func drawPointers(_ context: GraphicsContext, _ camera: Place, _ half: Place, _ screen: (Place) -> CGPoint) {
        let targets = state.pickups.filter { $0.kind == .crate }.map { ($0.position, Ink.yellow) }
            + state.mobs.filter(\.kind.isBoss).map { ($0.position, Ink.red) }
        for (place, color) in targets {
            let gap = place - camera
            let limit = half - Place(0.9, 0.9)
            guard abs(gap.x) > half.x || abs(gap.y) > half.y else { continue }
            let spot = camera + gap * min(limit.x / max(abs(gap.x), 0.01), limit.y / max(abs(gap.y), 0.01))
            var local = context
            let point = screen(spot)
            local.translateBy(x: point.x, y: point.y)
            local.rotate(by: .radians(atan2(gap.y, gap.x)))
            var arrow = Path()
            arrow.addLines([CGPoint(x: 0.5 * unit, y: 0), CGPoint(x: -0.3 * unit, y: -0.4 * unit), CGPoint(x: -0.3 * unit, y: 0.4 * unit)])
            arrow.closeSubpath()
            local.fill(arrow, with: .color(color))
            local.stroke(arrow, with: .color(Ink.dark), lineWidth: 0.08 * unit)
        }
    }
}
