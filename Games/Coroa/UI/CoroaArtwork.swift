import CoroaRules
import SuiteUI
import SwiftUI

/// Tomé e Lia diante do castelo.
struct CoroaArtwork: View {
    var body: some View {
        Canvas { context, size in
            let unit = min(size.width / 4.4, size.height / 2.5)
            let ground = size.height * 0.66
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(light: 0xF6D9B8, dark: 0x3A2F4A)))
            var pen = Pen(context: context, unit: unit)
            pen.context.translateBy(x: size.width / 2, y: ground)
            let far = Color(light: 0xC7A5B4, dark: 0x4E4163), wall = Color(light: 0x7A6791, dark: 0x251E33)
            pen.oval(0.9, -0.95, 0.7, 0.7, Color(light: 0xFFF1C9, dark: 0xE9DDBB))
            pen.shape([(-3, 0), (-2, -0.75), (-1.2, -0.2), (-0.4, -0.7), (0.6, 0), (1.5, -0.6), (3, 0)], far)
            // Castelo.
            pen.box(0, -0.35, 1.0, 0.8, wall)
            for (x, height) in [(-0.55, 1.15), (0.55, 1.15), (0, 1.28)] {
                pen.box(x, -height / 2 + 0.05, 0.3, height, wall)
                pen.shape([(x - 0.22, -height + 0.08), (x, -height - 0.3), (x + 0.22, -height + 0.08)], wall)
                pen.box(x, -height + 0.35, 0.08, 0.14, Ink.gold, round: 0.04)
            }
            context.fill(Path(CGRect(x: 0, y: ground, width: size.width, height: size.height - ground)),
                         with: .color(Color(light: 0xA9CB7C, dark: 0x3F5B33)))
            let front = pen.moved(0, 0.22)
            PeopleArt.draw(.hero(.lia), facing: .right, with: front.moved(-0.95, 0, scale: 0.95))
            PeopleArt.draw(.hero(.tome), facing: .right, with: front.moved(-0.45, 0.1, scale: 0.95))
            MonsterArt.draw(.slime, with: front.moved(1.0, 0.08, scale: 0.85, isMirrored: true))
        }
        .accessibilityHidden(true)
    }
}
