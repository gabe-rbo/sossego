/// Procura todas as dobras possíveis, sem deixar nenhuma de fora: o que ela não acha em `n` dobras não existe.
///
/// Como dobrar mexe em todas as camadas, o que se pode fazer depende só da mancha do papel, não de como se chegou a ela.
/// Manchas repetidas são olhadas uma vez só.
struct VincoSolver {
    let target: Silhouette
    let table: Silhouette
    let goal: VincoGoal
    /// As dobras que podem ser usadas.
    let folds: [Fold.Ready]
    private let targetArea: Int

    init(target: Silhouette, table: Silhouette, goal: VincoGoal, folds: [Fold.Ready] = Fold.ready) {
        (self.target, self.table, self.goal, self.folds) = (target, table, goal, folds)
        targetArea = target.area
    }

    func isDone(_ paper: Silhouette) -> Bool { goal == .shape ? paper == target : paper.isSubset(of: target) }

    private struct Node {
        let paper: Silhouette
        let parent: Int32
        let fold: Int16
    }

    enum Answer: Equatable {
        case found([Fold])
        /// Provado: não há jeito com tantas dobras.
        case none
        case cancelled
    }

    /// O caminho mais curto, com até `limit` dobras.
    func solve(from start: Silhouette, within limit: Int) -> Answer {
        if isDone(start) { return .found([]) }
        guard limit > 0 else { return .none }
        var layers = [[Node(paper: start, parent: 0, fold: 0)]], seen: Set<Silhouette> = [start]
        // A camada da frente é guardada; as últimas uma ou duas dobras são feitas na hora, sem guardar nada.
        for length in 1...limit {
            let stored = max(0, length - 2)
            if stored >= layers.count {
                guard let next = expand(layers[stored - 1], left: limit - stored, seen: &seen) else { return .cancelled }
                layers.append(next)
            }
            for (index, node) in layers[stored].enumerated() {
                if index & 255 == 0, Task.isCancelled { return .cancelled }
                let tail = length == 1 ? last(node.paper).map { [$0] } : lastTwo(node.paper)
                guard let tail else { continue }
                var path = Array(tail.reversed()), place = index
                for layer in layers.dropFirst().reversed() {
                    path.append(folds[Int(layer[place].fold)].fold)
                    place = Int(layer[place].parent)
                }
                return .found(path.reversed())
            }
        }
        return .none
    }

    /// Uma dobra deixa no mínimo metade da mancha: com poucas dobras, papel demais não cabe mais.
    private func canShrink(_ paper: Silhouette, _ left: Int) -> Bool {
        paper.area <= targetArea << min(left, 10) && (goal == .fit || paper.area > targetArea)
    }

    private func expand(_ layer: [Node], left: Int, seen: inout Set<Silhouette>) -> [Node]? {
        var next: [Node] = []
        for (index, node) in layer.enumerated() {
            if index & 255 == 0, Task.isCancelled { return nil }
            for (number, fold) in folds.enumerated() {
                guard let paper = fold(node.paper, table: table), canShrink(paper, left), seen.insert(paper).inserted else { continue }
                next.append(Node(paper: paper, parent: Int32(index), fold: Int16(number)))
            }
        }
        return next
    }

    private func lastTwo(_ paper: Silhouette) -> [Fold]? {
        for fold in folds {
            guard let next = fold(paper, table: table), canShrink(next, 1), let end = last(next) else { continue }
            return [fold.fold, end]
        }
        return nil
    }

    /// A última dobra leva embora tudo o que está fora da área.
    private func last(_ paper: Silhouette) -> Fold? {
        let outside = paper.subtracting(target)
        // Na forma exata, nada fora e mesmo assim diferente quer dizer que falta papel, e dobrar não aumenta a mancha.
        if outside.isEmpty { return nil }
        for fold in folds where outside.isSubset(of: fold.moving) {
            if let next = fold(paper, table: table), isDone(next) { return fold.fold }
        }
        return nil
    }
}
