import DefenseKit

/// O cenário de uma fase, que decide cores e enfeites.
public enum Scenery: String, Sendable { case field, river, marsh, coffee, crossroads, mountain, stream, night }

/// Uma fase da campanha. Não entra no arquivo salvo.
public struct Stage: Sendable {
    public typealias Group = SpawnGroup<EnemyKind>

    public let name: String
    public let intro: String
    public let scenery: Scenery
    public let routes: [Route]
    /// Onde dá para construir.
    public let spots: [Place]
    public let gold: Int
    /// Moedas que o povo junta a cada nova onda, a partir da segunda.
    public let income: Int
    /// Segundos de folga entre o fim de uma onda e o começo da seguinte.
    public let breakSeconds: Int
    /// Ajuste da vida dos inimigos nesta fase.
    public let healthScale: Double
    public let heroStart: Place
    public let waves: [[Group]]

    public static let pathWidth = 1.3

    /// O ponto de qualquer rota mais perto de `place`.
    public func nearestPath(to place: Place) -> (place: Place, gap: Double)? {
        routes.map { route in
            let near = route.nearest(to: place)
            return (route.point(at: near.distance), near.gap)
        }.min { $0.gap < $1.gap }
    }

    func defaultRally(for spot: Int) -> Place { nearestPath(to: spots[spot])!.place }

    /// Inimigos de uma onda, somados por tipo, na ordem em que aparecem.
    public func roster(ofWave wave: Int) -> [(kind: EnemyKind, count: Int)] {
        guard waves.indices.contains(wave) else { return [] }
        var result: [(kind: EnemyKind, count: Int)] = []
        for group in waves[wave] {
            if let index = result.firstIndex(where: { $0.kind == group.kind }) {
                result[index].count += group.count
            } else {
                result.append((group.kind, group.count))
            }
        }
        return result
    }
}

/// `count` inimigos, um a cada `every` segundos, a partir de `after` segundos.
private func g(
    _ kind: EnemyKind, _ count: Int, every: Double = 1, after: Double = 0, route: Int = 0
) -> Stage.Group {
    Stage.Group(kind, count, spacing: Int(every * 60), delay: Int(after * 60), route: route)
}

extension Stage {
    public static let all: [Stage] = [
        Stage(
            name: "Porteira", intro: "As visagens descobriram a porteira aberta.", scenery: .field,
            routes: [Route([
                Place(-1, 3), Place(3.5, 3), Place(6.5, 4.2), Place(6.3, 7.6), Place(9, 9.4), Place(12.5, 8),
                Place(13, 4.5), Place(15.8, 2.8), Place(18, 5), Place(21, 6.5),
            ])],
            spots: [
                Place(3.2, 4.4), Place(5, 5.8), Place(7.8, 6.9), Place(9.9, 7.9), Place(14.3, 7.3), Place(14.5, 5),
                Place(16.6, 5.4), Place(18.2, 3.2),
            ],
            gold: 230, income: 30, breakSeconds: 18, healthScale: 1.3, heroStart: Place(12.9, 6.4),
            waves: [
                [g(.visagem, 6, every: 1.4)],
                [g(.visagem, 10, every: 1)],
                [g(.visagem, 6), g(.saci, 5, every: 0.9, after: 7)],
                [g(.visagem, 14, every: 0.8)],
                [g(.saci, 12, every: 0.7)],
                [g(.corpoSeco, 3, every: 2.5), g(.visagem, 10, every: 0.9, after: 4)],
                [g(.visagem, 12, every: 0.6), g(.saci, 10, every: 0.6, after: 9)],
                [g(.corpoSeco, 6, every: 2), g(.saci, 8, every: 0.8, after: 8)],
                [g(.visagem, 24, every: 0.5), g(.corpoSeco, 4, every: 2, after: 6)],
                [g(.corpoSeco, 9, every: 1.5), g(.saci, 14, every: 0.6, after: 6), g(.lobisomem, 1, after: 16)],
            ]),
        Stage(
            name: "Ponte Velha", intro: "Quem voa não precisa da ponte.", scenery: .river,
            routes: [Route([
                Place(-1, 9), Place(4, 9), Place(6, 6.5), Place(4.5, 3.5), Place(8, 2), Place(11.5, 3.8),
                Place(11.5, 7.5), Place(14.5, 9.5), Place(17.5, 7.5), Place(21, 7),
            ])],
            spots: [
                Place(2.8, 10.4), Place(3.6, 7.5), Place(3.9, 5.4), Place(7.2, 3.8), Place(9.4, 4), Place(13, 5.4),
                Place(13.7, 7.5), Place(15.9, 7), Place(17.5, 9.1),
            ],
            gold: 240, income: 45, breakSeconds: 18, healthScale: 1.35, heroStart: Place(11.8, 6),
            waves: [
                [g(.visagem, 10, every: 1)],
                [g(.saci, 10, every: 0.8)],
                [g(.visagem, 10, every: 0.8), g(.morcego, 3, every: 1.5, after: 6)],
                [g(.corpoSeco, 5, every: 2), g(.visagem, 10, every: 0.7, after: 5)],
                [g(.morcego, 9, every: 1)],
                [g(.lobisomem, 3, every: 3), g(.saci, 10, every: 0.7, after: 6)],
                [g(.corpoSeco, 8, every: 1.4), g(.morcego, 6, every: 1, after: 8)],
                [g(.visagem, 30, every: 0.4), g(.lobisomem, 3, every: 2.5, after: 8)],
                [g(.morcego, 14, every: 0.7), g(.corpoSeco, 6, every: 1.6, after: 4)],
                [g(.lobisomem, 7, every: 1.8), g(.saci, 16, every: 0.5, after: 6)],
                [g(.corpoSeco, 12, every: 1.1), g(.morcego, 10, every: 0.8, after: 6), g(.lobisomem, 4, every: 2, after: 12)],
            ]),
        Stage(
            name: "Brejo", intro: "Vêm dos dois lados do brejo, e uma feiticeira vem junto.", scenery: .marsh,
            routes: [
                Route([
                    Place(-1, 2.5), Place(4, 2.5), Place(7, 4.3), Place(10, 6), Place(13.5, 6.2), Place(16, 8.5),
                    Place(21, 9),
                ]),
                Route([
                    Place(-1, 9.5), Place(4, 9.5), Place(7, 7.8), Place(10, 6), Place(13.5, 6.2), Place(16, 8.5),
                    Place(21, 9),
                ]),
            ],
            spots: [
                Place(3, 3.9), Place(3, 8.1), Place(6.9, 6.05), Place(9.2, 4.2), Place(10, 7.6), Place(12, 4.6),
                Place(12.4, 7.6), Place(14.2, 8.8), Place(16.8, 7.2), Place(17.2, 10.2),
            ],
            gold: 270, income: 60, breakSeconds: 18, healthScale: 1.0, heroStart: Place(12, 6.1),
            waves: [
                [g(.visagem, 7), g(.visagem, 7, route: 1)],
                [g(.saci, 8, every: 0.8), g(.saci, 8, every: 0.8, after: 4, route: 1)],
                [g(.corpoSeco, 4, every: 2), g(.visagem, 10, every: 0.8, route: 1)],
                [g(.morcego, 6, every: 1), g(.morcego, 6, every: 1, after: 3, route: 1)],
                [g(.feiticeira, 1, after: 4), g(.visagem, 16, every: 0.6), g(.corpoSeco, 4, every: 2, route: 1)],
                [g(.lobisomem, 4, every: 2), g(.saci, 12, every: 0.6, after: 3, route: 1)],
                [g(.corpoSeco, 7, every: 1.4), g(.corpoSeco, 7, every: 1.4, route: 1), g(.feiticeira, 2, every: 5, after: 5)],
                [g(.morcego, 12, every: 0.7), g(.lobisomem, 5, every: 1.8, route: 1)],
                [g(.visagem, 24, every: 0.4), g(.visagem, 24, every: 0.4, route: 1), g(.feiticeira, 2, every: 4, after: 3)],
                [g(.lobisomem, 6, every: 1.5), g(.lobisomem, 6, every: 1.5, after: 1, route: 1)],
                [g(.corpoSeco, 10, every: 1), g(.morcego, 12, every: 0.8, after: 4, route: 1), g(.feiticeira, 3, every: 3, after: 4)],
                [g(.mapinguari, 1), g(.lobisomem, 6, every: 1.6, after: 4, route: 1), g(.saci, 16, every: 0.5, after: 10)],
            ]),
        Stage(
            name: "Cafezal", intro: "A Cuca quer dormir no arraial. Não deixe.", scenery: .coffee,
            routes: [Route([
                Place(3, -1), Place(3, 4), Place(4.5, 8.5), Place(8.5, 9.8), Place(12, 8.2), Place(11.5, 4.5),
                Place(14, 2), Place(17.2, 3.5), Place(17, 8), Place(18.5, 13),
            ])],
            spots: [
                Place(4.5, 2.8), Place(5.4, 6.8), Place(7, 8.2), Place(9.7, 7.9), Place(13.1, 4.9), Place(13.6, 7.2),
                Place(14.5, 3.6), Place(15.8, 5.6), Place(16.1, 9.8), Place(18.4, 7.8),
            ],
            gold: 270, income: 75, breakSeconds: 18, healthScale: 1.1, heroStart: Place(11.6, 6.2),
            waves: [
                [g(.visagem, 14, every: 0.8)],
                [g(.saci, 14, every: 0.6)],
                [g(.corpoSeco, 6, every: 1.6), g(.morcego, 6, every: 1, after: 5)],
                [g(.lobisomem, 5, every: 1.8), g(.visagem, 14, every: 0.6, after: 3)],
                [g(.mula, 2, every: 5), g(.saci, 10, every: 0.7, after: 4)],
                [g(.corpoSeco, 10, every: 1.2), g(.feiticeira, 2, every: 5, after: 4)],
                [g(.morcego, 16, every: 0.6), g(.mula, 2, every: 4, after: 5)],
                [g(.lobisomem, 9, every: 1.3), g(.feiticeira, 2, every: 4, after: 4)],
                [g(.mula, 5, every: 2.4), g(.visagem, 26, every: 0.4, after: 3)],
                [g(.mapinguari, 2, every: 6), g(.morcego, 14, every: 0.7, after: 5)],
                [g(.corpoSeco, 14, every: 0.9), g(.lobisomem, 8, every: 1.4, after: 5), g(.feiticeira, 3, every: 3, after: 6)],
                [g(.cuca, 1), g(.saci, 20, every: 0.8, after: 10), g(.lobisomem, 6, every: 2, after: 22)],
            ]),
        Stage(
            name: "Encruzilhada", intro: "Duas estradas, duas saídas. O meio decide.", scenery: .crossroads,
            routes: [
                Route([Place(-1, 4), Place(4, 4), Place(8, 6.2), Place(12, 6.2), Place(16, 3.5), Place(21, 3.5)]),
                Route([Place(4, 13), Place(5, 9.5), Place(8, 6.2), Place(12, 6.2), Place(15.5, 9), Place(21, 9)]),
            ],
            spots: [
                Place(2.8, 5.4), Place(3.8, 8.8), Place(5.4, 6.4), Place(6.6, 9.4), Place(7.6, 4.4), Place(8.7, 7.7),
                Place(11.3, 7.8), Place(11.6, 4.6), Place(14.8, 6.3), Place(17, 5), Place(17, 7.5),
            ],
            gold: 400, income: 130, breakSeconds: 18, healthScale: 0.92, heroStart: Place(10, 6.2),
            waves: [
                [g(.visagem, 10, every: 0.8), g(.visagem, 10, every: 0.8, after: 3, route: 1)],
                [g(.corpoSeco, 5, every: 1.8), g(.saci, 10, every: 0.7, after: 2, route: 1)],
                [g(.lobisomem, 4, every: 2), g(.morcego, 8, every: 0.8, after: 2, route: 1)],
                [g(.maeDoOuro, 2, every: 4), g(.visagem, 20, every: 0.5, route: 1)],
                [g(.mula, 3, every: 3), g(.corpoSeco, 8, every: 1.3, route: 1)],
                [g(.feiticeira, 2, every: 4, after: 2), g(.lobisomem, 6, every: 1.5), g(.saci, 14, every: 0.5, after: 4, route: 1)],
                [g(.maeDoOuro, 4, every: 2.5), g(.morcego, 12, every: 0.7, route: 1)],
                [g(.mapinguari, 1), g(.mapinguari, 1, after: 4, route: 1), g(.visagem, 20, every: 0.5, after: 3)],
                [g(.mula, 5, every: 2), g(.feiticeira, 3, every: 3, route: 1), g(.corpoSeco, 10, every: 1, route: 1)],
                [g(.lobisomem, 9, every: 1.2), g(.lobisomem, 9, every: 1.2, after: 2, route: 1)],
                [g(.maeDoOuro, 7, every: 1.8), g(.mapinguari, 2, every: 6, after: 4, route: 1)],
                [g(.mula, 6, every: 1.6), g(.mula, 6, every: 1.6, after: 4, route: 1), g(.feiticeira, 3, every: 3, after: 5)],
                [g(.mapinguari, 3, every: 5), g(.corpoSeco, 14, every: 0.8, route: 1), g(.maeDoOuro, 6, every: 2, after: 8)],
            ]),
        Stage(
            name: "Serra", intro: "O caminho dá voltas, e eles vêm mais fortes.", scenery: .mountain,
            routes: [Route([
                Place(-1, 1.8), Place(8, 1.8), Place(15.5, 2), Place(17.8, 4), Place(15.5, 5.8), Place(8, 5.6),
                Place(3.2, 6.2), Place(2.5, 8.4), Place(5, 10), Place(12, 9.8), Place(21, 9.6),
            ])],
            spots: [
                Place(3.9, 3.4), Place(6.3, 3.5), Place(5.3, 7.7), Place(7.6, 7.5), Place(12.6, 3.95),
                Place(10, 7.65), Place(15.2, 3.9), Place(13.2, 7.7), Place(16.1, 7.7), Place(18.7, 6.3),
            ],
            gold: 320, income: 95, breakSeconds: 18, healthScale: 1.14, heroStart: Place(8, 5.6),
            waves: [
                [g(.visagem, 16, every: 0.7)],
                [g(.corpoSeco, 8, every: 1.4)],
                [g(.saci, 20, every: 0.5), g(.morcego, 6, every: 1, after: 5)],
                [g(.lobisomem, 7, every: 1.6), g(.visagem, 14, every: 0.6, after: 3)],
                [g(.mula, 4, every: 2.5), g(.feiticeira, 2, every: 4, after: 2)],
                [g(.maeDoOuro, 5, every: 2), g(.corpoSeco, 8, every: 1.2, after: 3)],
                [g(.mapinguari, 2, every: 6), g(.saci, 16, every: 0.6, after: 4)],
                [g(.lobisomem, 12, every: 1), g(.feiticeira, 3, every: 3, after: 3)],
                [g(.morcego, 20, every: 0.5), g(.maeDoOuro, 5, every: 2, after: 5)],
                [g(.mula, 9, every: 1.6), g(.corpoSeco, 12, every: 1, after: 3)],
                [g(.mapinguari, 3, every: 4.5), g(.feiticeira, 3, every: 3, after: 4)],
                [g(.visagem, 50, every: 0.25), g(.lobisomem, 10, every: 1.2, after: 5)],
                [g(.maeDoOuro, 9, every: 1.5), g(.mula, 8, every: 1.6, after: 5)],
                [g(.cuca, 1), g(.mapinguari, 3, every: 6, after: 8), g(.corpoSeco, 14, every: 1, after: 14)],
            ]),
        Stage(
            name: "Igarapé", intro: "A água traz uns, a mata traz outros.", scenery: .stream,
            routes: [
                Route([
                    Place(-1, 3), Place(5, 3), Place(9, 2.2), Place(13, 3.5), Place(14, 6.5), Place(17, 8), Place(21, 8),
                ]),
                Route([
                    Place(3, 13), Place(3.5, 9), Place(7, 7.3), Place(10.5, 9), Place(14, 9.6), Place(17, 8),
                    Place(21, 8),
                ]),
            ],
            spots: [
                Place(2, 8.8), Place(3, 1.5), Place(5.5, 9.4), Place(5.6, 4.6), Place(7.9, 9.4), Place(8.2, 3.9),
                Place(10.7, 3.9), Place(11.7, 7.8), Place(14.1, 8.1), Place(15.4, 5.6), Place(17.2, 6.4),
                Place(17.5, 9.6),
            ],
            gold: 500, income: 190, breakSeconds: 18, healthScale: 0.87, heroStart: Place(16, 7.7),
            waves: [
                [g(.visagem, 14, every: 0.7), g(.saci, 10, every: 0.7, after: 3, route: 1)],
                [g(.corpoSeco, 6, every: 1.5), g(.corpoSeco, 6, every: 1.5, after: 2, route: 1)],
                [g(.morcego, 10, every: 0.8), g(.lobisomem, 5, every: 1.8, route: 1)],
                [g(.mula, 3, every: 2.5), g(.visagem, 24, every: 0.4, route: 1)],
                [g(.maeDoOuro, 4, every: 2), g(.maeDoOuro, 3, every: 2, after: 3, route: 1)],
                [g(.feiticeira, 3, every: 3, after: 2), g(.corpoSeco, 12, every: 0.9), g(.saci, 16, every: 0.5, route: 1)],
                [g(.mapinguari, 2, every: 5), g(.mula, 5, every: 2, after: 3, route: 1)],
                [g(.lobisomem, 10, every: 1), g(.feiticeira, 4, every: 2, after: 2), g(.lobisomem, 10, every: 1, after: 3, route: 1), g(.feiticeira, 4, every: 2, after: 5, route: 1)],
                [g(.morcego, 18, every: 0.5), g(.maeDoOuro, 6, every: 1.6, after: 4, route: 1)],
                [g(.mapinguari, 3, every: 4), g(.feiticeira, 4, every: 2.5, after: 3, route: 1), g(.corpoSeco, 10, every: 1, route: 1)],
                [g(.mula, 8, every: 1.4), g(.mula, 8, every: 1.4, after: 3, route: 1)],
                [g(.visagem, 40, every: 0.3), g(.lobisomem, 14, every: 0.9, after: 3, route: 1)],
                [g(.maeDoOuro, 14, every: 1.1), g(.mapinguari, 4, every: 4, after: 2, route: 1)],
                [g(.cuca, 1), g(.mula, 8, every: 1.8, after: 6, route: 1), g(.feiticeira, 4, every: 3, after: 5, route: 1)],
            ]),
        Stage(
            name: "Noite do Boitatá", intro: "Dois caminhos, uma só defesa, e a cobra de fogo no fim.",
            scenery: .night,
            routes: [
                Route([
                    Place(-1, 2.5), Place(4, 2.5), Place(7, 4.5), Place(4.5, 7.5), Place(7, 9.8), Place(10, 10.2),
                    Place(10, 13),
                ]),
                Route([
                    Place(21, 2.5), Place(16, 2.5), Place(13, 4.5), Place(15.5, 7.5), Place(13, 9.8), Place(10, 10.2),
                    Place(10, 13),
                ]),
            ],
            spots: [
                Place(3, 4), Place(4.4, 5.4), Place(5, 10.6), Place(6.2, 1.8), Place(6.9, 7), Place(8.8, 8.6),
                Place(11.2, 8.6), Place(13.1, 7), Place(13.8, 1.8), Place(15, 10.6), Place(15.6, 5.4), Place(17, 4),
            ],
            gold: 600, income: 240, breakSeconds: 20, healthScale: 0.9, heroStart: Place(10, 10),
            waves: [
                [g(.visagem, 14, every: 0.7), g(.visagem, 14, every: 0.7, route: 1)],
                [g(.saci, 14, every: 0.6), g(.corpoSeco, 6, every: 1.4, route: 1)],
                [g(.lobisomem, 4, every: 2), g(.morcego, 8, every: 0.9, after: 3, route: 1)],
                [g(.mula, 2, every: 3), g(.mula, 2, every: 3, after: 4, route: 1)],
                [g(.maeDoOuro, 5, every: 1.8), g(.corpoSeco, 10, every: 1, route: 1)],
                [g(.mapinguari, 1), g(.mapinguari, 1, route: 1), g(.saci, 20, every: 0.5, after: 5)],
                [g(.feiticeira, 3, every: 3, after: 2), g(.lobisomem, 10, every: 1), g(.visagem, 20, every: 0.5, route: 1)],
                [g(.maeDoOuro, 6, every: 1.5), g(.maeDoOuro, 6, every: 1.5, after: 2, route: 1)],
                [g(.mula, 7, every: 1.5), g(.corpoSeco, 14, every: 0.8, route: 1), g(.feiticeira, 3, every: 3, after: 3, route: 1)],
                [g(.mapinguari, 3, every: 4), g(.lobisomem, 12, every: 1, after: 2, route: 1)],
                [g(.cuca, 1), g(.morcego, 24, every: 0.5, after: 5, route: 1)],
                [g(.mula, 10, every: 1.2), g(.mula, 10, every: 1.2, after: 3, route: 1)],
                [g(.mapinguari, 4, every: 3.5), g(.maeDoOuro, 10, every: 1.2, after: 3, route: 1), g(.feiticeira, 4, every: 2.5, after: 3)],
                [g(.visagem, 50, every: 0.25), g(.lobisomem, 16, every: 0.8, after: 3, route: 1)],
                [g(.boitata, 1), g(.mapinguari, 3, every: 6, after: 8, route: 1), g(.saci, 30, every: 0.7, after: 12, route: 1), g(.mula, 6, every: 3, after: 20)],
            ]),
    ]
}
