import SuiteCore

public enum Place: String, Codable, CaseIterable, Sendable {
    case world, village, harbor, mountain
    case ruins1, ruins2, cave1, cave2, tower1, tower2, tower3, castle1, castle2, castle3, lair

    public enum Look: Sendable { case field, town, ruins, cave, tower, castle }

    public var name: String {
        switch self {
        case .world: "Reino de Montalva"
        case .village: "Vila do Riacho"
        case .harbor: "Porto das Velas"
        case .mountain: "Serra Fria"
        case .ruins1, .ruins2: "Ruínas do bosque"
        case .cave1, .cave2: "Gruta da maré"
        case .tower1, .tower2, .tower3: "Torre dos ventos"
        case .castle1, .castle2, .castle3: "Castelo de Nerval"
        case .lair: "Toca do dragão"
        }
    }

    /// O andar, nas masmorras com mais de um.
    public var floor: Int? { rawValue.last.flatMap { $0.wholeNumberValue } }

    public var look: Look {
        switch self {
        case .world: .field
        case .village, .harbor, .mountain: .town
        case .ruins1, .ruins2: .ruins
        case .cave1, .cave2, .lair: .cave
        case .tower1, .tower2, .tower3: .tower
        case .castle1, .castle2, .castle3: .castle
        }
    }

    public var isTown: Bool { look == .town }
    public static let towns: [Place] = [.village, .harbor, .mountain]

    /// Quem aparece por aqui; vazio se é lugar seguro.
    func monsters(at point: GridPoint) -> [Monster] {
        switch self {
        case .village, .harbor, .mountain, .lair: []
        case .world:
            if point.row < 14 { [.snowWolf, .goblin, .iceShard, .snowWolf] }
            else if point.column > 26 { [.crab, .bandit, .blueSlime] }
            // Perto da primeira vila só há bichos fracos.
            else if abs(point.row - 27) + abs(point.column - 9) <= 9 { [.slime, .slime, .bat] }
            else { [.bat, .mushroom, .wolf, .slime] }
        case .ruins1: [.skeleton, .bat, .spider, .mushroom]
        case .ruins2: [.skeleton, .spider, .bat]
        case .cave1: [.jellyfish, .crab, .blueSlime]
        case .cave2: [.jellyfish, .fishman, .blueSlime]
        case .tower1: [.gargoyle, .goblin, .acolyte]
        case .tower2, .tower3: [.gargoyle, .acolyte, .livingArmor]
        case .castle1: [.wraith, .imp, .livingArmor]
        case .castle2, .castle3: [.blackKnight, .wraith, .imp]
        }
    }

    /// O maior grupo de monstros.
    func largestGroup(at point: GridPoint) -> Int {
        switch self {
        case .world where point.row >= 14 && point.column <= 26: 2
        case .world where point.row >= 14: 3
        case .ruins1, .ruins2, .cave1, .cave2: 3
        default: 4
        }
    }
}

public enum Tile: Character, Sendable {
    case floor = ".", path = ":", flowers = "\"", sand = ",", snow = "*", forest = "f", bridge = "="
    case wall = "#", water = "~", peak = "^", tree = "t", roof = "r", house = "w", door = "d", well = "o"

    public var isWalkable: Bool {
        switch self {
        case .floor, .path, .flowers, .sand, .snow, .forest, .bridge: true
        case .wall, .water, .peak, .tree, .roof, .house, .door, .well: false
        }
    }
}

/// O que há dentro de um baú.
public enum Loot: Equatable, Sendable {
    case item(Item, Int)
    case gold(Int)
}

/// Uma coisa ou pessoa numa casa do mapa.
public enum Thing: Sendable {
    /// Leva à casa marcada com a letra, em outro mapa.
    case passage(Place, Character)
    case chest(Loot)
    case person(Person)
    case lever
    /// Abre com a alavanca do mesmo andar.
    case gate
    /// Recupera o grupo e vira o lugar para onde ele volta se cair.
    case spring
    case boss(Monster)
    /// Fecha o caminho até o grupo ter todas as marcas.
    case barrier(needs: [String], text: [String])
}

public struct Person: Sendable {
    public enum Look: Equatable, Sendable { case elder, innkeeper, merchant, smith, child, woman, guardian, sailor, miner, hero(HeroKind) }

    public enum Effect: Sendable {
        case give(Loot, mark: String)
        case join(HeroKind)
        case inn(price: Int)
        case shop([Item])
    }

    struct Line: Sendable {
        /// Vale quando o grupo tem todas estas marcas. A última que vale é a dita.
        var needs: [String] = []
        var pages: [String]
        var effect: Effect?
    }

    public let name: String
    public let look: Look
    let lines: [Line]

    func line(for marks: Set<String>) -> Line {
        lines.last { $0.needs.allSatisfy(marks.contains) } ?? lines[0]
    }
}

/// Um mapa pronto: casas fixas e coisas por letra.
public struct Chart: Sendable {
    public let place: Place
    public let size: GridSize
    public let tiles: [Tile]
    /// Casa de cada letra que não é terreno.
    let letters: [Character: GridPoint]
    public let things: [GridPoint: Thing]

    init(_ place: Place, _ text: String, _ things: [Character: Thing]) {
        let rows = text.split(separator: "\n").map(Array.init)
        precondition(rows.allSatisfy { $0.count == rows[0].count }, "Mapa torto: \(place)")
        self.place = place
        size = GridSize(rows: rows.count, columns: rows[0].count)
        var tiles: [Tile] = [], letters: [Character: GridPoint] = [:]
        for (row, line) in rows.enumerated() {
            for (column, letter) in line.enumerated() {
                if let tile = Tile(rawValue: letter) {
                    tiles.append(tile)
                } else {
                    // Sob uma coisa há o mesmo chão da casa à esquerda ou, se ela não serve, o comum do lugar.
                    let left = column > 0 ? tiles[tiles.count - 1] : .floor
                    tiles.append(left.isWalkable && left != .forest ? left : .floor)
                    precondition(letters[letter] == nil && things[letter] != nil, "Letra \(letter) em \(place)")
                    letters[letter] = GridPoint(row, column)
                }
            }
        }
        precondition(letters.count == things.count, "Faltam letras em \(place)")
        self.tiles = tiles
        self.letters = letters
        self.things = Dictionary(uniqueKeysWithValues: letters.map { ($0.value, things[$0.key]!) })
    }

    public func tile(_ point: GridPoint) -> Tile? { size.contains(point) ? tiles[size.index(point)] : nil }
    public func thing(_ point: GridPoint) -> Thing? { things[point] }

    /// Nome da marca que guarda se um baú, chefe ou alavanca já foi resolvido.
    static func mark(_ place: Place, _ point: GridPoint) -> String { "\(place.rawValue).\(point.row).\(point.column)" }
}
