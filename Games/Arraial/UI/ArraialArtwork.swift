import ArraialRules
import DefenseKit
import SuiteUI
import SwiftUI

/// Uma torre, a guarda e as visagens na estrada.
struct ArraialArtwork: View {
    var body: some View {
        Canvas { context, size in
            let unit = size.width / 7.4
            var scene = context
            scene.translateBy(x: -unit * 10.4, y: size.height / 2 - unit * 5.4)
            SceneryDrawing(stage: Stage.all[0], seed: 0, unit: unit, showsSpots: false).draw(&scene)
            func stamp(_ key: SpriteBook.Key, _ x: Double, _ y: Double, scale: Double = 1, flipped: Bool = false) {
                var local = scene
                local.translateBy(x: x * unit, y: y * unit)
                if flipped { local.scaleBy(x: -1, y: 1) }
                SpriteBook.draw(key, with: Pen(context: local, unit: unit * scale))
            }
            stamp(.enemy(.visagem, step: 0), 13.0, 4.1)
            stamp(.tower(.watch, level: 3, path: nil), 14.6, 5.4, scale: 1.25)
            stamp(.enemy(.visagem, step: 1), 12.8, 5.3)
            stamp(.enemy(.mapinguari, step: 0), 12.7, 7.3, scale: 0.95)
            stamp(.fighter(.caipora, step: 0), 15.0, 7.2, scale: 1.2, flipped: true)
            stamp(.tower(.mortar, level: 2, path: nil), 16.7, 6.6, scale: 1.1)
        }
    }
}
