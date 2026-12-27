import SwiftUI
import XepaRules

/// A verdureira cercada no fim da feira.
struct XepaArtwork: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let unit = size.width / 9
            var scene = context
            scene.translateBy(x: size.width / 2, y: size.height / 2)
            func pen(_ x: Double, _ y: Double, _ scale: Double = 1, flipped: Bool = false) -> Pen {
                var local = scene
                local.translateBy(x: x * unit, y: y * unit)
                if flipped { local.scaleBy(x: -1, y: 1) }
                return Pen(context: local, unit: unit * scale)
            }
            for column in -1...1 { for row in -1...1 {
                Ground.draw(.square, variant: (column + row + 4) % 4, isDark: colorScheme == .dark,
                            with: pen(Double(column) * Ground.side, Double(row) * Ground.side))
            } }
            let mobs: [(MobKind, Double, Double, Double)] = [
                (.pepper, -1.9, -2.1, 1.2), (.potato, 1.4, -1.9, 1.3), (.cabbage, -3.4, -1.3, 1.2), (.banana, 3.6, -1.5, 1.4),
                (.onion, -2.6, 0.4, 1.4), (.eggplant, 2.7, 0.3, 1.4), (.corn, -3.8, 1.6, 1.3), (.pepper, 1.7, 1.9, 1.3), (.pumpkin, 3.9, 2.1, 0.75),
                (.onion, -1.4, 2.1, 1.3),
            ]
            for (index, mob) in mobs.enumerated() { MobArt.draw(mob.0, step: index % 2, with: pen(mob.1, mob.2, mob.3, flipped: mob.1 > 0)) }
            for (x, y) in [(-1.1, -0.5), (1.3, -0.4), (0.4, 1.4)] { HeroArt.tomato(pen(x, y, 1.1)) }
            HeroArt.draw(.nair, step: 1, with: pen(0, 0.1, 1.9))
        }
    }
}
