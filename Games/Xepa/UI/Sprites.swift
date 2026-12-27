import SwiftUI
import XepaRules

/// Figuras já desenhadas, guardadas como imagem. Com duzentos bichados na tela, desenhar os traços de cada um a
/// cada quadro custaria dez vezes mais.
@MainActor
final class SpriteBook {
    enum Key: Hashable {
        case mob(MobKind, step: Int, isHurt: Bool, isLeft: Bool)
        case hero(HeroKind, step: Int, isHurt: Bool, isLeft: Bool)
        case tomato, coconut, pineapple, thorn, fish, pigeon, kernel, chunk
        case pickup(Pickup.Kind)
        case seed(Int)
        /// Um pedaço do chão.
        case ground(Venue, variant: Int, isDark: Bool)
        case wall(Venue, isDark: Bool)

        /// Lado da imagem, em casas.
        var side: Double {
            switch self {
            case .mob(let kind, _, _, _): kind.stats.radius * 2.9 + (kind == .jackfruit ? 0.4 : 0.1)
            case .ground, .wall: Ground.side
            case .hero: 1.7
            case .seed: 0.6
            default: 1.4
            }
        }
    }

    private var images: [Key: Image] = [:]
    private var unit: CGFloat = 0
    private var scale: CGFloat = 0

    func prepare(unit: CGFloat, scale: CGFloat) {
        guard unit != self.unit || scale != self.scale else { return }
        (self.unit, self.scale) = (unit, scale)
        images = [:]
    }

    func image(_ key: Key) -> Image {
        if let image = images[key] { return image }
        let side = key.side * unit, unit = unit
        let renderer = ImageRenderer(content: Canvas { context, _ in
            context.translateBy(x: side / 2, y: side / 2)
            Self.draw(key, with: Pen(context: context, unit: unit))
        }.frame(width: side, height: side))
        renderer.scale = scale
        let image = renderer.cgImage.map { Image(decorative: $0, scale: scale) } ?? Image(systemName: "questionmark")
        images[key] = image
        return image
    }

    nonisolated static func draw(_ key: Key, with pen: Pen) {
        func facing(_ isLeft: Bool, isHurt: Bool) -> Pen {
            var context = pen.context
            // Quem acabou de apanhar clareia por um instante.
            if isHurt { context.addFilter(.brightness(0.4)) }
            if isLeft { context.scaleBy(x: -1, y: 1) }
            return Pen(context: context, unit: pen.unit)
        }
        switch key {
        case .mob(let kind, let step, let isHurt, let isLeft): MobArt.draw(kind, step: step, with: facing(isLeft, isHurt: isHurt))
        case .hero(let kind, let step, let isHurt, let isLeft): HeroArt.draw(kind, step: step, with: facing(isLeft, isHurt: isHurt))
        case .tomato: HeroArt.tomato(pen)
        case .coconut: HeroArt.coconut(pen)
        case .pineapple: HeroArt.pineapple(pen)
        case .thorn: HeroArt.thorn(pen)
        case .fish: HeroArt.fish(pen)
        case .pigeon: HeroArt.pigeon(pen)
        case .kernel:
            pen.oval(0, 0, 0.46, 0.46, Ink.darkRed)
            pen.oval(0, 0, 0.32, 0.32, Ink.yellow)
        case .chunk:
            pen.oval(0, 0, 0.72, 0.62, Ink.darkRed)
            pen.oval(0, 0, 0.56, 0.46, Ink.hex(0xF3C75A))
        case .pickup(let kind): HeroArt.pickup(kind, pen)
        case .seed(let tier): HeroArt.seed(tier, pen)
        case .wall(let venue, let isDark): Ground.drawWall(venue, isDark: isDark, with: pen)
        case .ground(let venue, let variant, let isDark): Ground.draw(venue, variant: variant, isDark: isDark, with: pen)
        }
    }
}

/// Uma figura parada, para botões e listas.
struct SpriteIcon: View, Equatable {
    enum Subject: Equatable { case arm(Arm), gear(Gear), hero(HeroKind), snack, coin }

    let subject: Subject

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            let pen = Pen(context: context, unit: min(size.width, size.height) / 1.35)
            switch subject {
            case .arm(let kind): HeroArt.arm(kind, pen)
            case .gear(let kind): HeroArt.gear(kind, pen)
            case .hero(let kind): HeroArt.draw(kind, step: 0, with: pen)
            case .snack: HeroArt.pickup(.pastel, pen)
            case .coin: HeroArt.pickup(.coin, pen.scaled(2))
            }
        }
        .accessibilityHidden(true)
    }

    init(_ subject: Subject) { self.subject = subject }

    init(_ offer: Offer) {
        subject = switch offer {
        case .arm(let kind, _): .arm(kind)
        case .gear(let kind, _): .gear(kind)
        case .snack: .snack
        case .coins: .coin
        }
    }
}
