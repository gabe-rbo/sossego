import QuintalRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Um canto do labirinto, com os bichos dando a volta.
struct QuintalArtwork: View {
    var body: some View {
        Canvas { context, size in
            let unit = size.width / 9.2
            var scene = context
            scene.translateBy(x: -unit * 7.4, y: size.height / 2 - unit * 9.6)
            YardDrawing(yard: .open, crossings: [], unit: unit).draw(scene)
            scene.translateBy(x: unit * Layout.fence, y: unit * Layout.fence)
            func pen(_ x: Double, _ y: Double, _ turn: Double = 0) -> Pen { Pen(context: scene, unit: unit).turned(turn, at: x, y) }
            var path = Path()
            path.addLines([(5.5, 7.6), (10.6, 7.6), (11.6, 8.6), (11.6, 10.0), (12.4, 10.8), (17, 10.8)].map { CGPoint(x: $0.0 * unit, y: $0.1 * unit) })
            scene.stroke(path, with: .color(Color(light: 0x8A5A2B, dark: 0xF3DFAE).opacity(0.75)),
                         style: StrokeStyle(lineWidth: unit * 0.14, lineCap: .round, lineJoin: .round, dash: [0.01, unit * 0.44]))
            let towers: [(TowerKind, Int, Double, Double, Double)] = [
                (.sprinkler, 2, 8.4, 9.3, -60), (.jackfruit, 3, 10.4, 9.3, 0), (.slingshot, 1, 8.4, 11.3, -40), (.popsicle, 2, 10.4, 11.9, 0),
                (.racket, 2, 13.2, 7.2, 140), (.slipper, 4, 13.2, 9.2, 0), (.herb, 2, 15.2, 9.2, 0), (.jackfruit, 2, 15.2, 7.2, 0),
            ]
            for (kind, level, x, y, turn) in towers {
                TowerArt.base(kind, level: level, with: pen(x, y))
                TowerArt.head(kind, level: level, with: pen(x, y, TowerArt.turns(kind) ? turn : 0))
            }
            CritterArt.draw(.beetle, step: 0, with: pen(9.2, 7.55))
            CritterArt.draw(.ant, step: 1, with: pen(7.6, 7.6))
            CritterArt.draw(.ant, step: 0, with: pen(11.5, 9.2, 90))
            CritterArt.draw(.mosquito, step: 0, with: pen(12.2, 6.2, -12))
        }
    }
}
