import Foundation
import Observation
import SuiteCore

/// Procura versões novas no GitHub, conta o que elas trazem e, se a pessoa quiser, troca o app.
///
/// Sozinho, procura uma vez por dia e só fala quando há o que instalar: sem internet, nada aparece.
@MainActor @Observable
public final class UpdateCenter {
    public static let shared = UpdateCenter()
    static let page = URL(string: "https://github.com/gabe-rbo/sossego/releases/latest")!

    enum Phase: Equatable {
        /// Nada em andamento. Com `update`, é a hora de escolher.
        case resting
        case checking, current, downloading, installing
        case failed(String)
    }

    private(set) var phase = Phase.resting
    private(set) var update: AppUpdate?
    /// O aviso está na tela.
    public var isShowing = false
    /// Há uma versão nova da qual ainda não se falou.
    public private(set) var hasAnnouncement = false
    var isAutomatic: Bool { didSet { memory.isAutomatic = isAutomatic } }

    @ObservationIgnored let progress = UpdateProgress()
    @ObservationIgnored private(set) var version: AppVersion?
    @ObservationIgnored private let memory: UpdateMemory
    @ObservationIgnored private var work: Task<Void, Never>?

    init(memory: UpdateMemory = UpdateMemory(), version: AppVersion? = nil) {
        self.memory = memory
        self.version = version
        isAutomatic = memory.isAutomatic
    }

    /// Para testes: `SOSSEGO_ATUALIZACOES` é o endereço de outra lista de versões, com os arquivos ao lado dela, e
    /// `SOSSEGO_VERSAO` faz o app se passar por outra versão.
    private static let variables = ProcessInfo.processInfo.environment
    private static var list: String { variables["SOSSEGO_ATUALIZACOES"] ?? "https://api.github.com/repos/gabe-rbo/sossego/releases?per_page=30" }
    private static var source: String {
        guard let list = variables["SOSSEGO_ATUALIZACOES"] else { return "https://github.com/gabe-rbo/sossego/releases/download/" }
        return String(list[...(list.lastIndex(of: "/") ?? list.startIndex)])
    }

    /// Em um teste, conta o que aconteceu a quem o abriu.
    private static func note(_ text: String) {
        guard variables["SOSSEGO_ATUALIZACOES"] != nil else { return }
        FileHandle.standardError.write(Data("atualização: \(text)\n".utf8))
    }

    /// Cópias de teste e fotos não procuram sozinhas: o aviso cobriria a tela.
    private static var isRehearsal: Bool {
        guard variables["SOSSEGO_ATUALIZACOES"] == nil else { return false }
        return ["SOSSEGO_JOGO", "SOSSEGO_FOTO", "SOSSEGO_MEDIR"].contains { variables[$0] != nil }
            || UserDefaults.standard.string(forKey: "AbrirJogo") != nil || UserDefaults.standard.bool(forKey: "RodarEmSegundoPlano")
    }

    /// Procura sozinho enquanto o app está aberto.
    /// - Parameter own: a versão deste app, onde o sistema não a sabe dizer.
    public func watch(version own: String? = nil) async {
        version = version ?? (Self.variables["SOSSEGO_VERSAO"] ?? own).flatMap(AppVersion.init) ?? UpdateInstaller.version
        guard !Self.isRehearsal else { return }
        while !Task.isCancelled {
            if memory.isDue(at: .now), work == nil, !isShowing, !hasAnnouncement { await look() }
            try? await Task.sleep(for: .seconds(3600))
        }
    }

    private func find() async throws -> AppUpdate? {
        guard let version, let url = URL(string: Self.list) else { return nil }
        return try AppUpdate.find(in: await UpdateInstaller.read(url), newerThan: version, asset: UpdateInstaller.asset, source: Self.source)
    }

    /// Uma falha fica em silêncio, e a próxima volta tenta de novo.
    private func look() async {
        let answer: AppUpdate?
        do { answer = try await find() } catch { return Self.note("a busca falhou, \(error)") }
        Self.note("achou \(answer?.version.description ?? "nada")")
        guard let found = answer else { return memory.markChecked(at: .now) }
        // Enquanto a busca andava, alguém pode ter pedido outra.
        guard work == nil, !isShowing else { return }
        guard memory.mayAnnounce(found.version, at: .now) else { return memory.markChecked(at: .now) }
        update = found
        hasAnnouncement = true
    }

    /// Mostra o aviso que esperava uma boa hora.
    public func announce() {
        guard hasAnnouncement else { return }
        hasAnnouncement = false
        phase = .resting
        isShowing = true
        Self.note("avisou")
    }

    /// Quando a pessoa pede para procurar.
    public func ask() {
        guard work == nil, !isShowing else { return }
        hasAnnouncement = false
        isShowing = true
        search()
    }

    private func search() {
        phase = .checking
        update = nil
        start { center in
            do {
                let found = try await center.find()
                try Task.checkCancellation()
                center.memory.markChecked(at: .now)
                center.update = found
                center.phase = found == nil ? .current : .resting
            } catch {
                if !Task.isCancelled { center.phase = .failed("Confira se há internet e tente de novo.") }
            }
        }
    }

    private func start(_ action: @escaping @MainActor (UpdateCenter) async -> Void) {
        work?.cancel()
        work = Task {
            await action(self)
            if !Task.isCancelled { work = nil }
        }
    }

    // MARK: Escolhas

    func retry() { update == nil ? search() : install() }

    func postpone() {
        if let update {
            memory.postpone(update.version, at: .now)
            memory.markChecked(at: .now)
        }
        close()
    }

    func skip() {
        if let update {
            memory.skip(update.version)
            memory.markChecked(at: .now)
        }
        close()
    }

    func openPage() {
        UpdateInstaller.open(Self.page)
        postpone()
    }

    /// Fecha o aviso e desiste do que estiver em andamento.
    func close() {
        // Com a troca começada, não há o que cancelar.
        guard phase != .installing else { return }
        work?.cancel()
        work = nil
        isShowing = false
    }

    func install() {
        guard let update, !RoomCenter.shared.isActive else { return }
        phase = .downloading
        progress.fraction = 0
        start { center in
            do {
                let new = try await UpdateInstaller.prepare(update, progress: center.progress)
                try Task.checkCancellation()
                center.phase = .installing
                Self.note("instalando")
                try await UpdateInstaller.install(new)
                try UpdateInstaller.reopen()
            } catch {
                guard !Task.isCancelled else { return }
                Self.note("a troca falhou, \(error)")
                center.phase = .failed((error as? UpdateFailure)?.message
                    ?? "Não deu para baixar. Confira se há internet e tente de novo; o Sossego continua como estava.")
            }
        }
    }
}
