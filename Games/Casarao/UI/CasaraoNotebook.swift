import CasaraoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O que a pessoa escreveu no caderno. Fica fora da partida porque dá para escrever também na vez dos outros.
struct Scribbles: Codable, Equatable {
    var seed: UInt64
    /// Por carta e coluna: `carta * 8 + coluna`.
    var marks: [Int: Pen] = [:]

    enum Pen: Int, Codable { case no, yes, doubt }

    static func read(_ text: String, seed: UInt64) -> Scribbles {
        guard let data = text.data(using: .utf8), let saved = try? JSONDecoder().decode(Scribbles.self, from: data), saved.seed == seed
        else { return Scribbles(seed: seed) }
        return saved
    }

    var text: String { (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "" }
}

struct CasaraoNotebook: View {
    let state: CasaraoRules.State
    let seed: UInt64
    let height: CGFloat

    @AppStorage("casarao-caderno") private var saved = ""

    private var row: CGFloat { min(25, max(16, (height - 58) / CGFloat(Clue.count))) }
    private let column: CGFloat = 24

    var body: some View {
        let scribbles = Scribbles.read(saved, seed: seed), notes = state.notes(state.options.notebook)
        VStack(alignment: .leading, spacing: 0) {
            header.frame(height: 30)
            ForEach(Clue.Kind.allCases, id: \.self) { kind in
                ForEach(Clue.of(kind), id: \.self) { clue in line(clue, notes[clue.rawValue], scribbles) }
                if kind != .room { Rectangle().fill(Theme.line).frame(height: 1).padding(.vertical, 2.5) }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(CasaraoStyle.panel, in: .rect(cornerRadius: 12, style: .continuous))
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text("Caderno").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(1..<state.players, id: \.self) { seat in
                Pawn(suspect: state.pawns[seat], size: 19).frame(width: column).help(state.name(seat))
                    .accessibilityHidden(true)
            }
            Image(systemName: "questionmark.folder.fill").font(.system(size: 14)).foregroundStyle(CasaraoStyle.silver).frame(width: column)
                .help("A resposta")
                .accessibilityHidden(true)
        }
    }

    private func line(_ clue: Clue, _ notes: [NoteMark], _ scribbles: Scribbles) -> some View {
        let isMine = notes[0] == .yes, isFound = notes.dropLast().contains(.yes), isAnswer = notes.last == .yes
        return HStack(spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: clue.symbol).font(.system(size: 11)).frame(width: 16).foregroundStyle(CasaraoStyle.color(clue))
                Text(clue.name).font(.system(size: 12.5, weight: isAnswer ? .bold : .regular)).lineLimit(1).strikethrough(isFound)
            }
            .opacity(isFound ? 0.5 : 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if isMine {
                Text("sua").font(.caption).foregroundStyle(Theme.quietInk).frame(width: column * CGFloat(state.players))
            } else {
                ForEach(1...state.players, id: \.self) { owner in cell(clue, owner, notes[owner], scribbles) }
            }
        }
        .frame(height: row)
        .background(isAnswer ? Theme.glow.opacity(0.55) : .clear, in: .rect(cornerRadius: 4))
    }

    private func cell(_ clue: Clue, _ owner: Int, _ note: NoteMark, _ scribbles: Scribbles) -> some View {
        let id = clue.rawValue * 8 + owner, pen = scribbles.marks[id]
        let who = owner == state.players ? "a resposta" : state.name(owner)
        return Button {
            guard note != .yes, note != .no else { return }
            var next = scribbles
            next.marks[id] = switch pen {
            case nil: .no
            case .no: .yes
            case .yes: .doubt
            case .doubt: nil
            }
            saved = next.text
        } label: {
            Group {
                switch note {
                case .yes: Image(systemName: "checkmark").foregroundStyle(Theme.done).fontWeight(.heavy)
                case .no: Image(systemName: "xmark").foregroundStyle(Theme.faintInk.opacity(0.75))
                case .none, .maybe:
                    switch pen {
                    case .yes: Image(systemName: "checkmark").foregroundStyle(Theme.selection).fontWeight(.heavy)
                    case .no: Image(systemName: "xmark").foregroundStyle(Theme.selection)
                    case .doubt: Image(systemName: "questionmark").foregroundStyle(Theme.selection).fontWeight(.bold)
                    case nil: Circle().fill(note == .maybe ? CasaraoStyle.color(Clue.suspects[4]) : Theme.line).frame(width: note == .maybe ? 6 : 3)
                    }
                }
            }
            .font(.system(size: 11))
            .frame(width: column, height: row)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(clue.name), \(who)")
        .accessibilityValue(value(note, pen))
        .help(note == .maybe ? "\(who) mostrou uma carta de uma pergunta que incluía esta" : "Clique para anotar")
    }

    private func value(_ note: NoteMark, _ pen: Scribbles.Pen?) -> String {
        switch (note, pen) {
        case (.yes, _): "sim"
        case (.no, _): "não"
        case (_, .yes): "sim, anotado por você"
        case (_, .no): "não, anotado por você"
        case (_, .doubt): "dúvida, anotada por você"
        case (.maybe, nil): "talvez"
        case (.none, nil): "em branco"
        }
    }
}

/// Todas as perguntas da partida, da mais nova à mais antiga.
struct InquiryList: View {
    let state: CasaraoRules.State

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Perguntas").font(.headline)
            if state.inquiries.isEmpty { Text("Ninguém perguntou ainda.").foregroundStyle(Theme.quietInk) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(state.inquiries.indices.reversed(), id: \.self) { index in
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(state.name(state.inquiries[index].asker)): \(state.inquiries[index].theory.phrase)?").fontWeight(.medium)
                            Text(state.outcome(of: index)).foregroundStyle(Theme.quietInk)
                        }
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fadesCutLines()
        }
        .padding(14)
        .frame(width: 330, height: 380, alignment: .top)
    }
}
