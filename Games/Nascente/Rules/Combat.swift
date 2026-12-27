extension NascenteState {
    /// Quanto o terreno multiplica a defesa, em décimos.
    public func cover(at tile: Int, for seat: Int) -> Int {
        if let village = village(at: tile) {
            guard village.owner == seat else { return 10 }
            return (village.hasWall ? 22 : 15) + (village.isCapital ? 3 : 0)
        }
        return terrain[tile] == .wood || terrain[tile] == .hill ? 14 : 10
    }

    /// Sem sorte: o mesmo ataque dá sempre o mesmo resultado, e a tela o mostra antes.
    public func forecast(_ attacker: Troop, on defender: Troop) -> Strike {
        let attack = attacker.kind.stats, defense = defender.kind.stats
        // Uma tropa quase morta ainda luta com pouco mais da metade da força.
        let force = attack.attack * (attacker.health + UnitKind.health)
        let shield = defense.defense * cover(at: defender.tile, for: defender.owner) * (defender.health + UnitKind.health) / 10
        let damage = max(1, (10 * force + shield / 2) / max(1, shield))
        let left = max(0, defender.health - damage)
        var answer = 0
        if left > 0, grid.distance(attacker.tile, defender.tile) <= defense.range {
            let back = defense.defense * (left + UnitKind.health)
            let guarded = attack.defense * cover(at: attacker.tile, for: attacker.owner) * (attacker.health + UnitKind.health) / 10
            answer = max(1, (7 * back + guarded / 2) / max(1, guarded))
        }
        return Strike(
            from: attacker.tile, to: defender.tile, attacker: attacker.owner, defender: defender.owner, attackerKind: attacker.kind, defenderKind: defender.kind,
            damage: min(damage, defender.health), answer: min(answer, attacker.health), killsDefender: left == 0, killsAttacker: answer >= attacker.health)
    }

    // MARK: Andar

    /// Se tropas deste povo podem ficar nesta casa.
    public func isPassable(_ tile: Int, for seat: Int) -> Bool {
        switch terrain[tile] {
        case .unknown, .water: false
        case .hill: knows(.climbing, seat)
        case .field, .wood: true
        }
    }

    /// Onde a tropa pode parar nesta vez. Só por casas descobertas, então o caminho nunca esbarra em quem não se via.
    public func reach(of troop: Troop) -> [Int] {
        guard !troop.hasMoved, !troop.hasStruck else { return [] }
        let seat = troop.owner, pace = troop.kind.stats.pace
        var taken = [Int8](repeating: -1, count: grid.count), watched = TileSet()
        for other in troops where seen[seat].contains(other.tile) {
            taken[other.tile] = Int8(other.owner)
            // Quem passa ao lado de um inimigo para ali.
            if other.owner != seat { for tile in grid.neighbors[other.tile] { watched.insert(tile) } }
        }
        func isRoad(_ tile: Int) -> Bool { (roads.contains(tile) || village(at: tile) != nil) && (owner[tile] < 0 || Int(owner[tile]) == seat) }
        var left = [Int](repeating: -1, count: grid.count), open = [troop.tile], result: [Int] = []
        left[troop.tile] = pace
        while !open.isEmpty {
            let index = open.indices.max { left[open[$0]] < left[open[$1]] }!
            let tile = open.remove(at: index), isStart = tile == troop.tile
            if !isStart && watched.contains(tile) { continue }
            let onRoad = isRoad(tile)
            for next in grid.neighbors[tile] where seen[seat].contains(next) && isPassable(next, for: seat) && (taken[next] < 0 || Int(taken[next]) == seat) {
                let price = onRoad && isRoad(next) ? 1 : terrain[next] == .field ? 2 : terrain[next] == .wood ? 3 : 4
                // Com o passo inteiro, sempre dá para andar uma casa.
                let rest = left[tile] >= price ? left[tile] - price : isStart ? 0 : -1
                guard rest > left[next] else { continue }
                if left[next] < 0 && taken[next] < 0 { result.append(next) }
                left[next] = rest
                open.append(next)
            }
        }
        return result.sorted()
    }

    /// Quem a tropa pode atacar de onde está.
    public func targets(of troop: Troop) -> [Troop] {
        guard !troop.hasStruck, !troop.hasMoved || troop.kind.strikesAfterMoving else { return [] }
        return troops.filter { $0.owner != troop.owner && seen[troop.owner].contains($0.tile) && grid.distance(troop.tile, $0.tile) <= troop.kind.stats.range }
    }
}
