import MancalaRules
import SuiteCore
import SuiteUI
import SwiftUI

enum MancalaStyle {
    static let wood = Color(light: 0xD3A56E, dark: 0x6A4C31)
    static let woodEdge = Color(light: 0xA3763F, dark: 0x8A6846)
    static let pit = Color(light: 0xA87845, dark: 0x3F2B1A)
    static let pitEdge = Color(light: 0x855B2F, dark: 0x2B1C10)
    static let ink = Color(light: 0x35210F, dark: 0xF4E3CA)
    static let mark = Color(light: 0xFFF6DF, dark: 0xFFE9BD)
    /// Quatro tipos de semente, só para dar variedade. Todas valem o mesmo.
    static let seeds = [
        Color(light: 0xF6EAD0, dark: 0xF0E2C4), Color(light: 0xC2452F, dark: 0xD9583F),
        Color(light: 0x2F7F77, dark: 0x4AA79D), Color(light: 0xF0B93C, dark: 0xEDBB4B),
    ]
    static let seedEdge = Color(light: 0x3D2512, dark: 0x1E1209)

    static func drawSeed(_ context: inout GraphicsContext, _ kind: Int, in rect: CGRect) {
        let seed = Path(ellipseIn: rect.insetBy(dx: rect.width * 0.06, dy: rect.width * 0.06))
        context.fill(seed, with: .color(seeds[kind % seeds.count]))
        context.stroke(seed, with: .color(seedEdge.opacity(0.75)), lineWidth: max(0.75, rect.width * 0.09))
    }
}

/// Onde fica cada cova. Quem está embaixo vê as suas casas da esquerda para a direita e o seu armazém à direita.
struct MancalaLayout: Equatable {
    let cell: CGFloat
    let bottom: MancalaSide

    /// Largura e altura do tabuleiro em casas.
    static let columns: CGFloat = 8.7
    static let rows: CGFloat = 3.1

    var size: CGSize { CGSize(width: (Self.columns * cell).rounded(), height: (Self.rows * cell).rounded()) }
    /// As doze casas, que recebem o ponteiro e o teclado.
    var grid: CGRect { CGRect(x: 1.35 * cell, y: 0.55 * cell, width: 6 * cell, height: 2 * cell) }

    func pit(at point: GridPoint) -> Int {
        let below = bottom.firstHouse + point.column
        return point.row == 1 ? below : 12 - below
    }

    func gridPoint(of house: Int) -> GridPoint {
        bottom.houses.contains(house) ? GridPoint(1, house - bottom.firstHouse) : GridPoint(0, 12 - house - bottom.firstHouse)
    }

    func rect(of pit: Int) -> CGRect {
        if pit == 6 || pit == 13 {
            let isRight = pit == bottom.store
            return CGRect(x: isRight ? size.width - 1.25 * cell : 0.2 * cell, y: 0.65 * cell, width: 1.05 * cell, height: 1.8 * cell)
        }
        let point = gridPoint(of: pit)
        return CGRect(x: grid.minX + CGFloat(point.column) * cell, y: grid.minY + CGFloat(point.row) * cell, width: cell, height: cell)
            .insetBy(dx: cell * 0.07, dy: cell * 0.07)
    }

    /// Centro do número de sementes: em cima das casas de cima e embaixo das de baixo.
    func label(of pit: Int) -> CGPoint {
        let rect = rect(of: pit)
        if pit == 6 || pit == 13 { return CGPoint(x: rect.midX, y: size.height - 0.33 * cell) }
        return CGPoint(x: rect.midX, y: gridPoint(of: pit).row == 0 ? 0.33 * cell : size.height - 0.33 * cell)
    }

    var seed: CGFloat { max(6, cell * 0.19) }

    /// O lugar da semente número `index` entre `count`, em espiral a partir do centro da cova.
    func seedCenter(pit: Int, index: Int, count: Int) -> CGPoint {
        let rect = rect(of: pit)
        let isStore = pit == 6 || pit == 13
        let reach = (Double(index) + 0.5) / Double(max(count, isStore ? 24 : 9))
        let radius = reach.squareRoot(), angle = Double(index) * 2.399963 + Double(pit)
        return CGPoint(x: rect.midX + CGFloat(cos(angle) * radius) * (rect.width / 2 - seed * 0.75),
                       y: rect.midY + CGFloat(sin(angle) * radius) * (rect.height / 2 - seed * 0.75))
    }

    static func shape(_ rect: CGRect) -> Path { Path(roundedRect: rect, cornerRadius: rect.width / 2) }
}

struct MancalaArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(MancalaStyle.wood))
            let cell = size.height / 2.25
            let layout = MancalaLayout(cell: cell, bottom: .south)
            context.translateBy(x: size.width / 2 - layout.grid.midX - cell * 1.1, y: size.height / 2 - layout.grid.midY)
            for (pit, count) in [(0, 4), (1, 0), (2, 5), (3, 5), (4, 3), (5, 6), (6, 14), (7, 1), (8, 5), (9, 0), (10, 4), (11, 2), (12, 6)] {
                let shape = MancalaLayout.shape(layout.rect(of: pit))
                context.fill(shape, with: .color(MancalaStyle.pit))
                context.stroke(shape, with: .color(MancalaStyle.pitEdge), lineWidth: 2)
                for index in 0..<count {
                    let center = layout.seedCenter(pit: pit, index: index, count: count), side = layout.seed
                    MancalaStyle.drawSeed(&context, index + pit, in: CGRect(
                        x: center.x - side / 2, y: center.y - side / 2, width: side, height: side))
                }
            }
        }
    }
}
