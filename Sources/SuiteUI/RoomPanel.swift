import AppKit
import RoomCore
import SuiteCore
import SwiftUI

/// O botão de sala na barra do jogo, com o painel para abrir, ver quem está e encerrar.
struct RoomButton<R: GameRules, OptionsForm: View>: View {
    let session: GameSession<R>
    let optionsForm: (Binding<R.Options>) -> OptionsForm

    @State private var isShowing = false
    private var center: RoomCenter { .shared }

    var body: some View {
        Button("Jogar em sala", systemImage: center.isActive ? "person.2.fill" : "person.2") { isShowing = true }
            .help(center.isActive ? "Ver a sala" : "Jogar com outros Macs no mesmo Wi-Fi")
            .popover(isPresented: $isShowing, arrowEdge: .bottom) {
                RoomPanel(session: session, optionsForm: optionsForm) { isShowing = false }
            }
    }
}

private struct RoomPanel<R: GameRules, OptionsForm: View>: View {
    let session: GameSession<R>
    let optionsForm: (Binding<R.Options>) -> OptionsForm
    let dismiss: () -> Void

    @State private var name = RoomCenter.shared.playerName
    @State private var draft: R.Options?
    @State private var isConfirmingEnd = false
    @State private var failure: String?
    private var center: RoomCenter { .shared }
    private var isOpening: Bool { center.opening != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let host = center.host {
                RoomCodeView(code: host.code)
                RoomSeats(info: host.info, me: host.host.id, host: host)
                if let failure = host.failure { warning(failure) }
                if session.room == nil {
                    options
                    Text(host.guestCount == 0 ? "Esperando alguém entrar com o código." : "Quem faltar é jogado pelo computador.")
                        .font(.callout).foregroundStyle(Theme.quietInk)
                }
                HStack {
                    endButton("Encerrar sala")
                    Spacer(minLength: 24)
                    if session.room == nil {
                        Button("Começar") {
                            session.startRoom(host, options: chosen)
                            dismiss()
                        }
                        .keyboardShortcut(.defaultAction)
                        .disabled(host.guestCount == 0 || tooSmall(host))
                    }
                }
            } else if let guest = center.guest {
                Text("Você está em uma sala").font(.headline)
                if let info = guest.info { RoomSeats(info: info, me: nil, host: nil) }
                endButton("Sair da sala")
            } else {
                opening
            }
        }
        .buttonStyle(.legible)
        .padding(16)
        .frame(width: 330)
        .onChange(of: draft) { fitSeats() }
    }

    private var chosen: R.Options { draft ?? inRoom(session.options) }
    private func inRoom(_ options: R.Options) -> R.Options { session.roomPlay?.roomOptions(options) ?? options }
    private func tooSmall(_ host: HostRoom) -> Bool {
        (session.roomPlay?.seatCount(chosen) ?? 2) <= host.guestCount
    }

    private func fitSeats() {
        if session.room == nil, let count = session.roomPlay?.seatCount(chosen) { center.host?.setSeatCount(count) }
    }

    @ViewBuilder private var opening: some View {
        Text("Jogar em sala").font(.headline)
        Text("Outras pessoas no mesmo Wi-Fi entram com um código, cada uma no seu Mac. Este Mac conduz a partida, e a sala acaba se ele sair.")
            .font(.callout).foregroundStyle(Theme.quietInk).fixedSize(horizontal: false, vertical: true)
        Form { TextField("Seu nome", text: $name).onSubmit(open) }.formStyle(.columns)
        if let failure { warning(failure) }
        HStack {
            Spacer()
            if isOpening { ProgressView().controlSize(.small) }
            Button("Abrir sala", action: open)
                .keyboardShortcut(.defaultAction)
                .disabled(isOpening || name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private var options: some View {
        ScrollView {
            Form { optionsForm(Binding { chosen } set: { draft = $0 }) }
                .formStyle(.columns)
        }
        .fadesCutLines()
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: 260)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func open() {
        guard !isOpening, !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        failure = nil
        center.playerName = name
        Task {
            do {
                _ = try await center.host(name: name, game: session.game, rulesVersion: R.rulesVersion,
                                          seatCount: session.roomPlay?.seatCount(chosen) ?? 2)
            } catch is CancellationError {
                // A pessoa desistiu enquanto a sala abria.
            } catch {
                failure = "Não foi possível abrir a sala. Confira se o Wi-Fi está ligado."
            }
        }
    }

    private func endButton(_ title: String) -> some View {
        Button(title, role: .destructive) { isConfirmingEnd = true }
            .confirmationDialog(
                center.host == nil ? "Sair da sala?" : "Encerrar a sala para todos?", isPresented: $isConfirmingEnd
            ) {
                Button(title, role: .destructive) {
                    dismiss()
                    center.leave()
                }
                Button("Continuar jogando", role: .cancel) {}
            } message: {
                Text(center.host == nil ? "O computador assume o seu lugar." : "A partida em andamento se perde. O seu jogo deste Mac volta como estava.")
            }
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// O código grande, para ler em voz alta, e um botão para copiar.
private struct RoomCodeView: View {
    let code: RoomCode
    @State private var wasCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Código da sala").font(.callout).foregroundStyle(Theme.quietInk)
            HStack {
                Text(code.description)
                    .font(.system(size: 34, weight: .semibold, design: .monospaced))
                    .textSelection(.enabled)
                    .accessibilityLabel(code.description.map(String.init).joined(separator: " "))
                Spacer()
                Button(wasCopied ? "Copiado" : "Copiar", systemImage: wasCopied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code.description, forType: .string)
                    wasCopied = true
                }
                .labelStyle(.iconOnly)
                .help("Copiar o código")
            }
        }
    }
}

/// Os lugares da mesa. Quem abriu a sala troca lugares antes de começar e pode passar um lugar ao computador.
struct RoomSeats: View {
    let info: RoomInfo
    let me: UUID?
    let host: HostRoom?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(info.seats.indices, id: \.self) { index in
                HStack(spacing: 8) {
                    Image(systemName: symbol(info.seats[index]))
                        .foregroundStyle(Theme.quietInk)
                        .frame(width: 18)
                        .accessibilityHidden(true)
                    // Um nome comprido manda a observação para a linha de baixo.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { person(index) }
                        VStack(alignment: .leading, spacing: 0) { person(index) }
                    }
                    Spacer()
                    if let host, index > 0 { actions(host, index) }
                }
                .frame(minHeight: 22)
            }
        }
    }

    @ViewBuilder private func person(_ index: Int) -> some View {
        Text(info.seats[index]?.name ?? "Computador")
            .foregroundStyle(info.seats[index] == nil ? Theme.quietInk : Color.primary)
        if let note = note(index) { Text(note).font(.callout).foregroundStyle(Theme.quietInk) }
    }

    private func symbol(_ person: RoomPerson?) -> String {
        guard let person else { return "desktopcomputer" }
        return person.isConnected ? "person.fill" : "wifi.exclamationmark"
    }

    private func note(_ index: Int) -> String? {
        guard let person = info.seats[index] else { return nil }
        if !person.isConnected { return "sem conexão" }
        if index == 0 { return person.id == me ? "você, abriu a sala" : "abriu a sala" }
        return nil
    }

    @ViewBuilder private func actions(_ host: HostRoom, _ index: Int) -> some View {
        if !info.isPlaying, info.seats.count > 2 {
            Button("Subir um lugar", systemImage: "arrow.up") { host.swapSeats(index, index - 1) }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
                .disabled(index == 1)
                .help("Trocar com o lugar de cima. Nos jogos em dupla, os parceiros são o primeiro e o terceiro.")
        }
        if let person = info.seats[index] {
            Button("Passar ao computador", systemImage: "xmark.circle") { host.remove(person.id) }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
                .help("Tirar \(person.name) da sala")
        }
    }
}

/// Uma linha acima do tabuleiro, só quando a sala espera algo que o jogo não explica.
struct RoomStrip: View {
    let isWaitingToGoOn: Bool
    private var center: RoomCenter { .shared }

    static func isShown(isWaitingToGoOn: Bool) -> Bool { RoomStrip(isWaitingToGoOn: isWaitingToGoOn).text != nil }

    var body: some View {
        if let text {
            HStack(spacing: 10) {
                Label(text, systemImage: isTrouble ? "wifi.exclamationmark" : "hourglass")
                if let host = center.host, let missing {
                    Button("Passar ao computador") { host.remove(missing.id) }.buttonStyle(.glass)
                }
            }
            .font(.callout)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .glassEffect()
            .padding(.top, 8)
            .accessibilityElement(children: .contain)
        }
    }

    private var info: RoomInfo? { center.host?.info ?? center.guest?.info }
    private var missing: RoomPerson? {
        info?.isPlaying == true ? info?.seats.compactMap { $0 }.first { !$0.isConnected } : nil
    }
    private var isTrouble: Bool { missing != nil || center.guest?.phase == .reconnecting }

    private var text: String? {
        if center.guest?.phase == .reconnecting { return "A conexão caiu. Tentando voltar à sala…" }
        if let missing { return "\(missing.name) perdeu a conexão. Esperando voltar." }
        if isWaitingToGoOn, !center.waitingFor.isEmpty {
            return "Esperando \(center.waitingFor.formatted(.list(type: .and).locale(Locale(identifier: "pt_BR"))))."
        }
        return nil
    }
}

/// Entrar em uma sala com o código e esperar a partida começar.
public struct JoinRoomView: View {
    private let title: (String) -> String?
    private let dismiss: () -> Void

    @State private var name = RoomCenter.shared.playerName
    @State private var code = ""
    @FocusState private var isCodeFocused: Bool
    private var center: RoomCenter { .shared }

    /// - Parameter title: nome do jogo com este identificador, ou `nil` se este Mac não o tem.
    public init(title: @escaping (String) -> String?, dismiss: @escaping () -> Void) {
        self.title = title
        self.dismiss = dismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let guest = center.guest, guest.phase != .connecting, let info = guest.info {
                Text(title(info.game) ?? "Sala").font(.title2.weight(.semibold))
                RoomSeats(info: info, me: nil, host: nil)
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(guest.phase == .reconnecting ? "A conexão caiu. Tentando voltar…" : "Esperando \(info.seats[0]?.name ?? "quem abriu a sala") começar.")
                        .foregroundStyle(Theme.quietInk)
                }
                HStack {
                    Spacer()
                    Button("Sair da sala", role: .cancel, action: cancel)
                }
            } else {
                Text("Entrar em uma sala").font(.title2.weight(.semibold))
                Text("Peça o código a quem abriu a sala. Os Macs precisam estar no mesmo Wi-Fi.")
                    .foregroundStyle(Theme.quietInk).fixedSize(horizontal: false, vertical: true)
                Form {
                    TextField("Código", text: Binding { code } set: { code = RoomCode.formatted($0) }, prompt: Text("ABC-234"))
                        .font(.title2.monospaced())
                        .focused($isCodeFocused)
                        .onSubmit(join)
                    TextField("Seu nome", text: $name).onSubmit(join)
                }
                .formStyle(.columns)
                .disabled(isSearching)
                if let notice = center.notice, !notice.isEmpty, !isSearching {
                    Label(notice, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    if isSearching {
                        ProgressView().controlSize(.small)
                        Text("Procurando a sala…").foregroundStyle(Theme.quietInk)
                    }
                    Spacer()
                    Button("Cancelar", role: .cancel, action: cancel).keyboardShortcut(.cancelAction)
                    Button("Entrar", action: join)
                        .keyboardShortcut(.defaultAction)
                        .disabled(RoomCode(code) == nil || isSearching || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .buttonStyle(.legible)
        .padding(20)
        .frame(width: 380)
        .onAppear {
            center.notice = nil
            isCodeFocused = true
        }
    }

    private var isSearching: Bool { center.guest != nil }

    private func join() {
        guard let code = RoomCode(code), !isSearching, !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        center.playerName = name
        center.join(code: code, name: name)
    }

    private func cancel() {
        center.leave()
        center.notice = nil
        dismiss()
    }
}
