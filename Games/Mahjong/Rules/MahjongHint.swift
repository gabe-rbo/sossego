import SuiteCore
import Synchronization

extension MahjongRules {
    public struct Hint: PuzzleHint {
        public let move: Move
        public let explanation: String
        /// As duas peças do par, ou nenhuma se não há o que sugerir.
        public let tiles: [Int]
    }

    static let hintBudget = 200_000

    /// Dicas que sempre levam a limpar a mesa.
    ///
    /// Enquanto só saíram pares da solução guardada, a dica é o próximo par dela. Depois disso, ela vem de uma
    /// busca, e o caminho achado é lembrado para as dicas seguintes.
    public final class Hints: Sendable {
        private let plan = Mutex<[Int]>([])

        public init() {}

        public func hint(for state: State) -> Hint? {
            guard status(of: state) == .playing else { return nil }
            if let pair = Self.next(in: state.solution, of: state) { return Self.hint(pair, of: state) }
            if let pair = plan.withLock({ Self.next(in: $0, of: state) }) { return Self.hint(pair, of: state) }
            switch MahjongSolver.solve(state, budget: MahjongRules.hintBudget) {
            case .solved(let path):
                plan.withLock { $0 = path }
                return Self.hint((path[0], path[1]), of: state)
            case .impossible:
                return Self.nothing("Daqui não dá mais para limpar a mesa. Desfaça algumas jogadas.")
            case .unknown:
                return Self.nothing("Não achei como terminar daqui. Tente desfazer algumas jogadas.")
            }
        }

        /// O próximo par de `order`, se o que falta na mesa é feito só de pares inteiros dela.
        static func next(in order: [Int], of state: State) -> (Int, Int)? {
            var first: (Int, Int)?
            var covered = 0
            for pair in stride(from: 0, to: order.count, by: 2) {
                let (a, b) = (order[pair], order[pair + 1])
                switch (state.faces[a], state.faces[b]) {
                case (nil, nil): continue
                case (let x?, let y?) where x == y:
                    covered += 2
                    if first == nil { first = (a, b) }
                default: return nil
                }
            }
            guard covered == state.remaining, let first, applying(.remove(first.0, first.1), to: state) != nil
            else { return nil }
            return first
        }

        private static func hint(_ pair: (Int, Int), of state: State) -> Hint {
            let name = state.faces[pair.0].map { faceName($0) } ?? ""
            return Hint(
                move: .remove(pair.0, pair.1),
                explanation: "Tire o par destacado (\(name)). Assim ainda dá para limpar a mesa.",
                tiles: [pair.0, pair.1])
        }

        private static func nothing(_ text: String) -> Hint {
            Hint(move: .remove(-1, -1), explanation: text, tiles: [])
        }
    }

    /// O nome de cada figura, para a dica e o VoiceOver.
    public static func faceName(_ face: Int) -> String { faceNames[face] }

    private static let faceNames = [
        "sol", "lua", "estrela", "nuvem", "raio", "gota", "chama", "floco de neve", "montanha",
        "folha", "trevo", "flor", "pinheiro", "cacto", "cogumelo", "maçã", "cerejas", "cenoura",
        "peixe", "borboleta", "coração", "coroa", "diamante", "sino", "chave", "âncora", "barco",
        "casa", "xícara", "guarda-chuva", "ampulheta", "nota musical", "espiral", "pipa", "rosca", "lápis",
    ]
}
