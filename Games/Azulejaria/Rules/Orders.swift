/// Quanto cada encomenda pede e quanto custa melhorar.
public enum Demand: Int, Codable, CaseIterable, Sendable {
    case light, normal, heavy, huge

    public var name: String { ["Leve", "Normal", "Pesada", "Imensa"][rawValue] }
    /// Em décimos.
    var amount: Int { [5, 10, 20, 40][rawValue] }
    var price: Int { [7, 10, 15, 22][rawValue] }
}

public struct Order: Codable, Equatable, Sendable {
    public let title: String
    public let tile: Tile
    public let amount: Int
    /// Ferramenta que se ganha ao entregar.
    public let unlocks: [Machine]

    init(_ title: String, _ tile: Tile, _ amount: Int, unlocks: [Machine] = []) {
        self.title = title
        self.tile = tile
        self.amount = amount
        self.unlocks = unlocks
    }

    /// A campanha, na demanda normal. Cada encomenda só usa o que as anteriores liberaram.
    public static let campaign: [Order] = [
        Order("Piso da padaria", "P0P0P0P0", 20, unlocks: [.saw, .rubble]),
        Order("Rodapé da escola", "P0P0----", 30, unlocks: [.splitter]),
        Order("Beiral do coreto", "----A0A0", 50, unlocks: [.tunnelIn, .tunnelOut]),
        Order("Balcão do armazém", "Q0Q0Q0Q0", 100, unlocks: [.lathe]),
        Order("Degraus da ladeira", "--P0P0--", 70, unlocks: [.press]),
        Order("Banco da praça", "P0P0A0A0", 90, unlocks: [.glazer]),
        Order("Cozinha da Dona Célia", "P1P1P1P1", 120),
        Order("Varanda do sobrado", "Q2Q2A1A1", 130),
        Order("Fonte do largo", "A1P0A1P0", 140, unlocks: [.mixer]),
        Order("Botica da esquina", "Q3Q3Q3Q3", 160),
        Order("Relevo do teatro", "A0A0A0A0/P1P1P1P1", 170),
        Order("Estação de trem", "E4E4E4E4", 200),
        Order("Mercado do peixe", "P5P5Q2Q2", 220),
        Order("Capela do morro", "E1Q0E1Q0", 240),
        Order("Hotel da praia", "A3P2A3P2", 260),
        Order("Sala de concertos", "Q1Q1Q1Q1/E2E2E2E2", 280),
        Order("Mirante da serra", "E6E6P1P1", 320),
        Order("Palacete das rosas", "P4A5P4A5/E2--E2--", 360),
        Order("Biblioteca antiga", "Q7E2Q7E2", 420),
        Order("O grande painel", "A1Q3A1Q3/E6P4E6P4", 500),
    ]

    /// Ferramentas de quem começa.
    public static let starters: [Machine] = [.belt, .pottery]

    /// O que é preciso ter para fazer uma peça.
    public static func tools(for tile: Tile) -> Set<Machine> {
        var tools: Set<Machine> = [.belt, .pottery]
        for layer in 0..<tile.layerCount {
            let quarters = (0..<4).map { tile.quarter($0, layer: layer) }
            let glazes = quarters.compactMap { $0?.glaze }
            if glazes.contains(where: { $0 != 0 }) { tools.insert(.glazer) }
            if glazes.contains(where: { $0.nonzeroBitCount > 1 }) { tools.insert(.mixer) }
            guard Set(quarters).count > 1 else { continue }
            tools.formUnion([.saw, .rubble])
            // Metades leste e oeste saem prontas da serra; as outras precisam girar.
            if quarters[0] != quarters[1] || quarters[2] != quarters[3] { tools.insert(.lathe) }
            if quarters.count(where: { $0 != nil }) > 2 || Set(quarters.compactMap { $0 }).count > 1
                || (quarters[0] != nil) == (quarters[2] != nil) { tools.insert(.press) }
        }
        if tile.layerCount == 2 { tools.insert(.press) }
        return tools
    }

    /// Dá para montar: com duas camadas, a de cima precisa se apoiar em algum quarto da de baixo.
    public static func isPossible(_ tile: Tile) -> Bool {
        switch tile.layerCount {
        case 0: false
        case 1: true
        default: (0..<4).contains { tile.quarter($0) != nil && tile.quarter($0, layer: 1) != nil }
        }
    }
}
