import SuiteCore

/// O que se pode concluir do que um lugar viu e ouviu.
///
/// Para cada carta, guarda em bits quem ainda pode tê-la: um bit por lugar e mais um para a solução. É o caderno da
/// pessoa e a memória do computador.
public struct CaseFile: Equatable, Sendable {
    /// Quais fatos entram nas contas.
    struct Attention: Equatable, Sendable {
        /// Quem disse não ter nada. Recebe a pergunta e o lugar.
        var noticesPass: @Sendable (Int, Int) -> Bool = { _, _ in true }
        /// Quem mostrou uma das três a outra pessoa tem uma das três.
        var usesAnswers = true
        /// Quantas cartas cada um tem, e que cada carta tem um só dono.
        var counts = true

        static let full = Attention()
        static func == (_: Self, _: Self) -> Bool { true }
    }

    /// Alguém tem ao menos uma destas cartas.
    struct Clause: Equatable, Sendable {
        let seat: Int
        let mask: UInt32
    }

    public let players: Int
    let handCounts: [Int]
    /// Por carta, quem pode tê-la.
    private(set) var owners: [UInt8]
    private(set) var clauses: [Clause] = []
    /// Acusações erradas: as três juntas não são a solução.
    private(set) var refuted: [Theory] = []
    private let attention: Attention
    /// Os fatos se contradizem. Não acontece com fatos verdadeiros.
    private(set) var isBroken = false

    private var solutionBit: UInt8 { 1 << UInt8(players) }

    public init(_ table: CasaraoRules.State, seat: Int) { self.init(table, seat: seat, attention: .full) }

    init(_ table: CasaraoRules.State, seat me: Int, attention: Attention) {
        players = table.players
        handCounts = table.handCounts
        self.attention = attention
        let everyone = UInt8((1 << (table.players + 1)) - 1)
        owners = Array(repeating: everyone & ~(1 << UInt8(me)), count: Clue.count)
        for card in 0..<Clue.count {
            switch table.holder[card] {
            case CasaraoRules.State.hidden: break
            case CasaraoRules.State.solution: owners[card] = 1 << UInt8(table.players)
            case let seat: owners[card] = 1 << UInt8(seat)
            }
        }
        for (index, inquiry) in table.inquiries.enumerated() {
            for seat in inquiry.passed(players: players) where seat != me && attention.noticesPass(index, seat) {
                for clue in inquiry.theory.clues { owners[clue.rawValue] &= ~(1 << UInt8(seat)) }
            }
            guard let seat = inquiry.answerer, seat != me else { continue }
            if let shown = inquiry.shown {
                owners[shown.rawValue] = 1 << UInt8(seat)
            } else if attention.usesAnswers {
                clauses.append(Clause(seat: seat, mask: inquiry.theory.clues.reduce(0) { $0 | 1 << UInt32($1.rawValue) }))
            }
        }
        // Quem acusou errado mostrou a todos que as três juntas não são a resposta.
        let answer = table.solution
        refuted = table.accusations.map(\.theory).filter { $0 != answer }
        propagate()
    }

    // MARK: Consulta

    public func isOwned(_ clue: Clue, by seat: Int) -> Bool { owners[clue.rawValue] == 1 << UInt8(seat) }
    public func canOwn(_ clue: Clue, _ seat: Int) -> Bool { owners[clue.rawValue] & 1 << UInt8(seat) != 0 }
    public func isSolution(_ clue: Clue) -> Bool { owners[clue.rawValue] == solutionBit }
    public func canBeSolution(_ clue: Clue) -> Bool { owners[clue.rawValue] & solutionBit != 0 }

    /// As respostas que ainda não caíram.
    func theories() -> [Theory] {
        let left = Clue.Kind.allCases.map { Clue.of($0).filter(canBeSolution) }
        return left[0].flatMap { suspect in
            left[1].flatMap { tool in left[2].map { Theory(suspect, tool, $0) } }
        }.filter { !refuted.contains($0) }
    }

    /// A resposta, quando só sobra uma.
    public var answer: Theory? {
        let left = Clue.Kind.allCases.map { Clue.of($0).filter(canBeSolution) }
        guard left.allSatisfy({ $0.count == 1 }) else { return nil }
        return Theory(left[0][0], left[1][0], left[2][0])
    }

    // MARK: Conclusões

    private static func bits(_ mask: UInt8) -> Int { mask.nonzeroBitCount }

    /// Tira conclusões até não sobrar nenhuma nova.
    private mutating func propagate() {
        var changed = true
        func masks(_ kind: Clue.Kind) -> Range<Int> { kind == .suspect ? 0..<6 : kind == .tool ? 6..<12 : 12..<21 }
        while changed, !isBroken {
            let before = owners
            // Uma de cada tipo está na solução.
            for kind in Clue.Kind.allCases {
                let cards = masks(kind)
                let possible = cards.filter { owners[$0] & solutionBit != 0 }
                if possible.isEmpty { isBroken = true; return }
                if possible.count == 1 { owners[possible[0]] = solutionBit }
                if let known = cards.first(where: { owners[$0] == solutionBit }) {
                    for card in cards where card != known { owners[card] &= ~solutionBit }
                }
            }
            for theory in refuted {
                let open = theory.clues.filter { !isSolution($0) }
                if open.isEmpty { isBroken = true; return }
                if open.count == 1 { owners[open[0].rawValue] &= ~solutionBit }
            }
            if attention.counts {
                for seat in 0..<players {
                    let bit: UInt8 = 1 << UInt8(seat)
                    let sure = owners.count { $0 == bit }, possible = owners.count { $0 & bit != 0 }
                    if sure > handCounts[seat] || possible < handCounts[seat] { isBroken = true; return }
                    if sure == handCounts[seat], possible > sure {
                        for card in owners.indices where owners[card] != bit { owners[card] &= ~bit }
                    } else if possible == handCounts[seat], possible > sure {
                        for card in owners.indices where owners[card] & bit != 0 { owners[card] = bit }
                    }
                }
            }
            clauses = clauses.filter { clause in
                !Clue.all.contains { clause.mask & 1 << UInt32($0.rawValue) != 0 && isOwned($0, by: clause.seat) }
            }
            for clause in clauses {
                let possible = Clue.all.filter { clause.mask & 1 << UInt32($0.rawValue) != 0 && canOwn($0, clause.seat) }
                if possible.isEmpty { isBroken = true; return }
                if possible.count == 1 { owners[possible[0].rawValue] = 1 << UInt8(clause.seat) }
            }
            if owners.contains(0) { isBroken = true; return }
            changed = owners != before
        }
    }

    /// O mesmo caso, supondo que a carta é deste dono.
    private func assuming(_ card: Int, _ bit: UInt8) -> CaseFile {
        var next = self
        next.owners[card] = bit
        next.propagate()
        return next
    }

    // MARK: Mundos possíveis

    /// Uma divisão completa das cartas que respeita tudo o que se sabe, ou `nil` se não há ou se `nodes` acabou.
    func deal(nodes: inout Int, random: inout SeededGenerator) -> [UInt8]? {
        if isBroken { return nil }
        nodes -= 1
        if nodes < 0 { return nil }
        // A carta com menos donos possíveis, para errar cedo.
        guard let card = owners.indices.filter({ Self.bits(owners[$0]) > 1 }).min(by: { Self.bits(owners[$0]) < Self.bits(owners[$1]) })
        else { return owners }
        for bit in random.shuffled((0...players).map { UInt8(1) << UInt8($0) }.filter { owners[card] & $0 != 0 }) {
            if let found = assuming(card, bit).deal(nodes: &nodes, random: &random) { return found }
            if nodes < 0 { return nil }
        }
        return nil
    }

    /// Se ainda há uma divisão das cartas com esta resposta. Se a busca não terminar, supõe que há.
    func allows(_ theory: Theory, nodes limit: Int = 400) -> Bool {
        var next = self
        for clue in theory.clues {
            guard next.canBeSolution(clue) else { return false }
            next = next.assuming(clue.rawValue, solutionBit)
            if next.isBroken { return false }
        }
        var nodes = limit, random = SeededGenerator(seed: 1)
        return next.deal(nodes: &nodes, random: &random) != nil || nodes < 0
    }

    /// Divisões possíveis sorteadas, cada uma com o dono de cada carta (`players` é a solução). Parte de uma e troca
    /// pares de cartas, sempre respeitando o que se sabe.
    func worlds(_ count: Int, random: inout SeededGenerator) -> [[UInt8]] {
        // Um começo infeliz custa caro; recomeçar com outro sorteio é barato.
        var start: [UInt8]?
        for _ in 0..<60 where start == nil {
            var nodes = 80
            start = deal(nodes: &nodes, random: &random)
        }
        guard var world = start?.map({ UInt8($0.trailingZeroBitCount) }) else { return [] }
        let free = owners.indices.filter { Self.bits(owners[$0]) > 1 }
        guard free.count > 1 else { return [world] }
        let solution = UInt8(players)
        func isAllowed(_ world: [UInt8]) -> Bool {
            for clause in clauses {
                var mask = clause.mask, found = false
                while mask != 0 {
                    if world[mask.trailingZeroBitCount] == UInt8(clause.seat) { found = true; break }
                    mask &= mask - 1
                }
                if !found { return false }
            }
            return !refuted.contains { $0.clues.allSatisfy { world[$0.rawValue] == solution } }
        }
        var result: [[UInt8]] = []
        result.reserveCapacity(count)
        for step in 1...(count * 14 + 60) {
            let a = free[random.int(below: free.count)], b = free[random.int(below: free.count)]
            let (first, second) = (world[a], world[b])
            if first != second, owners[a] & 1 << second != 0, owners[b] & 1 << first != 0,
               first != solution && second != solution || Clue(rawValue: a).kind == Clue(rawValue: b).kind {
                world.swapAt(a, b)
                if !isAllowed(world) { world.swapAt(a, b) }
            }
            if step > 60, step % 14 == 0 { result.append(world) }
        }
        return result
    }
}
