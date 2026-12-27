import ArraialRules
import SuiteUI
import SwiftUI

/// Figuras já desenhadas, guardadas como imagem. Desenhar os traços de cada inimigo a cada quadro custaria
/// dez vezes mais.
@MainActor
final class SpriteBook {
    enum Key: Hashable {
        case enemy(EnemyKind, step: Int)
        case fighter(FighterArt.Look, step: Int)
        case tower(TowerKind, level: Int, path: TowerPath?)
    }

    /// Lado da imagem e altura do chão dentro dela, em casas.
    static let side = 3.2
    static let ground = 2.5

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
        let image = Self.render(key, unit: unit, scale: scale)
        images[key] = image
        return image
    }

    private static func render(_ key: Key, unit: CGFloat, scale: CGFloat) -> Image {
        let side = side * unit
        let renderer = ImageRenderer(content: Canvas { context, _ in
            context.translateBy(x: side / 2, y: ground * unit)
            draw(key, with: Pen(context: context, unit: unit))
        }.frame(width: side, height: side))
        renderer.scale = scale
        guard let image = renderer.cgImage else { return Image(systemName: "questionmark") }
        return Image(decorative: image, scale: scale)
    }

    nonisolated static func draw(_ key: Key, with pen: Pen) {
        switch key {
        case .enemy(let kind, let step): EnemyArt.draw(kind, step: step, with: pen)
        case .fighter(let look, let step): FighterArt.draw(look, step: step, with: pen)
        case .tower(let kind, let level, let path): TowerArt.draw(kind, level: level, path: path, with: pen)
        }
    }
}

/// Uma figura parada, para botões e listas.
struct SpriteIcon: View, Equatable {
    let key: SpriteBook.Key
    /// Quantas casas cabem no quadro, e onde fica o chão dentro dele, de 0 a 1.
    var span = 1.7
    var ground = 0.86

    var body: some View {
        Canvas { context, size in
            let unit = min(size.width, size.height) / span
            context.translateBy(x: size.width / 2, y: size.height * ground)
            SpriteBook.draw(key, with: Pen(context: context, unit: unit))
        }
        .accessibilityHidden(true)
    }

    static func enemy(_ kind: EnemyKind) -> SpriteIcon {
        let stats = kind.stats
        if stats.isFlying || kind == .boitata { return SpriteIcon(key: .enemy(kind, step: 0), span: kind == .boitata ? 2.1 : 1.35, ground: 0.5) }
        return SpriteIcon(key: .enemy(kind, step: 0), span: stats.radius > 0.5 ? 2.0 : 1.45, ground: 0.92)
    }

    static func hero(_ kind: HeroKind) -> SpriteIcon {
        SpriteIcon(key: .fighter(kind == .caipora ? .caipora : .jaci, step: 0), span: 1.45, ground: 0.92)
    }
}
