import MancalaRules
import SuiteCore
import SwiftUI

/// As sementes na tela. As regras jogam na hora; aqui cada jogada é mostrada semente por semente, na ordem.
@MainActor @Observable final class MancalaSower {
    /// Os números das sementes em cada uma das catorze covas.
    private(set) var pits: [[Int]] = Array(repeating: [], count: 14)
    /// Ainda há jogada sendo mostrada.
    private(set) var isBusy = false
    /// A cova de onde saíram as últimas sementes e aquela em que a última caiu.
    private(set) var origin: Int?
    private(set) var landing: Int?

    @ObservationIgnored private var position: MancalaPosition?
    @ObservationIgnored private var match: Match<MancalaRules>?
    @ObservationIgnored private var shown = 0
    @ObservationIgnored private var work: Task<Void, Never>?

    /// Leva a tela até `next`. Só jogadas novas são mostradas passo a passo; desfazer e abrir uma partida, não.
    func follow(_ next: Match<MancalaRules>?, animates: Bool) {
        let isSame = match?.seed == next?.seed && match != nil
        match = next
        guard let next else { return }
        guard animates, isSame, next.cursor > shown, position != nil else {
            if !isSame || next.cursor != shown || isBusy { skip() }
            return
        }
        guard work == nil else { return }
        isBusy = true
        work = Task { await show() }
    }

    /// Mostra logo o resultado.
    func skip() {
        work?.cancel()
        work = nil
        isBusy = false
        guard let match else { return }
        position = match.state.position
        shown = match.cursor
        origin = match.state.lastMove
        landing = match.state.lastLanding
        var number = 0
        pits = match.state.position.counts.map { count in
            defer { number += count }
            return Array(number..<number + count)
        }
    }

    private func show() async {
        while let match, let position, shown < match.cursor {
            let house = match.entries[shown].move
            let trace = position.trace(of: house)
            origin = house
            landing = nil
            guard await rest(120) else { return }
            // Uma casa cheia semeia mais depressa.
            let pace = trace.sown.count > 8 ? 60 : 95
            for pit in trace.sown {
                withAnimation(.snappy(duration: 0.24)) { pits[pit].append(pits[house].removeFirst()) }
                guard await rest(pace) else { return }
            }
            landing = trace.sown.last
            if !trace.captured.isEmpty {
                guard await rest(260) else { return }
                collect(trace.captured, into: position.sideToMove.store)
            }
            if let sweeper = trace.sweeper {
                guard await rest(420) else { return }
                collect(Array(0..<6) + Array(7..<13), into: sweeper.store)
            }
            self.position = position.playing(house)
            shown += 1
            guard await rest(280) else { return }
        }
        work = nil
        isBusy = false
    }

    private func collect(_ from: [Int], into store: Int) {
        withAnimation(.snappy(duration: 0.42)) {
            for pit in from {
                pits[store] += pits[pit]
                pits[pit] = []
            }
        }
    }

    /// `false` se a sequência foi interrompida.
    private func rest(_ milliseconds: Int) async -> Bool {
        try? await Task.sleep(for: .milliseconds(milliseconds))
        return !Task.isCancelled
    }
}
