import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum SignpostTechnique: CaseIterable, Sendable {
    /// Dois números seguidos já estão no tabuleiro.
    case consecutive
    /// A seta só pode levar a uma casa.
    case onlyNext
    /// Só uma seta pode trazer até a casa.
    case onlyPrevious
    /// O mesmo, depois de contar as casas entre os números conhecidos.
    case counting
    /// Todos os outros destinos da seta, ou todas as outras origens, levam a um absurdo.
    case onlySurvivor

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: SignpostDifficulty {
        switch self {
        case .consecutive, .onlyNext, .onlyPrevious: .easy
        case .counting: .medium
        case .onlySurvivor: .hard
        }
    }
}

/// Uma ligação justificada.
public struct SignpostStep: Equatable, Sendable {
    public let technique: SignpostTechnique
    public let from: Int
    public let to: Int
    /// Se o argumento olha a casa de chegada, e não a de partida.
    public var isBackward = false
    /// Os outros destinos, ou as outras origens, que foram descartados por suposição.
    public var rejected: [Int] = []
}

/// O que se sabe em um momento do raciocínio: as ligações e os números que elas dão. Um bit por casa.
struct SignpostPosition: Sendable {
    private let rays: [UInt64]
    private let count: Int
    private let last: Int
    private(set) var next: [Int?]
    private var previous: [Int?]
    /// O começo de cada trecho, guardado no fim dele, e o fim, guardado no começo.
    private var head: [Int]
    private var tail: [Int]
    /// Quantas casas tem o trecho, guardado no começo dele.
    private var length: [Int]
    /// 0 onde não se sabe.
    private var numbers: [Int]
    /// Um bit por número com dono.
    private var taken: UInt64 = 0
    private(set) var linkCount = 0
    /// Alguma casa ficou sem seguinte ou sem anterior.
    private(set) var isBroken = false
    /// Ligações feitas por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0

    init(_ board: SignpostBoard) {
        count = board.count
        last = board.last
        rays = (0..<board.count).map { board.targets(of: $0).reduce(0) { $0 | 1 << UInt64($1) } }
        next = Array(repeating: nil, count: count)
        previous = next
        head = Array(0..<count)
        tail = head
        length = Array(repeating: 1, count: count)
        numbers = board.numbers.map { $0 ?? 0 }
        for number in numbers where number > 0 { taken |= 1 << UInt64(number) }
    }

    var isComplete: Bool { linkCount == count - 1 && !isBroken }

    private static func list(_ mask: UInt64) -> [Int] {
        var rest = mask, result: [Int] = []
        while rest != 0 {
            result.append(rest.trailingZeroBitCount)
            rest &= rest - 1
        }
        return result
    }

    // MARK: Ligações

    mutating func link(_ from: Int, _ to: Int) {
        guard next[from] != to else { return }
        guard fits(from, to) else {
            isBroken = true
            return
        }
        let start = head[from], end = tail[to]
        next[from] = to
        previous[to] = from
        linkCount += 1
        head[end] = start
        tail[start] = end
        length[start] += length[to]
        // O lado que tem número numera o outro.
        if numbers[from] > 0, numbers[to] == 0 {
            var cell: Int? = to, number = numbers[from]
            while let current = cell {
                number += 1
                give(number, to: current)
                cell = next[current]
            }
        } else if numbers[to] > 0, numbers[from] == 0 {
            var cell: Int? = from, number = numbers[to]
            while let current = cell {
                number -= 1
                give(number, to: current)
                cell = previous[current]
            }
        }
    }

    private mutating func give(_ number: Int, to cell: Int) {
        numbers[cell] = number
        taken |= 1 << UInt64(number)
    }

    /// Se a ligação segue a seta, junta duas pontas soltas de trechos diferentes e combina com os números.
    private func fits(_ from: Int, _ to: Int) -> Bool {
        guard rays[from] >> UInt64(to) & 1 == 1, next[from] == nil, previous[to] == nil, head[from] != to else { return false }
        let (a, b) = (numbers[from], numbers[to])
        /// Se os números estão todos sem dono e dentro da sequência.
        func areFree(_ range: ClosedRange<Int>) -> Bool {
            range.lowerBound >= 1 && range.upperBound <= count && range.allSatisfy { taken >> UInt64($0) & 1 == 0 }
        }
        return switch (a > 0, b > 0) {
        case (true, true): b == a + 1
        case (true, false): areFree(a + 1 ... a + length[to])
        case (false, true): areFree(b - length[head[from]] ... b - 1)
        case (false, false): true
        }
    }

    /// Por casa, os destinos que ainda servem. 0 nas que já têm um e na última.
    private func options() -> [UInt64] {
        (0..<count).map { from in
            guard next[from] == nil, from != last else { return 0 }
            return Self.list(rays[from]).reduce(0) { fits(from, $1) ? $0 | 1 << UInt64($1) : $0 }
        }
    }

    private func origins(_ options: [UInt64]) -> [UInt64] {
        var result = Array(repeating: UInt64(0), count: count)
        for (from, mask) in options.enumerated() { for to in Self.list(mask) { result[to] |= 1 << UInt64(from) } }
        return result
    }

    private func needsNext(_ cell: Int) -> Bool { next[cell] == nil && cell != last }
    private func needsPrevious(_ cell: Int) -> Bool { previous[cell] == nil && numbers[cell] != 1 }

    // MARK: Conclusões

    /// As ligações sem alternativa, ou `nil` se alguma casa ficou sem nenhuma.
    private func forced(_ options: [UInt64], _ technique: SignpostTechnique?) -> [SignpostStep]? {
        let origins = origins(options)
        var steps: [SignpostStep] = []
        for cell in 0..<count where needsNext(cell) {
            guard options[cell] != 0 else { return nil }
            guard options[cell].nonzeroBitCount == 1 else { continue }
            let to = options[cell].trailingZeroBitCount
            steps.append(SignpostStep(
                technique: technique ?? (numbers[cell] > 0 && numbers[to] > 0 ? .consecutive : .onlyNext), from: cell, to: to))
        }
        for cell in 0..<count where needsPrevious(cell) {
            guard origins[cell] != 0 else { return nil }
            guard origins[cell].nonzeroBitCount == 1 else { continue }
            let from = origins[cell].trailingZeroBitCount
            steps.append(SignpostStep(
                technique: technique ?? (numbers[cell] > 0 && numbers[from] > 0 ? .consecutive : .onlyPrevious),
                from: from, to: cell, isBackward: true))
        }
        return steps
    }

    /// Tira os destinos que não combinam com a contagem: cada casa guarda os números que ainda pode ter, e os de casas
    /// ligadas, ou que podem se ligar, precisam ser seguidos. `nil` se não sobra número para alguma casa.
    private func counted(_ options: [UInt64]) -> [UInt64]? {
        let all = (UInt64(1) << UInt64(count) - 1) << 1
        var options = options
        var places = numbers.map { $0 > 0 ? 1 << UInt64($0) : all & ~taken }
        var changed = true
        while changed {
            changed = false
            func narrow(_ cell: Int, _ mask: UInt64) {
                let rest = places[cell] & mask
                if rest != places[cell] {
                    places[cell] = rest
                    changed = true
                }
            }
            for from in 0..<count {
                if let to = next[from] {
                    narrow(from, places[to] >> 1)
                    narrow(to, places[from] << 1)
                } else if from != last {
                    for to in Self.list(options[from]) where places[from] << 1 & places[to] == 0 {
                        options[from] &= ~(1 << UInt64(to))
                        changed = true
                    }
                    narrow(from, Self.list(options[from]).reduce(0) { $0 | places[$1] } >> 1)
                }
            }
            let origins = origins(options)
            for to in 0..<count where needsPrevious(to) {
                narrow(to, Self.list(origins[to]).reduce(0) { $0 | places[$1] } << 1)
            }
            // Um número que só cabe em uma casa é dela, e o de uma casa decidida sai das outras.
            var once: UInt64 = 0, twice: UInt64 = 0
            for mask in places {
                twice |= once & mask
                once |= mask
            }
            guard once == all, !places.contains(0) else { return nil }
            for cell in 0..<count {
                let own = places[cell] & ~twice
                if own != 0 { narrow(cell, own) }
                if places[cell].nonzeroBitCount == 1 { for other in 0..<count where other != cell { narrow(other, ~places[cell]) } }
            }
            guard !places.contains(0) else { return nil }
        }
        return options
    }

    /// Faz todas as ligações sem alternativa. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        while !isBroken {
            guard let steps = forced(options(), nil) else {
                isBroken = true
                break
            }
            if steps.isEmpty { return true }
            for step in steps where !isBroken && next[step.from] != step.to {
                link(step.from, step.to)
                chainLength += 1
            }
        }
        return false
    }

    /// Se supor a ligação leva a um absurdo, o tamanho da cadeia até ele.
    private func refute(_ from: Int, _ to: Int) -> Int? {
        var trial = self
        trial.chainLength = 0
        trial.link(from, to)
        return trial.propagate() ? nil : trial.chainLength
    }

    /// Casas em que só uma escolha resiste, com as outras derrubadas uma a uma. Com `shortest`, só a mais fácil de acompanhar.
    private func survivors(_ options: [UInt64], shortest: Bool) -> [SignpostStep] {
        let origins = origins(options)
        var chains: [Int: Int?] = [:]
        func chain(_ from: Int, _ to: Int) -> Int? {
            if let known = chains[from * 64 + to] { return known }
            let result = refute(from, to)
            chains[from * 64 + to] = .some(result)
            return result
        }
        var found: [(step: SignpostStep, work: Int)] = []
        func look(_ choices: [Int], _ pair: (Int) -> (Int, Int), isBackward: Bool) {
            guard choices.count > 1 else { return }
            var work = 0, alive: [Int] = []
            for choice in choices {
                if let length = chain(pair(choice).0, pair(choice).1) { work += length + 1 } else { alive.append(choice) }
                if alive.count > 1 { return }
            }
            guard let only = alive.first else { return }
            found.append((SignpostStep(
                technique: .onlySurvivor, from: pair(only).0, to: pair(only).1, isBackward: isBackward,
                rejected: choices.filter { $0 != only }), work))
        }
        for cell in 0..<count {
            look(Self.list(options[cell]), { (cell, $0) }, isBackward: false)
            look(Self.list(origins[cell]), { ($0, cell) }, isBackward: true)
        }
        guard shortest else { return found.map(\.step) }
        return found.min { $0.work < $1.work }.map { [$0.step] } ?? []
    }

    /// As conclusões da técnica mais simples que ainda conclui algo, ou `nil` se há um absurdo.
    func steps(upTo difficulty: SignpostDifficulty, shortest: Bool) -> [SignpostStep]? {
        guard !isBroken, let easy = forced(options(), nil) else { return nil }
        guard easy.isEmpty, difficulty >= .medium else { return easy }
        guard let counted = counted(options()), let medium = forced(counted, .counting) else { return nil }
        guard medium.isEmpty, difficulty >= .hard else { return medium }
        return survivors(counted, shortest: shortest)
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que dar um passo por vez, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: SignpostDifficulty) -> Bool {
        while propagate() {
            guard let steps = steps(upTo: difficulty, shortest: false) else { return false }
            if steps.isEmpty { return true }
            for step in steps where !isBroken { link(step.from, step.to) }
        }
        return false
    }

    /// Todos os destinos da casa com menos deles, para dividir a busca.
    var branches: (from: Int, targets: [Int])? {
        let options = options()
        return (0..<count).filter(needsNext).min { options[$0].nonzeroBitCount < options[$1].nonzeroBitCount }
            .map { ($0, Self.list(options[$0])) }
    }
}

public enum SignpostSolver {
    public enum Outcome: Equatable, Sendable {
        /// A casa seguinte de cada uma. Como cada passo é uma prova, esta é a única solução.
        case solved([Int?])
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro não admite solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, só com os números impressos.
    public static func deduce(_ board: SignpostBoard, upTo difficulty: SignpostDifficulty) -> (steps: [SignpostStep], outcome: Outcome) {
        var position = SignpostPosition(board)
        var steps: [SignpostStep] = []
        while let found = position.steps(upTo: difficulty, shortest: true) {
            guard let step = found.first else { return (steps, position.isComplete ? .solved(position.next) : .stuck) }
            steps.append(step)
            position.link(step.from, step.to)
        }
        return (steps, .contradiction)
    }

    /// Quantas ligações o nível deixa por fazer, ou `nil` se o tabuleiro é impossível.
    static func undecided(_ board: SignpostBoard, upTo difficulty: SignpostDifficulty) -> Int? {
        var position = SignpostPosition(board)
        return position.deduceAll(upTo: difficulty) ? board.count - 1 - position.linkCount : nil
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: SignpostBoard) -> SignpostDifficulty? {
        SignpostDifficulty.allCases.first { undecided(board, upTo: $0) == 0 }
    }

    /// A única solução, ou `nil` se não foi provado que há exatamente uma.
    ///
    /// Deduzir até o fim já é uma prova, e bem mais rápida; a busca completa só entra se o raciocínio para.
    public static func uniqueSolution(of board: SignpostBoard) -> [Int?]? {
        var position = SignpostPosition(board)
        guard position.deduceAll(upTo: .hard) else { return nil }
        if position.isComplete { return position.next }
        return if case .unique(let next) = solutions(of: board) { next } else { nil }
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra.
        case unique([Int?])
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como tabuleiro recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições. Usa só as regras do nível fácil.
    public static func solutions(of board: SignpostBoard, nodeBudget: Int = 20_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(SignpostPosition(board))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [[Int?]] = []

        mutating func explore(_ start: SignpostPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            guard let (from, targets) = position.branches else {
                found.append(position.next)
                return
            }
            // Os ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for to in targets {
                var branch = position
                branch.link(from, to)
                explore(branch)
            }
        }
    }
}
