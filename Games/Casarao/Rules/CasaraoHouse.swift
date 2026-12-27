import SuiteCore

/// Um lugar da casa: um cômodo inteiro ou um ladrilho do corredor.
public enum Place: Hashable, Codable, Sendable {
    /// 0…8, na ordem de `Clue.rooms`.
    case room(Int)
    case hall(GridPoint)

    public var room: Int? { if case .room(let index) = self { index } else { nil } }
}

/// A planta do casarão, a mesma em toda partida.
public enum House {
    static let plan = [
        "CCCCC.AAAA.LLLLLL.MMMM",
        "CCCCC.AAAA.LLLLLL.MMMM",
        "CCCCC.AAAA.LLLLLL.MMMM",
        "......................",
        "VVVV..............EEEE",
        "VVVV.~~~~~..~~~~~.EEEE",
        "VVVV.~~~~~..~~~~~.EEEE",
        "VVVV.~~~~~..~~~~~.EEEE",
        "VVVV..............EEEE",
        "......................",
        "PPPPPP.SSSSSSSS.HHHHHH",
        "PPPPPP.SSSSSSSS.HHHHHH",
        "PPPPPP.SSSSSSSS.HHHHHH",
    ].map(Array.init)
    private static let letters: [Character] = ["C", "A", "L", "M", "V", "E", "P", "S", "H"]

    public static let size = GridSize(rows: plan.count, columns: plan[0].count)

    /// O primeiro e o último ladrilho de cada cômodo, que é sempre um retângulo.
    public static let corners: [(first: GridPoint, last: GridPoint)] = letters.map { letter in
        let cells = size.points.filter { plan[$0.row][$0.column] == letter }
        return (cells.first!, cells.last!)
    }

    public struct Door: Hashable, Sendable {
        public let room: Int
        /// O ladrilho do cômodo encostado na porta e o do corredor, do outro lado dela.
        public let inside: GridPoint
        public let outside: GridPoint
    }

    public static let doors: [Door] = [
        (0, (2, 3), (3, 3)), (0, (1, 4), (1, 5)), (1, (2, 7), (3, 7)), (2, (2, 13), (3, 13)), (2, (1, 11), (1, 10)),
        (3, (2, 19), (3, 19)), (4, (4, 2), (3, 2)), (4, (6, 3), (6, 4)), (5, (6, 18), (6, 17)), (5, (8, 20), (9, 20)),
        (6, (10, 2), (9, 2)), (6, (11, 5), (11, 6)), (7, (10, 9), (9, 9)), (7, (10, 13), (9, 13)),
        (8, (10, 18), (9, 18)), (8, (11, 16), (11, 15)),
    ].map { Door(room: $0.0, inside: GridPoint($0.1.0, $0.1.1), outside: GridPoint($0.2.0, $0.2.1)) }

    /// Da adega à cocheira e da biblioteca à capela, por baixo da casa.
    public static let passages: [Int: Int] = [1: 8, 8: 1, 2: 6, 6: 2]

    /// Onde cada personagem começa, em volta da fonte.
    public static let starts = [(4, 6), (4, 15), (8, 15), (8, 6), (6, 10), (6, 11)].map { Place.hall(GridPoint($0.0, $0.1)) }

    public static func isHall(_ point: GridPoint) -> Bool { size.contains(point) && plan[point.row][point.column] == "." }
    public static func isGarden(_ point: GridPoint) -> Bool { size.contains(point) && plan[point.row][point.column] == "~" }
    public static func room(at point: GridPoint) -> Int? {
        size.contains(point) ? letters.firstIndex(of: plan[point.row][point.column]) : nil
    }

    public static func contains(_ place: Place) -> Bool {
        switch place {
        case .room(let index): letters.indices.contains(index)
        case .hall(let point): isHall(point)
        }
    }

    /// Passos de um lugar a cada outro, pelos corredores. Entrar em um cômodo termina a caminhada.
    public static func steps(from start: Place, limit: Int = .max) -> [Place: Int] {
        var found = [start: 0], queue = [start], next = 0
        while next < queue.count {
            let place = queue[next], step = found[place]! + 1
            next += 1
            guard step <= limit else { break }
            func reach(_ other: Place) {
                guard found[other] == nil else { return }
                found[other] = step
                if other.room == nil { queue.append(other) }
            }
            switch place {
            case .room(let room):
                for door in doors where door.room == room { reach(.hall(door.outside)) }
            case .hall(let point):
                for other in size.neighbors(of: point) where isHall(other) { reach(.hall(other)) }
                for door in doors where door.outside == point { reach(.room(door.room)) }
            }
        }
        return found
    }
}
