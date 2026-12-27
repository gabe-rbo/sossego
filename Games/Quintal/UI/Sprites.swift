import QuintalRules
import SwiftUI

/// Figuras já desenhadas, guardadas como imagem. Desenhar os traços de cada bicho a cada quadro custaria
/// dez vezes mais.
@MainActor
final class SpriteBook {
    enum Key: Hashable {
        case critter(CritterKind, step: Int)
        case head(TowerKind, level: Int)
    }

    /// Lado da imagem, em casas.
    static let side = 2.6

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
        let side = Self.side * unit, unit = unit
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
        switch key {
        case .critter(let kind, let step): CritterArt.draw(kind, step: step, with: pen)
        case .head(let kind, let level): TowerArt.head(kind, level: level, with: pen)
        }
    }
}

/// Uma torre ou um bicho parado, para botões e listas.
struct SpriteIcon: View, Equatable {
    enum Subject: Equatable { case tower(TowerKind, level: Int), critter(CritterKind) }

    let subject: Subject

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            context.translateBy(x: size.width / 2, y: size.height / 2)
            switch subject {
            case .tower(let kind, let level):
                let pen = Pen(context: context, unit: side / 2.02)
                TowerArt.base(kind, level: level, with: pen)
                TowerArt.head(kind, level: level, with: TowerArt.turns(kind) ? pen.turned(-45) : pen)
            case .critter(let kind):
                CritterArt.draw(kind, step: 0, with: Pen(context: context, unit: side / (kind == .beetle ? 2.1 : kind == .spiderling ? 0.8 : 1.3)))
            }
        }
        .accessibilityHidden(true)
    }
}
