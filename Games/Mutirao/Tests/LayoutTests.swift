@testable import MutiraoRules
import SuiteCore
import Testing
#if canImport(AppKit)
import AppKit
#elseif os(Windows)
import WinSDK
#endif

/// Nada no mapa cobre um nome, da menor à maior janela.
@Suite struct LayoutTests {
    /// Com a letra da tela, no Mac e no Windows; em outro sistema, um pouco mais larga que ela.
    static func measure(_ text: String) -> Double {
        #if canImport(AppKit)
        return NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 10, weight: .semibold)]).size().width
        #elseif os(Windows)
        // Medida grande e reduzida, para o arredondamento não contar.
        let screen = CreateCompatibleDC(nil), units = 1000.0
        let font = "Segoe UI Semibold".withCString(encodedAs: UTF16.self) {
            CreateFontW(-Int32(units), 0, 0, 0, 600, 0, 0, 0, 1, 0, 0, 0, 0, $0)
        }
        let before = SelectObject(screen, font), letters = Array(text.utf16)
        var size = SIZE()
        GetTextExtentPoint32W(screen, letters, Int32(letters.count), &size)
        SelectObject(screen, before)
        DeleteObject(font)
        DeleteDC(screen)
        return Double(size.cx) / units * 10
        #else
        return Double(text.count) * 6
        #endif
    }

    /// O mapa ao lado das mãos, e o mapa em cima delas, na janela estreita. A menor janela, com a barra lateral toda aberta,
    /// deixa 460 por 284 pontos, ou 243 de altura com a faixa da sala.
    /// O mapa anda de 6 em 6 pontos, e aqui estão medidas dessas.
    static let sizes: [(Double, Double)] =
        [348, 354, 372, 390, 408, 432, 450, 480, 540, 600, 708, 1002].flatMap { width in [390, 432, 480, 600, 798].map { (width, $0) } }
        + [456, 468, 480, 492, 504, 510, 528, 546, 570, 600, 630, 648].flatMap { width in [240, 252, 282, 300, 348, 432].map { (width, $0) } }

    /// Uma letra que não existe mediria zero, e tudo caberia.
    @Test func measuresLikeTheScreen() {
        #expect((45...90).contains(Self.measure("Porto Alegre")), "\(Self.measure("Porto Alegre"))")
    }

    @Test(arguments: sizes) func nothingCoversAName(width: Double, height: Double) {
        let layout = MutiraoLayout(width: width, height: height, measure: Self.measure)
        #expect(layout.clash == 0 && layout.fontSize >= MutiraoLayout.smallestFont)
        for (index, box) in layout.boxes.enumerated() {
            #expect(box.x >= 0 && box.y >= 0 && box.x + box.width <= width && box.y + box.height <= height, "\(layout.names[index]) sai do mapa")
        }
        for one in City.all {
            for other in City.all[..<one.rawValue] {
                #expect(layout.mark(one).shared(layout.mark(other)) == 0, "\(one.name) toca \(other.name)")
            }
        }
        for city in City.all {
            for count in 1...4 {
                let hidden = layout.hidden(Array(repeating: city, count: count))
                #expect(hidden == 0, "\(count) em \(city.name) cobrem \(hidden)")
            }
        }
    }

    /// Na menor janela, com e sem a faixa da sala: peças em duas cidades próximas, e em cidades sorteadas.
    @Test(arguments: [(456.0, 240.0), (456, 282), (510, 282), (354, 432)]) func groupsStayApart(width: Double, height: Double) {
        let layout = MutiraoLayout(width: width, height: height, measure: Self.measure)
        for one in City.all {
            for other in City.all where one != other && one.distance(to: other) <= 3 {
                for places in [[one, other, one, other], [one, one, one, other]] {
                    let hidden = layout.hidden(places)
                    #expect(hidden == 0, "\(places.map(\.name)) cobrem \(hidden)")
                }
            }
        }
        var random = SeededGenerator(seed: 11)
        for _ in 0..<800 {
            // Perto umas das outras, onde é mais apertado.
            let first = City.all[random.int(below: City.count)], near = [first] + first.neighbors
            let places = (0..<4).map { _ in near[random.int(below: near.count)] }
            let hidden = layout.hidden(places)
            #expect(hidden == 0, "\(places.map(\.name)) cobrem \(hidden)")
        }
    }
}
