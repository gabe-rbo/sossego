import GamaoRules

/// Identidade estável das 30 peças, para cada uma deslizar do lugar antigo até o novo.
struct GamaoPieceTracker {
    struct Token: Identifiable {
        let id: Int
        let player: GamaoPlayer
        var place: GamaoPlace
        /// Altura na pilha, a partir de zero.
        var level: Int
    }

    private(set) var tokens: [Token] = []
    /// As peças que acabaram de andar, desenhadas por cima.
    private(set) var moved: Set<Int> = []

    init(_ board: GamaoBoard) {
        for player in GamaoPlayer.allCases {
            for own in 0...GamaoStep.bar {
                for level in 0..<board.count(player, at: own) {
                    tokens.append(Token(id: tokens.count, player: player, place: GamaoPlace(own: own, of: player),
                                        level: level))
                }
            }
        }
    }

    mutating func reconcile(to board: GamaoBoard) {
        var changed: Set<Int> = []
        // Conferir de novo o mesmo tabuleiro não tira de cima a peça que está deslizando.
        defer { if !changed.isEmpty { moved = changed } }
        for player in GamaoPlayer.allCases {
            var loose: [Int] = []
            var missing: [(place: GamaoPlace, level: Int)] = []
            for own in 0...GamaoStep.bar {
                let place = GamaoPlace(own: own, of: player)
                let here = tokens.indices.filter { tokens[$0].player == player && tokens[$0].place == place }
                    .sorted { tokens[$0].level < tokens[$1].level }
                let count = board.count(player, at: own)
                loose += here.dropFirst(count)
                for level in here.prefix(count).count..<count { missing.append((place, level)) }
            }
            for (index, target) in zip(loose, missing) {
                tokens[index].place = target.place
                tokens[index].level = target.level
                changed.insert(tokens[index].id)
            }
        }
    }
}
