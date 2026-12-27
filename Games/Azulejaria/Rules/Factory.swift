/// Uma batida: tudo anda meia casa ao mesmo tempo.
///
/// As casas são visitadas de quem recebe para quem manda, então uma fila inteira anda junta. Cada casa puxa das
/// vizinhas, revezando; só o repartidor empurra, para escolher a saída.
extension AzulejariaState {
    mutating func runBeat() {
        if !wiring.isReady { wiring.rebuild(machines, facings) }
        beatAt = clock
        for index in traces.indices where traces[index] >= Self.movedFlag { traces[index] &= 3 }
        for cell in wiring.order {
            switch machines[cell] {
            case .empty: break
            case .belt, .tunnelIn, .tunnelOut:
                advance(cell)
                if item(cell, 0).isNone { pull(cell) }
            case .splitter:
                share(cell)
                if item(cell, 0).isNone { pull(cell) }
            case .depot, .rubble: swallow(cell)
            case .pottery, .saw, .lathe, .press, .glazer, .mixer:
                work(cell)
                load(cell)
            }
        }
    }

    // MARK: Lugares

    private func canLeave(_ place: Int) -> Bool { !items[place].isNone && traces[place] < Self.movedFlag }

    private mutating func put(_ tile: Tile, _ cell: Int, _ slot: Int, side: Int) {
        let place = cell * Self.slots + slot
        items[place] = tile
        traces[place] = UInt8(side) | Self.movedFlag
    }

    private mutating func take(_ place: Int) -> Tile {
        defer {
            items[place] = .none
            traces[place] = 0
        }
        return items[place]
    }

    /// O que cabe em cada entrada: barro não entra no lugar do pigmento, e vice-versa.
    func accepts(_ tile: Tile, _ cell: Int, _ target: Int) -> Bool {
        switch machines[cell] {
        case .saw, .lathe, .press: !tile.isPot
        case .glazer: tile.isPot == (target == 1)
        case .mixer: tile.isPot
        default: true
        }
    }

    // MARK: Transportes

    private mutating func advance(_ cell: Int) {
        let first = cell * Self.slots
        guard items[first + 1].isNone, canLeave(first) else { return }
        let side = Int(traces[first] & 3)
        put(take(first), cell, 1, side: side)
    }

    /// Puxa uma peça, começando pelo lado que está na vez.
    private mutating func pull(_ cell: Int) {
        let feeds = wiring.feeds[cell]
        guard !feeds.isEmpty else { return }
        for step in feeds.indices {
            let index = (Int(turns[cell]) + step) % feeds.count, feed = feeds[index]
            let place = feed.source * Self.slots + feed.slot
            guard canLeave(place) else { continue }
            if machines[feed.source] == .splitter {
                // O repartidor empurra. Na vez dele, o lugar fica guardado.
                guard step == 0, feeds.count > 1 else { continue }
                turns[cell] = UInt8((index + 1) % feeds.count)
                return
            }
            put(take(place), cell, 0, side: feed.side)
            turns[cell] = UInt8((index + 1) % feeds.count)
            return
        }
    }

    private mutating func share(_ cell: Int) {
        let place = cell * Self.slots, exits = machines[cell].exits
        guard canLeave(place) else { return }
        for step in exits.indices {
            let index = (Int(turns[cell]) + step) % exits.count
            let side = (Int(facings[cell]) + exits[index]) & 3
            guard let next = Plan.neighbor(cell, side),
                  let feed = wiring.feeds[next].first(where: { $0.source == cell }) else { continue }
            let isSink = machines[next] == .depot || machines[next] == .rubble
            guard isSink || item(next, feed.target).isNone && accepts(items[place], next, feed.target) else { continue }
            let tile = take(place)
            if isSink { consume(tile, by: machines[next]) } else { put(tile, next, feed.target, side: feed.side) }
            turns[cell] = UInt8((index + 1) % exits.count)
            return
        }
    }

    private mutating func swallow(_ cell: Int) {
        for feed in wiring.feeds[cell] where machines[feed.source] != .splitter {
            let place = feed.source * Self.slots + feed.slot
            if canLeave(place) { consume(take(place), by: machines[cell]) }
        }
    }

    // MARK: Máquinas

    private mutating func load(_ cell: Int) {
        for feed in wiring.feeds[cell] where machines[feed.source] != .splitter {
            let place = feed.source * Self.slots + feed.slot
            guard item(cell, feed.target).isNone, canLeave(place), accepts(items[place], cell, feed.target) else { continue }
            put(take(place), cell, feed.target, side: feed.side)
        }
    }

    private mutating func work(_ cell: Int) {
        guard item(cell, 2).isNone, item(cell, 3).isNone, let made = product(cell) else { return }
        let duration = duration(machines[cell])
        charges[cell] += UInt16(beat)
        guard Int(charges[cell]) >= duration else { return }
        // O que sobra vale para a próxima peça. Uma máquina mais rápida que a batida não acumula sem fim.
        charges[cell] = min(charges[cell] - UInt16(duration), UInt16(duration))
        for slot in 0..<2 where !item(cell, slot).isNone {
            let used = take(cell * Self.slots + slot)
            if used.isPot { ledger.potsUsed += 1 }
        }
        for (slot, tile) in [(2, made.0), (3, made.1)] where !tile.isNone { put(tile, cell, slot, side: 0) }
        switch machines[cell] {
        case .pottery:
            ledger.clayMade += made.0.quarterCount
            if made.0.isPot { ledger.potsMade += 1 }
        case .mixer: ledger.potsMade += 1
        default: break
        }
    }

    /// O que sai com o que está carregado, ou `nil` se falta algo ou não encaixa.
    private func product(_ cell: Int) -> (Tile, Tile)? {
        let a = item(cell, 0), b = item(cell, 1)
        switch machines[cell] {
        case .pottery: return deposit(cell).map { ($0.product, .none) }
        case .saw: return a.isNone ? nil : (a.halves.west, a.halves.east)
        case .lathe: return a.isNone ? nil : (a.turned, .none)
        case .press: return a.isNone || b.isNone ? nil : a.joined(with: b).map { ($0, .none) }
        case .glazer: return a.isNone || b.isNone ? nil : (a.glazed(b.potGlaze), .none)
        case .mixer: return a.isNone || b.isNone ? nil : (.pot(a.potGlaze | b.potGlaze), .none)
        default: return nil
        }
    }

    // MARK: Destinos

    mutating func consume(_ tile: Tile, by machine: Machine) {
        guard machine == .depot, !tile.isPot else {
            ledger.clayBroken += tile.quarterCount
            if tile.isPot { ledger.potsBroken += 1 }
            return
        }
        ledger.clayDelivered += tile.quarterCount
        guard tile == order.tile else {
            coins += tile.value
            return
        }
        coins += 2 * tile.value
        progress += 1
        recent[0] += 1
        if progress >= order.amount { complete() }
    }
}
