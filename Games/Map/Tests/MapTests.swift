import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import MapRules

/// Referência lenta e independente: olha o papel, não a lista de vizinhas, e tenta todas as pinturas.
private enum BruteForce {
    static func touching(_ board: MapBoard) -> [Set<Int>] {
        var result = Array(repeating: Set<Int>(), count: board.regionCount)
        for a in board.size.points {
            for b in [GridPoint(a.row + 1, a.column), GridPoint(a.row, a.column + 1)] where board.size.contains(b) {
                let (first, second) = (board.region(at: a)!, board.region(at: b)!)
                if first != second {
                    result[first].insert(second)
                    result[second].insert(first)
                }
            }
        }
        return result
    }

    /// Para em `limit` soluções.
    static func solutions(of board: MapBoard, limit: Int = .max) -> [[MapColor]] {
        let touching = touching(board)
        var colors: [MapColor?] = Array(repeating: nil, count: board.regionCount), found: [[MapColor]] = []
        func fill(_ region: Int) {
            guard found.count < limit else { return }
            guard region < colors.count else {
                found.append(colors.map { $0! })
                return
            }
            for color in MapColor.allCases where board.givens[region] == nil || board.givens[region] == color {
                if touching[region].contains(where: { $0 < region && colors[$0] == color }) { continue }
                colors[region] = color
                fill(region + 1)
            }
            colors[region] = nil
        }
        fill(0)
        return found
    }
}

/// Um mapa pequeno. As cores dadas vêm de uma pintura certa, menos, às vezes, uma.
private func randomBoard(_ random: inout SeededGenerator) throws -> MapBoard {
    let size = GridSize(rows: 6, columns: 8), count = 7 + random.int(below: 3)
    while true {
        guard let cells = try MapDraft.regions(size, count: count, random: &random) else { continue }
        let blank = MapBoard(size: size, cells: cells, givens: Array(repeating: nil, count: count))!
        guard let solution = random.element(of: BruteForce.solutions(of: blank)) else { continue }
        let keep = 3 + random.int(below: 4)
        var givens: [MapColor?] = solution.map { random.chance(keep, in: 10) ? $0 : nil }
        if random.chance(1, in: 6) { givens[random.int(below: count)] = random.element(of: MapColor.allCases) }
        return MapBoard(size: size, cells: cells, givens: givens)!
    }
}

private let allOptions = MapSize.allCases.flatMap { size in
    MapDifficulty.allCases.map { MapOptions(size: size, difficulty: $0) }
}

@Suite struct MapSolverTests {
    @Test func matchesTheReference() throws {
        var random = SeededGenerator(seed: 2), counts = [0, 0, 0], used: [MapTechnique: Int] = [:]
        for round in 0..<560 {
            var board: MapBoard
            if round < 500 {
                board = try randomBoard(&random)
            } else {
                // Mapas maiores, que pedem suposições. Sem uma das cores dadas, quase sempre sobram várias soluções.
                board = try MapRules.newGame(options: MapOptions(difficulty: .hard), seed: UInt64(round)).board
                var givens = board.givens
                givens[random.element(of: givens.indices.filter { givens[$0] != nil })!] = nil
                board = board.with(givens: givens)
            }
            #expect(board.neighbors.map(Set.init) == BruteForce.touching(board))
            let truth = BruteForce.solutions(of: board)
            counts[min(2, truth.count)] += 1
            let expected: MapSolver.Solutions = truth.isEmpty ? .impossible : truth.count == 1 ? .unique(truth[0]) : .multiple
            #expect(MapSolver.solutions(of: board) == expected, "\(board.rows) \(board.colorText)")

            // Cada passo vale em todas as soluções, e o caminho rápido chega ao mesmo ponto que o passo a passo.
            let (steps, _) = MapSolver.deduce(board, upTo: .hard)
            for step in steps {
                used[step.technique, default: 0] += 1
                for change in step.changes {
                    #expect(truth.allSatisfy { change.colors.contains(MapColors($0[change.region])) }, "\(board.rows) \(step)")
                }
            }
            for difficulty in MapDifficulty.allCases {
                let undecided = MapSolver.undecided(board, upTo: difficulty)
                switch MapSolver.deduce(board, upTo: difficulty).outcome {
                case .solved(let colors): #expect(undecided == 0 && truth == [colors])
                case .stuck: #expect(undecided ?? 0 > 0)
                case .contradiction: #expect(undecided == nil && truth.isEmpty)
                }
            }
        }
        print("Mapa, 0/1/2+ soluções:", counts, used)
        #expect(counts.allSatisfy { $0 >= 15 })
        #expect(MapTechnique.allCases.allSatisfy { used[$0, default: 0] >= 30 })
    }

    @Test func stopsAtTheNodeBudget() {
        let board = MapBoard(rows: ["ABCD"], colors: "....")!
        #expect(MapSolver.solutions(of: board) == .multiple)
        #expect(MapSolver.solutions(of: board, nodeBudget: 1) == .unproven)
    }
}

@Suite struct MapGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: MapOptions) throws {
        for seed in UInt64(0)..<4 {
            let state = try MapRules.newGame(options: options, seed: seed)
            let board = state.board
            #expect(board.regionCount == options.size.rawValue)
            #expect(state == MapState(board: board), "a partida começa só com as cores impressas")
            #expect(try MapRules.newGame(options: options, seed: seed) == state)
            guard case .unique(let solution) = MapSolver.solutions(of: board) else {
                Issue.record("sem solução única: \(board.rows) \(board.colorText)")
                continue
            }
            if options.size == .small { #expect(BruteForce.solutions(of: board, limit: 2) == [solution]) }
            #expect(MapRules.status(of: MapState(board: board, colors: solution)!) == .finished(.solved))
            for difficulty in MapDifficulty.allCases {
                let outcome = MapSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(solution) : .stuck), "\(board.rows) \(board.colorText)")
            }
        }
    }

    /// Quem olha precisa saber sem dúvida quem é vizinho de quem.
    @Test(arguments: MapSize.allCases)
    func bordersAreEasyToSee(size: MapSize) throws {
        for seed in UInt64(0)..<6 {
            let board = try MapRules.newGame(options: MapOptions(size: size), seed: seed).board
            var lengths: [Set<Int>: Int] = [:]
            for (a, b) in borders(board.size, board.cells) { lengths[[a, b], default: 0] += 1 }
            #expect(lengths.values.allSatisfy { $0 >= 2 }, "fronteira curta demais")
            for region in 0..<board.regionCount { #expect(board.cells.count { $0 == region } >= 4) }
            for row in 1..<board.size.rows {
                for column in 1..<board.size.columns {
                    let around = [(row - 1, column - 1), (row - 1, column), (row, column), (row, column - 1)]
                        .map { board.region(at: GridPoint($0.0, $0.1))! }
                    #expect(zip(around, around.dropFirst() + around.prefix(1)).contains { $0 == $1 }, "quatro em uma quina")
                }
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try MapRules.newGame(options: MapOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == [
            "AAABCCCDEFFFFFF", "ABBBCCDDEEEGFFH", "AIIBCIDDJEGGFHH", "IIIIIIDDJJGGHHH", "IIKIIIIIJJJHHHH",
            "KKKKIILJJJJHHHH", "KKKKKKLJJMMHHHH", "KKKKKKLJMMMMMMM", "NNNLLLLLLLOOOOM", "NNNLLLLLLOOOOOO",
        ])
        #expect(board.colorText == "4.3.234...4..14")
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<30).map { try MapRules.newGame(options: MapOptions(), seed: $0).board }
        #expect(Set(boards).count == 30)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try MapRules.newGame(options: MapOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `MAP_SAMPLES=100 scripts/jogos rules Map generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["MAP_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var givens = 0, used: [MapTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var board: MapBoard?
                let time = try ContinuousClock().measure {
                    board = try MapRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                givens += board!.givens.count { $0 != nil }
                for step in MapSolver.deduce(board!, upTo: .hard).steps { used[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let techniques = MapTechnique.allCases.map { "\($0) \(used[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Mapa \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms, p95 \(percentile(0.95)) ms,",
                  "máx \(percentile(1)) ms, dadas \(givens / samples); \(techniques)")
        }
    }
}

@Suite struct MapOutlineTests {
    /// O desenho suavizado conta a mesma história que o papel quadriculado.
    @Test func outlineFitsTheRegions() throws {
        for size in MapSize.allCases {
            for seed in UInt64(0)..<8 {
                let board = try MapRules.newGame(options: MapOptions(size: size), seed: seed).board
                let outline = MapOutline(of: board)
                let pairs = Set(outline.borders.map { Set($0.regions.compactMap(\.self)) }.filter { $0.count == 2 })
                #expect(pairs == Set(board.neighbors.indices.flatMap { a in board.neighbors[a].map { Set([a, $0]) } }))
                for region in 0..<board.regionCount {
                    let rings = outline.rings[region]
                    #expect(rings.count >= 1 && rings.allSatisfy { $0.count >= 4 })
                    // O contorno não se parte: pontos seguidos ficam perto.
                    for ring in rings {
                        for (a, b) in zip(ring, ring.dropFirst() + ring.prefix(1)) { #expect(hypot(a.x - b.x, a.y - b.y) < 1) }
                    }
                    let (center, room) = outline.centers[region]
                    #expect(room >= 0.5 && Self.contains(center, rings))
                    for other in 0..<board.regionCount where other != region { #expect(!Self.contains(center, outline.rings[other])) }
                }
                // As áreas somam o papel, menos o que as quinas dele perderam.
                let area = outline.rings.map { rings in rings.map(Self.area).max()! * 2 - rings.map(Self.area).reduce(0, +) }.reduce(0, +)
                #expect(abs(area - Double(board.size.count)) < 2)
            }
        }
    }

    @Test func arrowsReachEveryRegion() throws {
        for size in MapSize.allCases {
            for seed in UInt64(0)..<8 {
                let outline = MapOutline(of: try MapRules.newGame(options: MapOptions(size: size), seed: seed).board)
                for start in outline.centers.indices {
                    var reached: Set = [start], queue = [start]
                    while let region = queue.popLast() {
                        for next in GridDirection.allCases.compactMap({ outline.region(from: region, $0) }) where reached.insert(next).inserted {
                            queue.append(next)
                        }
                    }
                    #expect(reached.count == outline.centers.count)
                }
            }
        }
    }

    @Test func outlineHandlesHoles() {
        let board = MapBoard(rows: ["AAAA", "ABBA", "ABBA", "AAAA"], colors: "..")!
        let outline = MapOutline(of: board)
        #expect(outline.rings.map(\.count) == [2, 1])
        #expect(!Self.contains(MapPoint(x: 2, y: 2), outline.rings[0]) && Self.contains(MapPoint(x: 2, y: 2), outline.rings[1]))
        #expect(outline.centers[1].point == MapPoint(x: 2, y: 2) && outline.centers[1].room == 1)
    }

    private static func area(_ ring: [MapPoint]) -> Double {
        abs(zip(ring, ring.dropFirst() + ring.prefix(1)).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y }) / 2
    }

    /// Regra par-ímpar.
    private static func contains(_ p: MapPoint, _ rings: [[MapPoint]]) -> Bool {
        rings.reduce(false) { inside, ring in
            zip(ring, ring.dropFirst() + ring.prefix(1)).reduce(inside) { inside, side in
                let (a, b) = side
                guard (a.y > p.y) != (b.y > p.y), p.x < a.x + (b.x - a.x) * (p.y - a.y) / (b.y - a.y) else { return inside }
                return !inside
            }
        }
    }
}

@Suite struct MapRulesTests {
    // As três se tocam.
    private let board = MapBoard(rows: ["AABB", "AABB", "CCCC"], colors: "1..")!

    @Test func followsTheRulesContract() throws {
        let start = try MapRules.newGame(options: MapOptions(), seed: 3)
        try checkRules(MapRules.self, options: MapOptions(), seed: 3, choose: { state, random in
            while true {
                let region = random.int(below: state.board.regionCount), color = random.element(of: MapColor.allCases)!
                let move: MapMove = switch random.int(below: 12) {
                case 0: .fillNotes
                case 1: .erase(region: region)
                case 2: .setNotes([.init(region: region, colors: MapColors(color))])
                case 3...6: .paint(region: region, color: color)
                default: .toggleNote(region: region, color: color)
                }
                if MapRules.applying(move, to: state) != nil { return move }
            }
        }, invariant: { state in
            #expect(state.board == start.board)
            #expect(zip(state.board.givens, state.colors).allSatisfy { $0 == nil || $0 == $1 })
        })
        #expect(MapBoard(rows: start.board.rows, colors: start.board.colorText) == start.board)
    }

    @Test func paintingAndNotes() throws {
        var state = MapState(board: board)
        #expect(MapRules.applying(.paint(region: 0, color: .second), to: state) == nil, "cor impressa")
        #expect(MapRules.applying(.erase(region: 0), to: state) == nil)
        #expect(MapRules.applying(.erase(region: 1), to: state) == nil, "nada a apagar")
        #expect(MapRules.applying(.paint(region: 3, color: .first), to: state) == nil, "região que não existe")
        state = try #require(MapRules.applying(.fillNotes, to: state))
        #expect(state.notes.map(\.colors) == [[], [.second, .third, .fourth], [.second, .third, .fourth]])
        state = try #require(MapRules.applying(.paint(region: 1, color: .second), to: state))
        #expect(state.notes.map(\.colors) == [[], [], [.third, .fourth]], "a cor some das anotações da vizinha")
        #expect(MapRules.applying(.toggleNote(region: 1, color: .first), to: state) == nil, "já tem cor")
        #expect(!state.isSolved && state.clashes.isEmpty)
        let clash = try #require(MapRules.applying(.paint(region: 2, color: .first), to: state))
        #expect(clash.clashes == [0, 2] && !clash.isSolved)
        #expect(MapRules.status(of: try #require(MapRules.applying(.paint(region: 2, color: .third), to: clash))) == .finished(.solved))
    }

    @Test func rejectsBrokenBoardsAndSaves() throws {
        #expect(MapBoard(rows: ["AB", "BA"], colors: "..") == nil, "regiões partidas")
        #expect(MapBoard(rows: ["AB", "AB"], colors: ".") == nil, "falta uma cor")
        #expect(MapBoard(rows: ["AB", "A"], colors: "..") == nil, "linhas desiguais")
        #expect(MapBoard(rows: ["AB"], colors: ".5") == nil)
        #expect(MapBoard(rows: [], colors: "") == nil)
        // Encostar só pela quina não é ser vizinha.
        let corner = try #require(MapBoard(rows: ["AB", "CD"], colors: "...."))
        #expect(corner.neighbors == [[1, 2], [0, 3], [0, 3], [1, 2]])

        let state = try #require(MapRules.applying(.paint(region: 1, color: .second), to: MapState(board: board)))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(MapState.self, from: data) == state)
        let text = String(decoding: data, as: UTF8.self)
        let broken = text.replacingOccurrences(of: "\"1..\"", with: "\"3..\"")
        #expect(broken != text)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(MapState.self, from: Data(broken.utf8)) }
    }
}

@Suite struct MapHintTests {
    @Test(arguments: allOptions)
    func hintsAlwaysReachTheSolution(options: MapOptions) throws {
        for seed in UInt64(7)..<10 {
            var state = try MapRules.newGame(options: options, seed: seed)
            var count = 0
            while let hint = MapRules.hint(for: state) {
                #expect(!hint.targets.isEmpty)
                if case .deduction(let technique) = hint.reason { #expect(technique.difficulty <= options.difficulty) } else { Issue.record("\(hint.reason)") }
                state = try #require(MapRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 400)
            }
            #expect(MapRules.status(of: state) == .finished(.solved))
        }
    }

    /// Cores e anotações erradas não atrapalham.
    @Test func hintsRecoverFromMistakes() throws {
        var random = SeededGenerator(seed: 5), phrases: Set<String> = []
        for seed in UInt64(0)..<30 {
            let options = MapOptions(size: .small, difficulty: seed.isMultiple(of: 2) ? .medium : .hard)
            var state = try MapRules.newGame(options: options, seed: seed)
            for region in state.colors.indices {
                let color = random.element(of: MapColor.allCases)!
                let move: MapMove = random.chance(1, in: 3) ? .paint(region: region, color: color) : .toggleNote(region: region, color: color)
                state = MapRules.applying(move, to: state) ?? state
            }
            var count = 0
            while let hint = MapRules.hint(for: state) {
                phrases.insert(hint.explanation)
                state = try #require(MapRules.applying(hint.move, to: state), "\(hint)")
                count += 1
                try #require(count < 400)
            }
            #expect(MapRules.status(of: state) == .finished(.solved))
        }
        print("Mapa, frases das dicas:")
        for phrase in phrases.sorted() { print("•", phrase) }
    }

    @Test func noHintWithoutAUniqueSolution() {
        #expect(MapRules.hint(for: MapState(board: MapBoard(rows: ["AB"], colors: "1.")!)) == nil)
    }
}
