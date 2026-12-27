/// Uma região: quem a tem inteira ganha tropas a mais no começo da vez.
public struct Region: Sendable {
    public let name: String
    public let bonus: Int
    /// Onde escrever o nome, na escala do mapa.
    public let label: MapPoint
    public let territories: [Int]
}

/// Um mapa inteiro: nomes, regiões, quem é vizinho de quem e o desenho.
public struct World: Sendable {
    public let names: [String]
    public let region: [Int]
    public let regions: [Region]
    /// Vizinhos de cada terra em ordem crescente, por terra ou por barco.
    public let neighbors: [[Int]]
    /// Pares ligados só por barco.
    public let routes: [[Int]]
    public let shape: WorldShape
    /// Um canto de mar para mostrar os dados.
    public let diceSpot: MapPoint

    public var count: Int { names.count }
    public func areNeighbors(_ a: Int, _ b: Int) -> Bool { neighbors[a].contains(b) }

    fileprivate struct Draft {
        var name: String
        var bonus: Int
        var label: (Double, Double)
        var places: [(name: String, x: Double, y: Double)]
        var reach = 6.4
        var isIsland = false
    }

    fileprivate init(width: Int, height: Int, seed: UInt64, dice: (Double, Double), routes: [(String, String)], _ drafts: [Draft]) {
        var names: [String] = [], region: [Int] = [], regions: [Region] = [], sites: [WorldShape.Site] = []
        for (index, draft) in drafts.enumerated() {
            let first = names.count
            for place in draft.places {
                names.append(place.name)
                region.append(index)
                sites.append(.init(x: place.x, y: place.y, reach: draft.reach, region: index, isIsland: draft.isIsland))
            }
            regions.append(Region(name: draft.name, bonus: draft.bonus, label: MapPoint(draft.label.0, draft.label.1), territories: Array(first..<names.count)))
        }
        let shape = WorldShape(width: width, height: height, sites: sites, seed: seed)
        let boats = routes.map { [names.firstIndex(of: $0.0)!, names.firstIndex(of: $0.1)!].sorted() }
        var neighbors = [Set<Int>](repeating: [], count: names.count)
        for pair in shape.touching + boats {
            neighbors[pair[0]].insert(pair[1])
            neighbors[pair[1]].insert(pair[0])
        }
        self.names = names
        self.region = region
        self.regions = regions
        self.neighbors = neighbors.map { $0.sorted() }
        self.routes = boats
        self.shape = shape
        diceSpot = MapPoint(dice.0, dice.1)
    }
}

extension World {
    /// Seis regiões em volta de um mar interno, com um arquipélago no meio.
    static let innerSea = World(
        width: 100, height: 62, seed: 11, dice: (93, 9),
        routes: [("Três Picos", "Boca da Mata"), ("Desfiladeiro", "Farol"), ("Mirante", "Porto Raso"), ("Concha", "Igarapé"), ("Coral", "Restinga")],
        [
            Draft(name: "Serrania", bonus: 5, label: (10, 1.5), places: [
                ("Pedra Alta", 9, 9), ("Neblina", 19, 7), ("Três Picos", 29, 9), ("Mirante", 8, 18),
                ("Grota Fria", 18, 17), ("Desfiladeiro", 28, 19), ("Sopé", 18, 27),
            ]),
            Draft(name: "Mata Funda", bonus: 7, label: (61, 1.5), places: [
                ("Boca da Mata", 46, 7), ("Clareira", 56, 9), ("Jequitibá", 66, 7), ("Cipoal", 76, 10), ("Igarapé", 50, 17),
                ("Samambaia", 60, 19), ("Onça", 70, 18), ("Cachoeira", 81, 20), ("Vereda", 65, 28), ("Sumaúma", 74, 28),
            ]),
            Draft(name: "Ermo", bonus: 4, label: (90, 24), places: [
                ("Poço Seco", 84, 31), ("Miragem", 93, 39), ("Duna Grande", 81, 41), ("Lajedo", 89, 50), ("Cacimba", 78, 51), ("Espinheiro", 70, 43),
            ]),
            Draft(name: "Ilhas do Sal", bonus: 2, label: (63, 37), places: [
                ("Farol", 39, 28), ("Concha", 49.6, 30.6), ("Salina", 41.5, 37), ("Coral", 51, 38.5),
            ], reach: 5.4, isIsland: true),
            Draft(name: "Baixio", bonus: 5, label: (6, 59), places: [
                ("Porto Raso", 8, 36.5), ("Várzea", 18, 38), ("Lagoa Mansa", 27, 35), ("Arrozal", 8, 46),
                ("Olaria", 17, 47), ("Pontilhão", 27, 45), ("Juncal", 13, 55), ("Moinho", 24, 54),
            ]),
            Draft(name: "Pontal", bonus: 3, label: (47, 59), places: [
                ("Barra Velha", 38, 50), ("Mangue", 47, 53), ("Restinga", 55.5, 49.5), ("Enseada", 58, 56), ("Cabo", 66, 53),
            ]),
        ])

    /// Quatro regiões nas duas margens de um rio largo, para partidas curtas.
    static let twoShores = World(
        width: 84, height: 52, seed: 5, dice: (43, 9),
        routes: [("Cais", "Alvorada"), ("Ponte Caída", "Ilhota"), ("Ilhota", "Sentinela"), ("Ilhota", "Barranco"), ("Barranco", "Foz")],
        [
            Draft(name: "Planalto", bonus: 4, label: (10, 2.5), places: [
                ("Nascente", 9, 11.5), ("Campina", 20, 10), ("Cruzeiro", 31, 11), ("Ribeirão", 10.5, 22),
                ("Forja", 21, 20), ("Cais", 32, 21), ("Ponte Caída", 21, 30),
            ], reach: 6),
            Draft(name: "Sertãozinho", bonus: 3, label: (34, 50), places: [
                ("Barranco", 32, 43), ("Curral", 21, 41), ("Umbuzeiro", 10, 33), ("Aroeira", 11, 44), ("Ilhota", 38, 33),
            ], reach: 5.8),
            Draft(name: "Litoral", bonus: 4, label: (62, 50), places: [
                ("Foz", 51.5, 43), ("Farolete", 62, 42), ("Trapiche", 73, 42), ("Sentinela", 52, 34), ("Coqueiral", 62, 32), ("Maresia", 75.5, 31),
            ], reach: 6),
            Draft(name: "Alto da Serra", bonus: 4, label: (72, 2.5), places: [
                ("Alvorada", 50, 19), ("Geada", 53, 10), ("Cume", 62.5, 10.5), ("Pinheiral", 73.5, 11), ("Mirador", 61, 21), ("Garganta", 75, 21.5),
            ], reach: 6),
        ])
}
