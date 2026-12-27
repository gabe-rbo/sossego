import AzulejariaRules
import SuiteUI
import SwiftUI

/// Uma oficina clara, com piso de lajota e máquinas esmaltadas.
enum Palette {
    static let floor = Color(light: 0xE9E3D8, dark: 0x24282B)
    static let grid = Color(light: 0xDAD2C4, dark: 0x2F3438)
    static let outside = Color(light: 0xD5CDBE, dark: 0x1A1D1F)
    static let clay = Color(light: 0xD9A98A, dark: 0x5C4437)
    static let clayMark = Color(light: 0xC08762, dark: 0x7D5C48)
    static let belt = Color(light: 0xA9ADB3, dark: 0x4A5057)
    static let beltEdge = Color(light: 0x868B92, dark: 0x353A40)
    static let beltMark = Color(light: 0xC6CACF, dark: 0x636A72)
    static let body = Color(light: 0xFBF8F1, dark: 0x3C4248)
    static let bodyEdge = Color(light: 0x7C7468, dark: 0x8C949C)
    static let bodyInk = Color(light: 0x3B4148, dark: 0xE4E6E9)
    static let depot = Color(light: 0x3E6F73, dark: 0x2C5559)
    static let depotEdge = Color(light: 0x2C5256, dark: 0x5B9296)
    static let warning = hex(0xD8432F)

    static func hex(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    /// Esmaltes na ordem dos bits: cru, azul, amarelo, verde, vermelho, roxo, laranja, marrom. Claros e escuros se alternam.
    static func glaze(_ glaze: Int) -> Color { glazes[glaze & 7] }
    private static let glazes = [0xE8C9AE, 0x2F6FBF, 0xF2C230, 0x3E9A5F, 0xC63D34, 0x7B4BA6, 0xEB8A2B, 0x5B4236].map { hex($0) }
    /// O relevo sobre cada esmalte.
    static func relief(_ glaze: Int) -> Color { reliefs[glaze & 7] }
    private static let reliefs = [0xA9714C, 0xCFE2F7, 0x8A5F00, 0xD3F0DB, 0xFAD6D1, 0xE6D5F4, 0x7A3A00, 0xE2CFC3].map { hex($0) }
}

/// Nomes que a tela usa.
enum Words {
    static let motifs = ["pétala", "arco", "quina", "estrela"]
    static let glazes = ["cru", "azul", "amarelo", "verde", "vermelho", "roxo", "laranja", "marrom"]
    /// No feminino, para concordar com o relevo.
    private static let feminine = ["crua", "azul", "amarela", "verde", "vermelha", "roxa", "laranja", "marrom"]

    static func quarter(_ quarter: Tile.Quarter) -> String {
        let name = motifs[quarter.motif - 1]
        return "\(name) \(quarter.motif == 2 ? glazes[quarter.glaze] : feminine[quarter.glaze])"
    }

    static func layer(_ tile: Tile, _ layer: Int) -> String {
        let quarters = (0..<4).map { tile.quarter($0, layer: layer) }
        func name(_ index: Int) -> String { quarters[index].map(quarter) ?? "vazio" }
        if Set(quarters).count == 1 { return "\(name(0)) nos quatro quartos" }
        if quarters[0] == quarters[1], quarters[2] == quarters[3] { return "\(name(0)) a leste, \(name(2)) a oeste" }
        if quarters[1] == quarters[2], quarters[0] == quarters[3] { return "\(name(1)) ao sul, \(name(0)) ao norte" }
        if quarters[0] == quarters[2], quarters[1] == quarters[3] { return "\(name(0)) e \(name(1)) em xadrez" }
        return zip(["nordeste", "sudeste", "sudoeste", "noroeste"], 0..<4).map { "\(name($1)) a \($0)" }.joined(separator: ", ")
    }

    static func tile(_ tile: Tile) -> String {
        if tile.isPot { return "pigmento \(glazes[tile.potGlaze])" }
        let base = layer(tile, 0)
        return tile.layerCount == 2 ? "\(base); por cima, \(layer(tile, 1))" : base
    }

    static func machine(_ machine: Machine) -> String {
        switch machine {
        case .empty: "piso livre"
        case .belt: "Esteira"
        case .tunnelIn: "Túnel"
        case .tunnelOut: "Saída de túnel"
        case .splitter: "Repartidor"
        case .pottery: "Olaria"
        case .saw: "Serra"
        case .lathe: "Torno"
        case .press: "Prensa"
        case .glazer: "Esmalte"
        case .mixer: "Misturador"
        case .rubble: "Entulho"
        case .depot: "Depósito"
        }
    }

    static func note(_ machine: Machine) -> String {
        switch machine {
        case .belt: "Arraste para levar peças. Clique para pôr uma só."
        case .pottery: "Vai sobre uma jazida e tira dela barro moldado ou pigmento."
        case .saw: "Corta ao meio: a metade oeste sai pela esquerda, a leste pela direita."
        case .lathe: "Gira a peça um quarto de volta para a direita."
        case .press: "Junta duas peças. A da esquerda é a base, e a da direita sobe se não couber ao lado."
        case .glazer: "Pinta a camada de cima. A peça entra por trás e o pigmento por um dos lados."
        case .mixer: "Junta dois pigmentos, um de cada lado, em uma cor nova."
        case .splitter: "Reparte o que chega entre a frente e os dois lados."
        case .rubble: "Quebra o que sobra, vindo de qualquer lado."
        case .tunnelIn, .tunnelOut: "Passa por baixo de até \(Plan.tunnelReach) casas. A esteira já faz isso sozinha ao cruzar algo."
        case .depot: "Recebe as peças prontas e paga por elas."
        case .empty: ""
        }
    }
}

/// A janela sobre a planta: qual casa está no canto e o tamanho de uma casa em pontos.
struct Camera: Equatable {
    var x = 0.0, y = 0.0
    var cell: CGFloat = 34

    static let largest: CGFloat = 72

    func rect(_ cell: Int) -> CGRect {
        let (column, row) = Plan.position(cell)
        return CGRect(x: (Double(column) - x) * self.cell, y: (Double(row) - y) * self.cell, width: self.cell, height: self.cell)
    }

    func center(_ cell: Int) -> CGPoint {
        let rect = rect(cell)
        return CGPoint(x: rect.midX, y: rect.midY)
    }

    /// A casa sob um ponto, ou `nil` fora da planta.
    func cell(at point: CGPoint) -> Int? {
        Plan.cell(Int((point.x / cell + x).rounded(.down)), Int((point.y / cell + y).rounded(.down)))
    }

    /// Casas que aparecem, com uma de folga.
    func columns(_ size: CGSize) -> Range<Int> { Self.span(x, size.width / cell, Plan.width) }
    func rows(_ size: CGSize) -> Range<Int> { Self.span(y, size.height / cell, Plan.height) }

    private static func span(_ start: Double, _ length: Double, _ limit: Int) -> Range<Int> {
        let low = max(0, min(limit, Int(start.rounded(.down)))), high = max(low, min(limit, Int((start + length).rounded(.up))))
        return low..<high
    }

    /// O menor tamanho mostra a planta inteira.
    static func smallest(_ size: CGSize) -> CGFloat {
        max(8, min(size.width / CGFloat(Plan.width), size.height / CGFloat(Plan.height)))
    }

    static func start(_ size: CGSize) -> Camera {
        var camera = Camera(cell: max(smallest(size), min(34, size.width / 22)))
        camera.look(at: CGPoint(x: Plan.width / 2, y: Plan.height / 2), size)
        return camera
    }

    mutating func look(at place: CGPoint, _ size: CGSize) {
        (x, y) = (place.x - size.width / cell / 2, place.y - size.height / cell / 2)
        settle(size)
    }

    mutating func pan(_ by: CGSize, _ size: CGSize) {
        (x, y) = (x - by.width / cell, y - by.height / cell)
        settle(size)
    }

    /// Muda o tamanho sem tirar do lugar o que está sob `anchor`.
    mutating func zoom(by factor: CGFloat, around anchor: CGPoint, _ size: CGSize) {
        let place = CGPoint(x: anchor.x / cell + x, y: anchor.y / cell + y)
        cell = min(Self.largest, max(Self.smallest(size), cell * factor))
        (x, y) = (place.x - anchor.x / cell, place.y - anchor.y / cell)
        settle(size)
    }

    /// Traz uma casa para dentro da janela, com folga.
    mutating func reveal(_ cell: Int, _ size: CGSize) {
        let (column, row) = Plan.position(cell), margin = 2.5
        x = min(max(x, Double(column) + 1 + margin - size.width / self.cell), Double(column) - margin)
        y = min(max(y, Double(row) + 1 + margin - size.height / self.cell), Double(row) - margin)
        settle(size)
    }

    /// Não deixa a planta sair de vista: menor que a janela, fica no meio.
    mutating func settle(_ size: CGSize) {
        cell = min(Self.largest, max(Self.smallest(size), cell))
        func held(_ start: Double, _ length: Double, _ limit: Int) -> Double {
            let spare = Double(limit) - length
            return spare <= 0 ? spare / 2 : min(max(0, start), spare)
        }
        x = held(x, size.width / cell, Plan.width)
        y = held(y, size.height / cell, Plan.height)
    }
}
