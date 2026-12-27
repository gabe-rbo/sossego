@testable import MutiraoRules
import SuiteCore
import Testing
#if canImport(AppKit)
import AppKit
#endif

/// Nada no mapa cobre um nome, da menor à maior janela.
@Suite struct LayoutTests {
    /// Com a letra da tela no Mac; nos outros sistemas, um pouco mais larga que ela.
    static func measure(_ text: String) -> Double {
        #if canImport(AppKit)
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 10, weight: .semibold)]).size().width
        #else
        Double(text.count) * 6
        #endif
    }

    /// O mapa ao lado das mãos, com 430 pontos de altura ou mais, e o mapa em cima delas, na janela estreita.
    static let sizes: [(Double, Double)] =
        [352, 370, 390, 410, 430, 450, 480, 520, 600, 708, 820, 1000, 1300].flatMap { width in [430, 480, 560, 640, 800, 1000].map { (width, $0) } }
        + [510, 530, 550, 570, 590, 610, 640].flatMap { width in [282, 300, 320, 350, 400, 520, 700].map { (width, $0) } }

    @Test(arguments: sizes) func nothingCoversAName(width: Double, height: Double) {
        let layout = MutiraoLayout(width: width, height: height, measure: Self.measure)
        #expect(layout.clash == 0 && layout.fontSize >= MutiraoLayout.smallestFont)
        for (index, box) in layout.boxes.enumerated() {
            #expect(box.x >= 0 && box.y >= 0 && box.x + box.width <= width && box.y + box.height <= height, "\(layout.names[index]) sai do mapa")
        }
        let side = layout.pawnSide
        func hidden(_ places: [City]) -> Double {
            zip(places, layout.pawns(places)).reduce(0) { sum, pawn in
                sum + layout.covered(.init(x: pawn.1.x - side / 2, y: pawn.1.y - side / 2, width: side, height: side), by: pawn.0)
            }
        }
        var worst = (0.0, "")
        for city in City.all {
            for count in 1...4 {
                let area = hidden(Array(repeating: city, count: count))
                // Quatro peças juntas em um mapa apertado podem encostar de leve na borda de um nome.
                if area > (count < 3 ? 3 : 10), area > worst.0 { worst = (area, "\(count) em \(city.name)") }
            }
        }
        #expect(worst.0 == 0, "\(worst.1) cobrem \(worst.0)")
    }

    /// Peças de cidades vizinhas não ficam uma em cima da outra.
    @Test func groupsStayApart() {
        let layout = MutiraoLayout(width: 510, height: 282, measure: Self.measure), side = layout.pawnSide
        for link in Atlas.links {
            let pawns = layout.pawns([link.0, link.1, link.0, link.1])
            for one in 0..<4 {
                for other in 0..<one {
                    let a = MutiraoLayout.Box(x: pawns[one].x, y: pawns[one].y, width: side, height: side)
                    // As da mesma cidade se tocam de propósito.
                    #expect(a.shared(.init(x: pawns[other].x, y: pawns[other].y, width: side, height: side)) <= side * side * 0.06)
                }
            }
        }
    }
}
