import SuiteUI
import SwiftUI

/// Um menu na tela: título, linhas e a explicação da linha marcada.
struct SheetView: View {
    let sheet: Sheet
    @Binding var cursor: Int
    /// Volta um nível; `nil` se não há para onde voltar.
    let back: (() -> Void)?

    private var marked: Int { min(cursor, max(0, sheet.choices.count - 1)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let back {
                    Button("Voltar", systemImage: "chevron.left", action: back)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                        .controlSize(.small)
                        .help("Voltar (Esc)")
                }
                Text(sheet.title).font(.headline).lineLimit(1)
                Spacer(minLength: 0)
            }
            if !sheet.note.isEmpty {
                Text(sheet.note).font(.callout).foregroundStyle(Theme.quietInk).fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .vertical) {
                rows
                ScrollViewReader { reader in
                    ScrollView { rows }
                        .fadesCutLines()
                        .onChange(of: marked, initial: true) {
                            if sheet.choices.indices.contains(marked) { reader.scrollTo(sheet.choices[marked].id) }
                        }
                }
            }
            if sheet.choices.contains(where: { !$0.help.isEmpty }) {
                Text(sheet.choices.indices.contains(marked) ? sheet.choices[marked].help : "")
                    .font(.caption)
                    .foregroundStyle(Theme.quietInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .topLeading)
            }
        }
    }

    private var rows: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: sheet.columns), spacing: 5) {
            ForEach(Array(sheet.choices.enumerated()), id: \.element.id) { index, choice in
                Button {
                    cursor = index
                    choice.action()
                } label: {
                    row(choice, isMarked: index == marked)
                }
                .buttonStyle(.drawn)
                .disabled(!choice.isEnabled)
                .onHover { if $0 { cursor = index } }
                .accessibilityHint(choice.help)
                .id(choice.id)
            }
        }
    }

    private func row(_ choice: Choice, isMarked: Bool) -> some View {
        HStack(spacing: 8) {
            if let symbol = choice.symbol {
                Image(systemName: symbol).frame(width: 18).foregroundStyle(Theme.selection).accessibilityHidden(true)
            }
            Text(choice.title).lineLimit(1).layoutPriority(1)
            Spacer(minLength: 4)
            Text(choice.trailing).font(.callout).monospacedDigit().foregroundStyle(Theme.quietInk).lineLimit(1).minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isMarked ? Theme.selection.opacity(0.22) : Theme.cell, in: .rect(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(isMarked ? Theme.selection : Theme.line, lineWidth: isMarked ? 1.5 : 1) }
                .contentShape(.rect)
    }
}

extension View {
    /// Papel opaco para menus e conversas sobre o mapa.
    func paper() -> some View {
        padding(14)
            .background {
                // A sombra é só do papel; aplicada à vista inteira, cada linha ganharia a sua.
                RoundedRectangle(cornerRadius: 16).fill(Theme.cell).shadow(color: .black.opacity(0.18), radius: 10, y: 4)
            }
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line) }
    }
}
