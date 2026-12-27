import ArcadeKit
import BeltRules
import SuiteUI
import SwiftUI

/// A nave atirando em uma pedra.
struct BeltArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.felt))
            let unit = min(size.width / 10, size.height / 6.5)
            var state = BeltRules.newGame(options: BeltOptions(), seed: 4)
            state.shield = 0
            state.ship = Ship(position: Vector(2.8, 4.4), velocity: .zero, angle: -0.42)
            state.rocks = [Rock(position: Vector(7.6, 2.3), velocity: .zero, size: 3, shape: 41),
                           Rock(position: Vector(2.2, 1.4), velocity: .zero, size: 1, shape: 7)]
            state.shots = [Shot(position: Vector(4.4, 3.7), velocity: .zero, ticksLeft: 1),
                           Shot(position: Vector(5.4, 3.25), velocity: .zero, ticksLeft: 1)]
            var scene = context
            scene.translateBy(x: (size.width - unit * 10) / 2, y: (size.height - unit * 6.5) / 2)
            BeltDrawing(state: state, progress: 0, unit: unit).drawScene(&scene)
        }
    }
}
