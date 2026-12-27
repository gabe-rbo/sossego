import SuiteCore

enum FloodGenerator {
    static func start(options: FloodOptions, seed: UInt64) throws -> FloodState {
        let options = options.isValid ? options : FloodOptions(level: options.level)
        var random = SeededGenerator(seed: seed ^ UInt64(options.side * 8 + options.colors) << 48)
        let size = GridSize(rows: options.side, columns: options.side)
        while true {
            let cells = (0..<size.count).map { _ in random.int(below: options.colors) }
            guard Set(cells).count == options.colors, let draft = FloodState(size: size, cells: cells, colors: options.colors, limit: 1) else { continue }
            guard let path = FloodSolver(draft).solve() else { throw CancellationError() }
            return FloodState(size: size, cells: cells, colors: options.colors, limit: path.count + options.level.slack(over: path.count))!
        }
    }
}
