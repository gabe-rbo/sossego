import SuiteCore

/// Dobra uma folha ao acaso e guarda a mancha que sobrou. O desenho só vale se ficar provado que ele pede exatamente
/// tantas dobras, e se as dobras se escondem tanto quanto o nível promete.
enum VincoGenerator {
    static func start(options: VincoOptions, seed: UInt64) throws -> VincoState {
        let folds = min(max(options.folds, VincoOptions.foldCounts.lowerBound), VincoOptions.foldCounts.upperBound)
        let (goal, level) = (options.goal, options.level)
        let salt = UInt64(folds * 16 + goal.rawValue * 4 + level.rawValue)
        var random = SeededGenerator(seed: seed ^ salt << 48)
        // Na folha pequena quase não há desenhos de caber que peçam cinco dobras.
        let side = level == .easy && (folds < 5 || goal == .shape) ? 4 : 6
        let sheet = VincoState.sheet(side), table = VincoState.table(side)
        while true {
            try Task.checkCancellation()
            let (drawing, target) = draft(folds, sheet, table, &random)
            guard isPleasant(target, side: side, folds: folds),
                  VincoSolver(target: target, table: table, goal: goal).solve(from: sheet, within: folds - 1) == .none else { continue }
            let creases = target.visibleCreases
            let plain = VincoSolver(target: target, table: table, goal: goal, folds: Fold.ready.filter { creases.contains($0.fold.crease) })
            switch plain.solve(from: sheet, within: folds) {
            case .found where level != .hard, .none where level == .hard:
                let limit = options.spare == .unlimited ? nil : folds + options.spare.rawValue
                if let state = VincoState(side: side, goal: goal, drawing: drawing, limit: limit) { return state }
            default: continue
            }
        }
    }

    private static func draft(
        _ folds: Int, _ sheet: Silhouette, _ table: Silhouette, _ random: inout SeededGenerator
    ) -> (drawing: [Fold], target: Silhouette) {
        var paper = sheet, drawing: [Fold] = []
        while drawing.count < folds {
            let fold = Fold.ready[random.int(below: Fold.ready.count)]
            guard let next = fold(paper, table: table) else { continue }
            paper = next
            drawing.append(fold.fold)
        }
        return (drawing, paper)
    }

    /// Nem farelo, nem um retângulo ou triângulo simples quando há dobras para mais, nem um desenho todo picotado.
    private static func isPleasant(_ target: Silhouette, side: Int, folds: Int) -> Bool {
        guard target.area * 16 >= side * side * 4 * (folds == 5 ? 2 : 3) else { return false }
        let outline = target.outline, corners = outline.reduce(0) { $0 + $1.count }
        return outline.count == 1 && corners <= 12 && (folds == 2 || corners >= 5)
    }
}
