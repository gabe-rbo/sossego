import DefenseKit
import Testing

@Suite struct DefenseKitTests {
    @Test func defensesReduceOnlyTheirKind() {
        let shell = Defenses(armor: 0.6, ward: 0.2)
        #expect(abs(shell.passing(.physical) - 0.4) < 1e-9)
        #expect(abs(shell.passing(.magic) - 0.8) < 1e-9)
        #expect(abs(shell.passing(.blast) - 0.7) < 1e-9)
        #expect(shell.passing(.pure) == 1)
        #expect(abs(shell.passing(.physical, weakening: 0.5) - 0.7) < 1e-9)
    }

    @Test func afflictionsKeepTheStrongestAndExpire() {
        var state = Affliction.slowing(0.3, ticks: 10)
        state.add(.slowing(0.5, ticks: 4))
        #expect(state.slow == 0.5 && state.slowTicks == 4)
        state.add(.slowing(0.2, ticks: 100))
        #expect(state.slow == 0.5 && state.slowTicks == 4)
        state.add(.poisoning(perTick: 2, ticks: 3))
        var damage = 0.0
        for _ in 0..<10 { damage += state.tick() }
        #expect(damage == 6 && state.speedFactor == 1)
        state.add(.stunning(ticks: 1))
        #expect(state.speedFactor == 0)
    }

    @Test func spawnerReleasesEveryoneOnTime() {
        var spawner = Spawner<Int>()
        spawner.start([SpawnGroup(1, 3, spacing: 5), SpawnGroup(2, 2, spacing: 1, delay: 4, route: 1)], wave: 0)
        #expect(spawner.remaining == 5)
        var log: [[Int]] = []
        for tick in 0..<20 { spawner.tick { kind, route, _ in log.append([tick, kind, route]) } }
        #expect(log == [[0, 1, 0], [4, 2, 1], [5, 1, 0], [5, 2, 1], [10, 1, 0]])
        #expect(spawner.isEmpty)
    }

    @Test func targetingPicksWhatItsNameSays() {
        let near = Targeting.Candidate(index: 0, remaining: 9, health: 5, distance: 1)
        let ahead = Targeting.Candidate(index: 1, remaining: 2, health: 50, distance: 3)
        #expect(Targeting.first.prefers(ahead, over: near))
        #expect(Targeting.last.prefers(near, over: ahead))
        #expect(Targeting.strongest.prefers(ahead, over: near))
        #expect(Targeting.weakest.prefers(near, over: ahead))
        #expect(Targeting.nearest.prefers(near, over: ahead))
    }

    @Test func shotsArriveOnTheMarkedTick() {
        var shot = Shot("pedra", from: Place(0, 0), to: Place(3, 4), speed: 10, damage: 1, kind: .physical)
        #expect(shot.flight == 30 && !shot.hasLanded)
        shot.age = 15
        #expect(shot.position() == Place(1.5, 2))
        shot.age = 30
        #expect(shot.hasLanded && shot.position() == Place(3, 4))
        #expect(Place(0, 0).moved(toward: Place(0, 1), by: 5) == Place(0, 1))
    }
}
