import SuiteCore

public enum MancalaSide: UInt8, CaseIterable, Codable, Hashable, Sendable {
    /// Começa.
    case south
    case north

    public var opposite: MancalaSide { self == .south ? .north : .south }
    public var name: String { self == .south ? "Sul" : "Norte" }
    public var seat: Seat { Seat(Int(rawValue)) }

    /// A primeira casa e o armazém deste lado, contando as catorze covas na ordem da semeadura.
    public var firstHouse: Int { self == .south ? 0 : 7 }
    public var store: Int { self == .south ? 6 : 13 }
    public var houses: Range<Int> { firstHouse..<firstHouse + 6 }
}

/// Cada regra é independente das outras.
public struct MancalaRuleSet: Codable, Hashable, Sendable {
    public enum Sweep: String, CaseIterable, Codable, Hashable, Sendable {
        /// As sementes que sobram ficam com o dono das casas em que estão.
        case owner
        /// Ficam com quem esvaziou o próprio lado.
        case finisher

        public var name: String { self == .owner ? "O dono das casas" : "Quem ficou sem sementes" }
    }

    /// Sementes em cada casa no começo.
    public var seeds: Int
    /// Terminar no próprio armazém dá outra jogada.
    public var givesExtraTurn: Bool
    /// Terminar em uma casa sua vazia captura mesmo que a casa da frente também esteja vazia.
    public var capturesAgainstEmpty: Bool
    public var sweep: Sweep

    public init(seeds: Int = 4, givesExtraTurn: Bool = true, capturesAgainstEmpty: Bool = false, sweep: Sweep = .owner) {
        self.seeds = seeds
        self.givesExtraTurn = givesExtraTurn
        self.capturesAgainstEmpty = capturesAgainstEmpty
        self.sweep = sweep
    }

    public static let seedCounts = [3, 4, 5, 6]
}

/// O que uma jogada fez, em ordem. A tela mostra passo a passo.
public struct MancalaTrace: Hashable, Sendable {
    public let origin: Int
    /// A cova em que caiu cada semente.
    public internal(set) var sown: [Int] = []
    /// As casas esvaziadas pela captura: a sua, onde caiu a última semente, e a da frente.
    public internal(set) var captured: [Int] = []
    /// No fim da partida, quem levou as sementes que sobraram.
    public internal(set) var sweeper: MancalaSide?
}

/// As catorze covas na ordem da semeadura: seis casas do sul, o armazém do sul, seis casas do norte e o armazém do norte.
public struct MancalaPosition: Hashable, Sendable {
    public let rules: MancalaRuleSet
    private(set) var pits: SIMD16<UInt8>
    public private(set) var sideToMove: MancalaSide

    public init(rules: MancalaRuleSet = MancalaRuleSet()) {
        self.rules = rules
        sideToMove = .south
        pits = .zero
        for side in MancalaSide.allCases {
            for house in side.houses { pits[house] = UInt8(rules.seeds) }
        }
    }

    /// `nil` se a posição é impossível.
    public init?(pits: [Int], sideToMove: MancalaSide, rules: MancalaRuleSet = MancalaRuleSet()) {
        guard pits.count == 14, pits.allSatisfy({ (0...rules.seeds * 12).contains($0) }),
              pits.reduce(0, +) == rules.seeds * 12 else { return nil }
        self.rules = rules
        self.sideToMove = sideToMove
        self.pits = .zero
        for (index, count) in pits.enumerated() { self.pits[index] = UInt8(count) }
    }

    // MARK: Consulta

    public subscript(pit: Int) -> Int { Int(pits[pit]) }
    public var counts: [Int] { (0..<14).map { self[$0] } }
    public func store(of side: MancalaSide) -> Int { self[side.store] }

    @inline(__always) func isEmpty(_ side: MancalaSide) -> Bool {
        for house in side.houses where pits[house] != 0 { return false }
        return true
    }

    /// A partida acaba assim que um dos lados fica sem sementes nas casas.
    public var isOver: Bool { isEmpty(.south) || isEmpty(.north) }

    public func isLegal(_ house: Int) -> Bool { sideToMove.houses.contains(house) && pits[house] > 0 && !isOver }
    public var legalHouses: [Int] { sideToMove.houses.filter(isLegal) }

    /// Onde cairia a última semente de `house`.
    public func landing(of house: Int) -> Int {
        // A volta tem treze covas, porque o armazém do adversário é pulado.
        let skipped = sideToMove.opposite.store
        var pit = house
        for _ in 0..<(self[house] % 13) {
            pit = (pit + 1) % 14
            if pit == skipped { pit = (pit + 1) % 14 }
        }
        return pit
    }

    // MARK: Jogar

    /// Joga sem conferir se é legal.
    @inline(__always) public func playing(_ house: Int) -> MancalaPosition {
        var trace: MancalaTrace?
        return playing(house, trace: &trace)
    }

    public func trace(of house: Int) -> MancalaTrace {
        var trace: MancalaTrace? = MancalaTrace(origin: house)
        _ = playing(house, trace: &trace)
        return trace!
    }

    @inline(__always) private func playing(_ house: Int, trace: inout MancalaTrace?) -> MancalaPosition {
        var next = self
        let side = sideToMove, skipped = side.opposite.store
        var hand = next.pits[house], pit = house
        next.pits[house] = 0
        while hand > 0 {
            pit = pit == 13 ? 0 : pit + 1
            if pit == skipped { pit = pit == 13 ? 0 : pit + 1 }
            next.pits[pit] += 1
            hand -= 1
            trace?.sown.append(pit)
        }
        if side.houses.contains(pit), next.pits[pit] == 1 {
            let opposite = 12 - pit
            if next.pits[opposite] > 0 || rules.capturesAgainstEmpty {
                next.pits[side.store] += 1 + next.pits[opposite]
                next.pits[pit] = 0
                next.pits[opposite] = 0
                trace?.captured = [pit, opposite]
            }
        }
        let southIsEmpty = next.isEmpty(.south), northIsEmpty = next.isEmpty(.north)
        if southIsEmpty || northIsEmpty {
            if southIsEmpty != northIsEmpty {
                let emptied: MancalaSide = southIsEmpty ? .south : .north
                let sweeper = rules.sweep == .finisher ? emptied : emptied.opposite
                for house in emptied.opposite.houses {
                    next.pits[sweeper.store] += next.pits[house]
                    next.pits[house] = 0
                }
                trace?.sweeper = sweeper
            }
            next.sideToMove = side.opposite
            return next
        }
        if pit != side.store || !rules.givesExtraTurn { next.sideToMove = side.opposite }
        return next
    }
}
