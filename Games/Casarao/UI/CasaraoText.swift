import CasaraoRules
import SuiteUI
import SwiftUI

extension Clue {
    /// Curto, para o mapa e o caderno.
    var name: String {
        [
            "Celeste", "Horácio", "Bento", "Íris", "Anselmo", "Odete",
            "Gazua", "Corda", "Lanterna", "Escada", "Binóculo", "Luvas",
            "Cozinha", "Adega", "Biblioteca", "Mirante", "Varanda", "Ateliê", "Capela", "Salão", "Cocheira",
        ][rawValue]
    }

    /// Quem é, com o quê ou onde, no meio de uma frase.
    var phrase: String {
        [
            "Celeste", "Horácio", "Bento", "Íris", "Anselmo", "Odete",
            "com a gazua", "com a corda", "com a lanterna", "com a escada", "com o binóculo", "com as luvas",
            "na cozinha", "na adega", "na biblioteca", "no mirante", "na varanda", "no ateliê", "na capela", "no salão", "na cocheira",
        ][rawValue]
    }

    var detail: String {
        kind == .suspect
            ? "\(name), \(["cantora", "botânico", "balonista", "astrônoma", "relojoeiro", "atriz"][rawValue])" : name
    }

    var symbol: String {
        [
            "music.mic", "leaf.fill", "balloon.fill", "moon.stars.fill", "clock.fill", "theatermasks.fill",
            "key.fill", "lasso", "flashlight.on.fill", "stairs", "binoculars.fill", "hand.raised.fill",
            "fork.knife", "wineglass.fill", "books.vertical.fill", "mountain.2.fill", "sun.max.fill", "paintpalette.fill",
            "bell.fill", "pianokeys", "pawprint.fill",
        ][rawValue]
    }
}

extension Clue.Kind {
    var title: String { self == .suspect ? "Quem" : self == .tool ? "Com o quê" : "Onde" }
}

extension Theory {
    /// "Íris, com a corda, na adega"
    var phrase: String { "\(suspect.phrase), \(tool.phrase), \(room.phrase)" }
}

@MainActor
extension CasaraoRules.State {
    /// O personagem de cada lugar dá o nome dele, ou a pessoa da sala.
    func name(_ seat: Int) -> String { seat == 0 ? "Você" : RoomNames.name(seat) ?? Clue.suspects[pawns[seat]].name }

    func turnTitle(_ seat: Int) -> String { seat == 0 ? "Sua vez" : "Vez de \(name(seat))" }

    private func list(_ seats: [Int]) -> String {
        seats.map { $0 == 0 ? "você" : name($0) }.formatted(.list(type: .and).locale(.init(identifier: "pt_BR")))
    }

    /// Quem passou e quem mostrou, em uma frase.
    func outcome(of index: Int) -> String {
        let inquiry = inquiries[index], passed = inquiry.passed(players: players)
        guard let seat = inquiry.answerer else { return "Ninguém mais tinha nenhuma das três." }
        let start = passed.isEmpty ? "" : "\(list(passed).capitalizedFirst) não \(passed.count > 1 ? "tinham" : "tinha"). "
        if index == inquiries.count - 1, phase == .answer(seat) { return start + "\(name(seat)) \(seat == 0 ? "precisa" : "vai") mostrar uma carta." }
        guard let shown = inquiry.shown else { return start + "\(name(seat)) mostrou uma carta a \(name(inquiry.asker))." }
        let other = seat == 0 ? name(inquiry.asker) : "você"
        return start + "\(name(seat)) mostrou \(shown.name) a \(other)."
    }

    func text(_ event: CasaraoEvent) -> String {
        switch event {
        case .walked(let seat, let place, let byPassage):
            guard let room = place.room else { return "\(name(seat)) segue pelo corredor." }
            return "\(name(seat)) \(byPassage ? "sai do túnel" : "entra") \(Clue.room(room).phrase)."
        case .stayed(let seat): return "\(name(seat)) fica onde está."
        case .asked(let index):
            let inquiry = inquiries[index]
            let nobody = inquiry.answerer == nil ? " Ninguém mais tinha nenhuma das três." : ""
            return "\(name(inquiry.asker)) pergunta: \(inquiry.theory.phrase)?\(nobody)"
        case .showed(let index): return outcome(of: index)
        case .accused(let seat, let theory, let isRight):
            let start = "\(name(seat)) acusa: \(theory.phrase)."
            return isRight ? "\(start) Certo!" : "\(start) Errado! \(seat == 0 ? "Agora você" : name(seat)) só responde."
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
