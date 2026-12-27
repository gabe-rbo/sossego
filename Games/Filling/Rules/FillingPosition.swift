import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum FillingTechnique: CaseIterable, Sendable {
    /// A região só tem uma casa por onde crescer.
    case onlyExit
    /// Só um número cabe na casa.
    case onlyNumber
    /// Sem a casa, a região não teria espaço para se completar.
    case bottleneck
    /// Os outros números que caberiam na casa, ou as outras saídas da região, levam a um absurdo.
    case onlySurvivor

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: FillingDifficulty {
        switch self {
        case .onlyExit, .onlyNumber: .easy
        case .bottleneck: .medium
        case .onlySurvivor: .hard
        }
    }
}

/// Um número justificado.
public struct FillingStep: Equatable, Sendable {
    public let technique: FillingTechnique
    public let cell: Int
    public let number: Int
    /// A região que justifica.
    public var region: [Int] = []
    /// Os outros números, descartados por suposição.
    public var rejected: [Int] = []
    /// As outras saídas da região, descartadas por suposição.
    public var closedExits: [Int] = []
}

/// O que se sabe em um momento do raciocínio.
///
/// As casas são bits: cada linha tem uma coluna de sobra, sempre vazia, para que um passo de lado não caia na linha vizinha.
struct FillingPosition: Sendable {
    private typealias Mask = UInt128

    private let columns: Int
    private let stride: Int
    /// As casas vazias e, por número, as que já o têm. A posição zero não é usada.
    private var empty: UInt128 = 0
    private var filled: [UInt128] = Array(repeating: 0, count: FillingBoard.highest + 1)
    private(set) var isBroken = false
    /// Números postos por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    private let cellCount: Int

    init(_ size: GridSize, _ values: [Int]) {
        columns = size.columns
        stride = size.columns + 1
        cellCount = size.count
        for (cell, value) in values.enumerated() {
            if value == 0 { empty |= mask(cell) } else { filled[value] |= mask(cell) }
        }
    }

    init(_ board: FillingBoard) { self.init(board.size, board.givens) }

    var openCount: Int { empty.nonzeroBitCount }

    /// Linha por linha. Zero é uma casa vazia.
    var values: [Int] {
        (0..<cellCount).map { cell in (1...FillingBoard.highest).first { filled[$0] & mask(cell) != 0 } ?? 0 }
    }

    func isDecided(_ cell: Int) -> Bool { empty & mask(cell) == 0 }

    mutating func place(_ number: Int, at cell: Int) {
        let mask = mask(cell)
        if empty & mask != 0 {
            empty &= ~mask
            filled[number] |= mask
        } else if filled[number] & mask == 0 {
            isBroken = true
        }
    }

    // MARK: Conjuntos de casas

    private func mask(_ cell: Int) -> Mask { 1 << Mask(cell / columns * stride + cell % columns) }

    /// Os índices das casas, em ordem.
    private func cells(_ mask: Mask) -> [Int] {
        var rest = mask, result: [Int] = []
        while rest != 0 {
            let bit = rest.trailingZeroBitCount
            result.append(bit / stride * columns + bit % stride)
            rest &= rest - 1
        }
        return result
    }

    /// As casas que tocam estas por um lado, e estas.
    private func grown(_ mask: Mask) -> Mask { mask | mask << 1 | mask >> 1 | mask << Mask(stride) | mask >> Mask(stride) }

    /// Tudo o que se alcança a partir de `start` sem sair de `area`.
    private func flood(_ start: Mask, in area: Mask) -> Mask {
        var reached = start
        while true {
            let next = grown(reached) & area | start
            if next == reached { return reached }
            reached = next
        }
    }

    private func groups(in area: Mask) -> [Mask] {
        var rest = area, result: [Mask] = []
        while rest != 0 {
            let group = flood(rest & (~rest + 1), in: area)
            result.append(group)
            rest &= ~group
        }
        return result
    }

    // MARK: O que cabe em cada casa

    /// O que as regiões de agora permitem.
    private struct Survey {
        var regions: [(number: Int, cells: Mask)] = []
        /// Por número, as casas vazias em que ele cabe.
        var allowed: [Mask]
    }

    /// `nil` se alguma casa ou região não tem mais saída.
    private func survey() -> Survey? {
        var survey = Survey(allowed: filled), anyNumber: Mask = 0
        for number in 1...FillingBoard.highest {
            let regions = groups(in: filled[number])
            // Uma casa não pode ligar regiões que, juntas, passariam do número.
            var fits = empty & ~grown(filled[number])
            for cell in cells(empty & ~fits) {
                let mask = mask(cell)
                let size = regions.reduce(1) { grown($1) & mask == 0 ? $0 : $0 + $1.nonzeroBitCount }
                if size <= number { fits |= mask }
            }
            // E o número precisa de espaço para se completar. Uma área ligada com casas bastantes sempre o tem.
            var allowed: Mask = 0
            for group in groups(in: fits | filled[number]) {
                if group.nonzeroBitCount >= number { allowed |= group & empty } else if group & filled[number] != 0 { return nil }
            }
            guard regions.allSatisfy({ $0.nonzeroBitCount <= number }) else { return nil }
            survey.regions += regions.map { (number, $0) }
            survey.allowed[number] = allowed
            anyNumber |= allowed
        }
        return anyNumber == empty ? survey : nil
    }

    // MARK: Conclusões

    /// Tudo o que as regras fáceis concluem de uma vez. `nil` se há um absurdo.
    private func directSteps(_ survey: Survey) -> [FillingStep]? {
        var steps: [FillingStep] = [], decided: [Int: Int] = [:]
        func add(_ step: FillingStep) -> Bool {
            if let other = decided[step.cell] { return other == step.number }
            decided[step.cell] = step.number
            steps.append(step)
            return true
        }
        for (number, region) in survey.regions where region.nonzeroBitCount < number {
            let exits = grown(region) & survey.allowed[number]
            guard exits != 0 else { return nil }
            if exits.nonzeroBitCount == 1 {
                guard add(FillingStep(technique: .onlyExit, cell: cells(exits)[0], number: number, region: cells(region))) else { return nil }
            }
        }
        var once: Mask = 0, twice: Mask = 0
        for number in 1...FillingBoard.highest {
            twice |= once & survey.allowed[number]
            once |= survey.allowed[number]
        }
        for cell in cells(once & ~twice) {
            let number = (1...FillingBoard.highest).first { survey.allowed[$0] & mask(cell) != 0 }!
            guard add(FillingStep(technique: .onlyNumber, cell: cell, number: number)) else { return nil }
        }
        return steps
    }

    /// As casas sem as quais uma região não se completaria.
    private func bottlenecks(_ survey: Survey) -> [FillingStep] {
        var steps: [FillingStep] = [], decided: Set<Int> = []
        for (number, region) in survey.regions where region.nonzeroBitCount < number {
            let area = survey.allowed[number] | filled[number]
            // Uma forma qualquer de completar a região: só as casas dela podem ser indispensáveis.
            var shape = region
            while shape.nonzeroBitCount < number {
                let next = grown(shape) & area & ~shape
                shape |= next & (~next + 1)
            }
            for cell in cells(shape & empty) where flood(region, in: area & ~mask(cell)).nonzeroBitCount < number {
                if decided.insert(cell).inserted {
                    steps.append(FillingStep(technique: .bottleneck, cell: cell, number: number, region: cells(region)))
                }
            }
        }
        return steps
    }

    /// Repete as regras fáceis. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        while !isBroken {
            guard let steps = survey().flatMap(directSteps) else {
                isBroken = true
                return false
            }
            if steps.isEmpty { return true }
            for step in steps { place(step.number, at: step.cell) }
            chainLength += steps.count
        }
        return false
    }

    /// Uma escolha em que só uma opção resiste, com as outras derrubadas uma a uma: os números de uma casa ou as saídas de uma
    /// região. Só vale com até quatro opções, para que dê para acompanhar.
    /// Com `shortest`, a mais fácil de acompanhar; senão, a primeira que aparece.
    private func survivor(_ survey: Survey, shortest: Bool) -> FillingStep? {
        typealias Option = (number: Int, cell: Int)
        var dilemmas: [(options: [Option], region: Mask)] = []
        for (number, region) in survey.regions where region.nonzeroBitCount < number {
            dilemmas.append((cells(grown(region) & survey.allowed[number]).map { (number, $0) }, region))
        }
        for cell in cells(empty) {
            let numbers = (1...FillingBoard.highest).filter { survey.allowed[$0] & mask(cell) != 0 }
            dilemmas.append((numbers.map { ($0, cell) }, 0))
        }

        var best: (step: FillingStep, work: Int)?
        for count in 2...4 {
            for (options, region) in dilemmas where options.count == count {
                var alive: [Option] = [], work = 0
                for option in options where alive.count < 2 {
                    var trial = self
                    trial.chainLength = 0
                    trial.place(option.number, at: option.cell)
                    if trial.propagate() { alive.append(option) } else { work += trial.chainLength + 1 }
                }
                guard alive.count == 1, work < best?.work ?? .max else { continue }
                let (number, cell) = alive[0]
                best = (FillingStep(
                    technique: .onlySurvivor, cell: cell, number: number, region: cells(region),
                    rejected: region == 0 ? options.map(\.number).filter { $0 != number } : [],
                    closedExits: region == 0 ? [] : options.map(\.cell).filter { $0 != cell }), work)
                if !shortest { return best?.step }
            }
        }
        return best?.step
    }

    /// As conclusões da técnica mais simples que ainda conclui algo, ou `nil` se há um absurdo.
    func steps(upTo difficulty: FillingDifficulty, shortest: Bool) -> [FillingStep]? {
        guard !isBroken, let survey = survey(), let direct = directSteps(survey) else { return nil }
        guard direct.isEmpty, difficulty >= .medium else { return direct }
        let bottlenecks = bottlenecks(survey)
        guard bottlenecks.isEmpty, difficulty >= .hard else { return bottlenecks }
        return survivor(survey, shortest: shortest).map { [$0] } ?? []
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que dar um passo por vez, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    ///
    /// Com `goal`, para assim que essa casa é decidida.
    mutating func deduceAll(upTo difficulty: FillingDifficulty, until goal: Int? = nil) -> Bool {
        while propagate() {
            if let goal, isDecided(goal) { return true }
            guard let steps = steps(upTo: difficulty, shortest: false) else { return false }
            if steps.isEmpty { return true }
            for step in steps { place(step.number, at: step.cell) }
        }
        return false
    }

    /// A casa com menos números possíveis e quais são, para dividir a busca.
    var branches: (cell: Int, numbers: [Int])? {
        guard let allowed = survey()?.allowed else { return nil }
        func numbers(_ cell: Int) -> [Int] { (1...FillingBoard.highest).filter { allowed[$0] & mask(cell) != 0 } }
        return cells(empty).map { ($0, numbers($0)) }.min { $0.1.count < $1.1.count }
    }
}
