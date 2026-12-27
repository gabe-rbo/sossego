import ArcadeKit
import InvasionRules
import SuiteUI
import SwiftUI

/// Três fileiras de insetos sobre o canhão.
struct InvasionArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.felt))
            let unit = min(size.width / 11, size.height / 7.4)
            var state = InvasionRules.newGame(options: InvasionOptions(), seed: 1)
            state.bugs = [0, 1].flatMap { row in (0..<4).map { Bug(column: $0, row: row) } }
                + [Bug(column: 0, row: 3), Bug(column: 3, row: 3)]
            state.origin = Vector(1.9, 1.2)
            state.barriers = []
            state.playerX = 5.5
            state.shots = [Vector(5.5, 4.9)]
            var scene = context
            scene.translateBy(x: (size.width - unit * 11) / 2, y: (size.height - unit * 7.4) / 2)
            InvasionDrawing(state: state, progress: 0, unit: unit).drawScene(&scene, cannonY: 6.4)
        }
    }
}
