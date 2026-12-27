@testable import ContendaRules
import Testing
#if canImport(AppKit)
import AppKit
#endif

/// Nenhum nome do mapa toca linha, peça ou outro nome, da menor à maior janela em que aparece.
struct LabelTests {
    static func measure(_ text: String, _ size: Double) -> (width: Double, height: Double) { box(text, size, isSerif: false) }
    static func measureRegion(_ text: String, _ size: Double) -> (width: Double, height: Double) {
        let box = box(text, size, isSerif: true)
        return (box.width + size * 1.5, box.height)
    }

    /// Com as letras de verdade no Mac, as mesmas da tela; nos outros sistemas, um pouco mais largo que elas.
    private static func box(_ text: String, _ size: Double, isSerif: Bool) -> (width: Double, height: Double) {
        #if canImport(AppKit)
        var font = NSFont.systemFont(ofSize: size, weight: isSerif ? .semibold : .medium)
        if isSerif, let serif = font.fontDescriptor.withDesign(.serif) { font = NSFont(descriptor: serif, size: size) ?? font }
        let box = NSAttributedString(string: text, attributes: [.font: font]).size()
        return (box.width.rounded(.up), box.height.rounded(.up))
        #else
        return (Double(text.count) * size * 0.6, size * 1.25)
        #endif
    }

    @Test(arguments: [6.0, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10, 10.25, 11.5, 14, 20])
    func everythingFits(_ unit: Double) {
        for world in MapTests.worlds {
            let land = LandMask(world.shape)
            // Entre um tamanho calculado e o seguinte, os lugares só se afastam. A tela pode ter mar dos lados do mapa.
            for (scale, margin) in [(1, 0), (1.04, 0), (1, 80.0)] {
                let small = MapLabels(world, unit: unit, margin: margin, name: Self.measure, region: Self.measureRegion)
                let labels = small.enlarged(by: scale)
                // Contas fora de `#expect`: na falha, ele descreveria o mapa inteiro, ponto por ponto.
                func isInside(_ place: Int?, _ box: MapLabels.Box) -> Bool { land.holds(place, box, unit * scale) }
                #expect(labels.tokens.count == world.count && labels.radii.count == world.count)
                #expect(labels.names.isEmpty || labels.nameSize >= MapLabels.smallest)
                #expect(unit < 9 || labels.names.count == world.count, "\(world.regions[0].name) em \(unit)")
                for (place, name) in labels.names.enumerated() {
                    #expect(name.lines.joined(separator: " ") == world.names[place])
                    let token = MapLabels.Box(center: labels.tokens[place], width: labels.radii[place] * 2.3, height: labels.radii[place] * 2.3)
                    let fits = isInside(place, name.box) && isInside(place, token) && !token.overlaps(name.box)
                    #expect(fits, "\(world.names[place]) em \(unit * scale)")
                }
                for (index, region) in labels.regions.enumerated() {
                    let isAlone = !labels.regions[(index + 1)...].contains { region.box.overlaps($0.box) }
                    // Onde falta mar, o nome passa por cima da terra, com placa e longe das tropas.
                    let isClear = region.needsPlate ? labels.tokens.indices.allSatisfy { place in
                        !region.box.overlaps(.init(center: labels.tokens[place], width: labels.radii[place] * 2, height: labels.radii[place] * 2))
                            && !(labels.names.indices.contains(place) && region.box.overlaps(labels.names[place].box))
                    } : isInside(nil, region.box)
                    #expect(isAlone && isClear, "\(world.regions[index].name) em \(unit * scale)")
                }
            }
        }
    }
}
