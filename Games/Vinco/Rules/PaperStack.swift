/// Uma camada do papel: um pedaço convexo da folha, com a frente ou o verso para cima.
public struct PaperLayer: Equatable, Sendable {
    public let corners: [HalfPoint]
    public let showsFront: Bool
}

/// O papel como ele se vê, de baixo para cima. As regras usam só a mancha; isto existe para desenhar.
public struct PaperStack: Equatable, Sendable {
    public private(set) var layers: [PaperLayer]

    public init(layers: [PaperLayer]) { self.layers = layers }

    /// Uma folha quadrada aberta.
    init(square side: Int, at origin: Int) {
        let (a, b) = (2 * origin, 2 * (origin + side))
        layers = [PaperLayer(corners: [HalfPoint(a, a), HalfPoint(b, a), HalfPoint(b, b), HalfPoint(a, b)], showsFront: true)]
    }

    /// O que fica no lugar e o que se levantou, já virado do outro lado. As camadas que viram trocam de ordem.
    public func split(by fold: Fold) -> (kept: PaperStack, moved: PaperStack) {
        var kept: [PaperLayer] = [], moved: [PaperLayer] = []
        for layer in layers {
            if let part = Self.cut(layer.corners, fold.crease, low: !fold.movesLow) {
                kept.append(PaperLayer(corners: part, showsFront: layer.showsFront))
            }
            if let part = Self.cut(layer.corners, fold.crease, low: fold.movesLow) {
                moved.append(PaperLayer(corners: part.map(fold.crease.reflect), showsFront: !layer.showsFront))
            }
        }
        return (PaperStack(layers: kept), PaperStack(layers: moved.reversed()))
    }

    public func folded(by fold: Fold) -> PaperStack {
        let (kept, moved) = split(by: fold)
        return PaperStack(layers: kept.layers + moved.layers)
    }

    /// O pedaço de um polígono convexo de um lado da reta, ou `nil` se não sobra área.
    private static func cut(_ corners: [HalfPoint], _ crease: Crease, low: Bool) -> [HalfPoint]? {
        func side(_ point: HalfPoint) -> Int { (crease.axis.measure(point) - 2 * crease.offset) * (low ? -1 : 1) }
        guard corners.contains(where: { side($0) > 0 }) else { return nil }
        var result: [HalfPoint] = []
        for (index, a) in corners.enumerated() {
            let b = corners[(index + 1) % corners.count], (from, to) = (side(a), side(b))
            if from >= 0 { result.append(a) }
            if from * to < 0 {
                // A divisão é sempre exata: todos os lados seguem as retas de dobra, que se cruzam em meias casas.
                result.append(HalfPoint(a.x + (b.x - a.x) * from / (from - to), a.y + (b.y - a.y) * from / (from - to)))
            }
        }
        return result
    }
}

extension Crease {
    public func reflect(_ point: HalfPoint) -> HalfPoint {
        let c = 2 * offset
        return switch axis {
        case .vertical: HalfPoint(2 * c - point.x, point.y)
        case .horizontal: HalfPoint(point.x, 2 * c - point.y)
        case .rising: HalfPoint(c - point.y, c - point.x)
        case .falling: HalfPoint(point.y + c, point.x - c)
        }
    }
}

/// Folhas prontas para ilustrações, na mesa pequena.
public enum VincoArt {
    public static func stack(_ folds: [Fold]) -> PaperStack {
        folds.reduce(PaperStack(square: 4, at: VincoState.origin(4))) { $0.folded(by: $1) }
    }

    public static func target(_ folds: [Fold]) -> Silhouette {
        folds.reduce(VincoState.sheet(4)) { paper, fold in fold.ready?(paper, table: VincoState.table(4)) ?? paper }
    }
}
