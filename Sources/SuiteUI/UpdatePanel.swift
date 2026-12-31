import SuiteCore
import SwiftUI

/// O aviso de versão nova, com as novidades. Também responde a quem pediu para procurar.
public struct UpdatePanel: View {
    /// O texto rola; o aviso nunca passa da menor janela.
    private static let width: CGFloat = 500
    private static let newsHeight: CGFloat = 270

    private let center: UpdateCenter

    public init() { self.init(center: .shared) }
    init(center: UpdateCenter) { self.center = center }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title2.weight(.semibold)).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
                if let subtitle { Text(subtitle).foregroundStyle(Theme.quietInk).fixedSize(horizontal: false, vertical: true) }
            }
            if let update = center.update {
                NewsBox(update: update, height: Self.newsHeight)
                note
            } else if center.phase == .checking {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Procurando…").foregroundStyle(Theme.quietInk)
                }
            }
            if !isBusy {
                Toggle("Procurar sozinho, uma vez por dia", isOn: Binding { center.isAutomatic } set: { center.isAutomatic = $0 })
            }
            buttons
        }
        .buttonStyle(.legible)
        .padding(20)
        .frame(width: Self.width)
        .background(Theme.cell)
    }

    private var isBusy: Bool { center.phase == .downloading || center.phase == .installing }
    private var isInRoom: Bool { RoomCenter.shared.isActive }

    private var title: String {
        if let update = center.update { return "Sossego \(update.version) está disponível" }
        return switch center.phase {
        case .current: "Você tem a versão mais nova"
        case .failed: "Não deu para procurar"
        default: "Atualizações"
        }
    }

    private var subtitle: String? {
        if center.update == nil, case .failed(let message) = center.phase { return message }
        guard let version = center.version else { return nil }
        return center.phase == .current ? "Sossego \(version)." : "Você tem a \(version)."
    }

    /// O que vai acontecer, ou o que está acontecendo, logo abaixo das novidades.
    @ViewBuilder private var note: some View {
        switch center.phase {
        case .downloading:
            VStack(alignment: .leading, spacing: 6) {
                Text("Baixando…").foregroundStyle(Theme.quietInk)
                DownloadBar(progress: center.progress)
            }
        case .installing:
            sentence("Instalando. O Sossego já fecha e abre de novo.")
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        default:
            if !UpdateInstaller.canInstall {
                sentence("Daqui o Sossego não consegue se trocar sozinho. Baixe a versão nova pela página; as partidas e as opções continuam guardadas.")
            } else if isInRoom {
                sentence("Saia da sala para instalar: o Sossego fecha e abre de novo.")
            } else {
                sentence("O Sossego fecha, se atualiza e abre de novo. As partidas e as opções continuam guardadas.")
            }
        }
    }

    private func sentence(_ text: String) -> some View {
        Text(text).foregroundStyle(Theme.quietInk).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var buttons: some View {
        HStack(spacing: 8) {
            if case .failed = center.phase {
                Button("Abrir a página") { center.openPage() }
                Spacer(minLength: 12)
                Button("Fechar") { center.postpone() }.keyboardShortcut(.cancelAction)
                Button("Tentar de novo") { center.retry() }.keyboardShortcut(.defaultAction)
            } else if isBusy {
                Spacer(minLength: 12)
                Button("Cancelar") { center.postpone() }.keyboardShortcut(.cancelAction).disabled(center.phase == .installing)
            } else if center.update != nil {
                Button("Pular esta versão") { center.skip() }
                Spacer(minLength: 12)
                Button("Agora não") { center.postpone() }.keyboardShortcut(.cancelAction)
                if UpdateInstaller.canInstall {
                    Button("Baixar e instalar") { center.install() }.keyboardShortcut(.defaultAction).disabled(isInRoom)
                } else {
                    Button("Abrir a página") { center.openPage() }.keyboardShortcut(.defaultAction)
                }
            } else {
                Spacer(minLength: 12)
                Button(center.phase == .checking ? "Cancelar" : "Fechar") { center.close() }.keyboardShortcut(.cancelAction)
            }
        }
    }
}

/// Só ela é refeita enquanto o arquivo chega.
private struct DownloadBar: View {
    @State var progress: UpdateProgress
    var body: some View { ProgressView(value: progress.fraction) }
}

/// As novidades de cada versão que a pessoa ainda não tem.
private struct NewsBox: View {
    let update: AppUpdate
    let height: CGFloat

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(update.news.enumerated()), id: \.offset) { index, news in
                    if update.news.count > 1 {
                        Text("Na \(news.version.description)").font(.title3.weight(.semibold)).padding(.top, index == 0 ? 0 : 12)
                    }
                    if news.lines.isEmpty { Text("Pequenos consertos.") }
                    ForEach(Array(news.lines.enumerated()), id: \.offset) { row, line in
                        NewsRow(line: line).padding(.top, isHeading(line) && row > 0 ? 8 : 0)
                    }
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fadesCutLines()
        .frame(height: height)
        .background(Theme.backdrop)
        .clipShape(.rect(cornerRadius: 10))
        .accessibilityLabel("Novidades")
    }

    private func isHeading(_ line: NewsLine) -> Bool {
        if case .heading = line { true } else { false }
    }
}

private struct NewsRow: View {
    let line: NewsLine

    @ViewBuilder var body: some View {
        switch line {
        case .heading(let text): styled(text).font(.headline)
        case .paragraph(let text): styled(text).fixedSize(horizontal: false, vertical: true)
        case .bullet(let text):
            HStack(alignment: .top, spacing: 8) {
                Text("•").foregroundStyle(Theme.quietInk).accessibilityHidden(true)
                styled(text).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func styled(_ text: String) -> Text {
        #if os(Windows)
        // O destaque do Markdown sai; as palavras ficam.
        Text(text.replacingOccurrences(of: "**", with: ""))
        #else
        Text((try? AttributedString(markdown: text)) ?? AttributedString(text))
        #endif
    }
}
