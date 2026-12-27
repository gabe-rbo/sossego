import SuiteCore

/// O que se sabe das mãos alheias, tirado só do que todos viram: quem passou ou comprou não tinha os números das
/// pontas naquela hora.
struct DominoGuess {
    /// Peças de uma mesma mão com a mesma restrição.
    struct Group {
        var count: Int
        /// As peças que podem estar neste grupo.
        var allowed: UInt32
    }

    static let everything: UInt32 = 1 << 28 - 1

    private(set) var groups: [[Group]]
    /// Peças que não estão na mesa nem na minha mão.
    let hidden: [Int]
    private let seat: Int
    private let stockCount: Int

    init(_ table: DominoObservation) {
        seat = table.seat
        stockCount = table.stockCount
        let seen = DominoWorld.mask(table.hand) | DominoWorld.mask(table.line.placed.map(\.tile))
        hidden = DominoTile.all.indices.filter { seen >> UInt32($0) & 1 == 0 }
        var allowed = Self.everything
        if table.openedByRule, case .played(let first, _)? = table.events.first?.action {
            // Ninguém tinha carroça maior; se saiu outra peça, ninguém tinha carroça nem peça mais pesada.
            allowed = DominoWorld.mask(DominoTile.all.filter {
                first.isDouble ? !($0.isDouble && $0 > first) : !$0.isDouble && $0 <= first
            })
        }
        groups = table.handCounts.map { _ in [Group(count: DominoOptions.handSize, allowed: allowed)] }
        for event in table.events where event.seat != table.seat {
            let shut = event.ends.isEmpty ? 0 : event.ends.reduce(0) { $0 | DominoWorld.suits[$1] }
            switch event.action {
            case .played(let tile, _): play(1 << UInt32(tile.index), event.seat)
            case .passed: restrict(event.seat, shut)
            case .drew:
                restrict(event.seat, shut)
                groups[event.seat].append(Group(count: 1, allowed: Self.everything))
            }
        }
        groups[seat] = []
    }

    private mutating func restrict(_ seat: Int, _ shut: UInt32) {
        for index in groups[seat].indices { groups[seat][index].allowed &= ~shut }
    }

    /// Tira a peça do grupo de onde ela saiu. Se pode ter sido de mais de um, junta esses grupos no que ainda é certo.
    private mutating func play(_ tile: UInt32, _ seat: Int) {
        let possible = groups[seat].filter { $0.allowed & tile != 0 && $0.count > 0 }
        guard !possible.isEmpty else { return }
        groups[seat].removeAll { $0.allowed & tile != 0 || $0.count == 0 }
        let merged = Group(
            count: possible.reduce(0) { $0 + $1.count } - 1, allowed: possible.reduce(0) { $0 | $1.allowed })
        if merged.count > 0 { groups[seat].append(merged) }
    }

    /// As peças que este lugar certamente não tem.
    func impossible(for seat: Int) -> UInt32 { ~groups[seat].reduce(0) { $0 | $1.allowed } & Self.everything }

    /// Uma distribuição possível das peças escondidas: as mãos dos outros e o monte.
    func deal(_ random: inout SeededGenerator) -> (hands: SIMD4<UInt32>, stock: [Int]) {
        for _ in 0..<40 { if let deal = attempt(&random, isStrict: true) { return deal } }
        return attempt(&random, isStrict: false)!
    }

    private func attempt(_ random: inout SeededGenerator, isStrict: Bool) -> (hands: SIMD4<UInt32>, stock: [Int])? {
        var slots = groups.enumerated().flatMap { seat, groups in groups.map { (seat: seat, group: $0) } }
        slots.append((-1, Group(count: stockCount, allowed: Self.everything)))
        var hands = SIMD4<UInt32>(repeating: 0)
        var stock: [Int] = []
        func isAllowed(_ tile: Int, _ group: Group) -> Bool { !isStrict || group.allowed >> UInt32(tile) & 1 == 1 }
        // Primeiro as peças com menos lugares possíveis.
        let order = random.shuffled(hidden).map { tile in
            (tile: tile, places: slots.reduce(0) { $0 + (isAllowed(tile, $1.group) ? $1.group.count : 0) })
        }.sorted { $0.places < $1.places }
        for (tile, _) in order {
            let open = slots.indices.filter { isAllowed(tile, slots[$0].group) }
            let total = open.reduce(0) { $0 + slots[$1].group.count }
            guard total > 0 else { return nil }
            var pick = random.int(below: total)
            for index in open {
                pick -= slots[index].group.count
                guard pick < 0 else { continue }
                slots[index].group.count -= 1
                if slots[index].seat < 0 { stock.append(tile) } else { hands[slots[index].seat] |= 1 << UInt32(tile) }
                break
            }
        }
        return (hands, random.shuffled(stock))
    }
}
