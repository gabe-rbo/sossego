import CardCore

extension BuracoRules {
    /// Os jogos que o jogador monta, um a um, quando a primeira baixada precisa somar o mínimo da mesa. Nada aconteceu
    /// ainda na partida: só `move` baixa, tudo de uma vez, e só com o que foi montado.
    public struct Draft: Equatable, Sendable {
        /// A situação em que a montagem começou. Se a partida mudou, ela não vale mais.
        public let state: State
        public private(set) var melds: [Meld] = []

        /// `nil` se a mesa não pede mínimo agora, ou se não há o que baixar antes de comprar.
        public init?(in state: State) {
            guard state.needsOpening(team: state.team) else { return nil }
            switch state.phase {
            case .play: break
            case .draw: guard state.options.pile == .closed, !state.pile.isEmpty else { return nil }
            case .over: return nil
            }
            self.state = state
        }

        /// A carta de cima do lixo, se confirmar é levá-lo.
        public var top: Card? { state.phase == .draw ? state.pile.last : nil }
        /// Falta pôr a carta de cima do lixo em um jogo.
        public var needsTop: Bool { top.map { top in !melds.contains { $0.cards.contains(top) } } ?? false }
        public var points: Int { melds.reduce(0) { $0 + state.options.points($1.cards) } }
        /// Quantos pontos faltam para o mínimo da primeira baixada.
        public var missing: Int { max(0, state.options.openingMinimum - points) }
        /// As cartas da mão que não estão em nenhum jogo montado.
        public var hand: [Card] {
            let used = Set(melds.flatMap(\.cards))
            return state.hands[state.turn].filter { !used.contains($0) }
        }
        /// Se alguma combinação da mão usa a carta de cima do lixo.
        public var canUseTop: Bool {
            guard let top else { return false }
            return !MeldFinder.newMelds(in: hand + [top], options: state.options, using: top).isEmpty
        }

        /// Com mais um jogo ou, com `index`, com um dos montados maior. Enquanto ela falta, a carta de cima do lixo vai
        /// junto. `nil` se as cartas não formam um jogo só.
        public func adding(_ cards: [Card], to index: Int? = nil) -> Draft? {
            guard !cards.isEmpty, Set(cards).count == cards.count, Set(cards).isSubset(of: hand) else { return nil }
            var all = cards
            if needsTop, let top { all.append(top) }
            var next = self
            if let index {
                guard melds.indices.contains(index), let meld = Meld.arrange(melds[index].cards + all, options: state.options)
                else { return nil }
                next.melds[index] = meld
            } else {
                guard let meld = Meld.arrange(all, options: state.options) else { return nil }
                next.melds.append(meld)
            }
            return next
        }

        /// Sem um dos jogos montados: as cartas voltam para onde estavam.
        public func removing(_ index: Int) -> Draft {
            var next = self
            next.melds.remove(at: index)
            return next
        }

        /// Os jogos montados como uma jogada, com o da carta de cima do lixo primeiro.
        public var plays: [Play] {
            var groups = melds.map(\.cards)
            if let top, let index = groups.firstIndex(where: { $0.contains(top) }) { groups.insert(groups.remove(at: index), at: 0) }
            return groups.map { Play($0) }
        }

        /// A jogada que confirma, ou `nil` se ela ainda não vale.
        public var move: Move? {
            guard !melds.isEmpty else { return nil }
            let move: Move = state.phase == .draw ? .takePile(plays) : .lay(plays)
            return applying(move, to: state) == nil ? nil : move
        }

        /// A mesa com os jogos montados no lugar, só para desenhar.
        public var shown: State {
            var shown = state
            shown.hands[state.turn] = hand
            if top != nil, !needsTop { shown.pile.removeLast() }
            shown.melds[state.team] = melds
            return shown
        }
    }
}
