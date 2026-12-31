import Foundation
import PortUI
import SuiteCore
import protocol SwiftCrossUI.ObservableObject
import class SwiftCrossUI.Published
#if os(Windows)
import WinNet
#endif

/// Quanto do arquivo já chegou, de 0 a 1.
///
/// Não pode ser `@Observable`: o SwiftCrossUI refaria a biblioteca inteira a cada mudança.
@MainActor final class UpdateProgress: SwiftCrossUI.ObservableObject {
    @SwiftCrossUI.Published var fraction = 0.0
}

/// Por que uma atualização não deu certo, em palavras para quem joga.
struct UpdateFailure: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

/// A atualização no Windows: baixa o instalador, confere a soma que o GitHub publica e o deixa trocar o programa.
/// No Mac, onde esta montagem só serve para conferir as telas, ela lê a lista mas não instala.
enum UpdateInstaller {
    static let asset = "Sossego-windows-instalador.exe"

    /// Quem diz a versão é o programa: ela é escrita nele durante a montagem.
    static var version: AppVersion? { nil }

    static var canInstall: Bool {
        // Só o que o instalador pôs no lugar tem um desinstalador ao lado.
        #if os(Windows)
        FileManager.default.fileExists(atPath: Bundle.main.bundleURL.appendingPathComponent("unins000.exe").path)
        #else
        true
        #endif
    }

    static func read(_ url: URL) async throws -> Data {
        #if os(Windows)
        let page = Received()
        try await receive(url) { page.data.append($0) }
        return page.data
        #else
        try await URLSession.shared.data(from: url).0
        #endif
    }

    #if os(Windows)
    private final class Received: @unchecked Sendable { var data = Data() }

    /// Os bytes chegam em outra thread, um pedaço depois do outro.
    private final class Reception: @unchecked Sendable {
        let take: (Data) throws -> Void
        private let lock = NSLock()
        private var isCancelled = false
        var failure: (any Error)?
        init(_ take: @escaping (Data) throws -> Void) { self.take = take }
        func cancel() { lock.withLock { isCancelled = true } }
        var goesOn: Bool { lock.withLock { !isCancelled } }
    }

    private static func receive(_ url: URL, _ take: @escaping @Sendable (Data) throws -> Void) async throws {
        let reception = Reception(take)
        let status: Int32 = await withTaskCancellationHandler {
            await withCheckedContinuation { done in
                let thread = Thread {
                    done.resume(returning: wn_download(url.absoluteString, { context, bytes, count in
                        let reception = Unmanaged<Reception>.fromOpaque(context!).takeUnretainedValue()
                        guard reception.goesOn else { return 0 }
                        guard let bytes, count > 0 else { return 1 }
                        do { try reception.take(Data(bytes: bytes, count: Int(count))) } catch {
                            reception.failure = error
                            return 0
                        }
                        return 1
                    }, Unmanaged.passUnretained(reception).toOpaque()))
                }
                thread.name = "Atualização"
                thread.start()
            }
        } onCancel: { reception.cancel() }
        try Task.checkCancellation()
        if let failure = reception.failure { throw failure }
        guard status == 200 else { throw URLError(.badServerResponse) }
    }
    #endif

    /// Baixa e confere. O programa instalado não muda.
    static func prepare(_ update: AppUpdate, progress: UpdateProgress) async throws -> URL {
        #if os(Windows)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Sossego-atualizacao", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(asset)
        do {
            guard FileManager.default.createFile(atPath: file.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
            let output = try FileHandle(forWritingTo: file)
            defer { try? output.close() }
            let size = max(1, update.size)
            let count = Counter()
            try await receive(update.file) { data in
                try output.write(contentsOf: data)
                // Uma mudança por centésimo basta para a barra.
                if let percent = count.add(data.count, of: size) { Task { @MainActor in progress.fraction = Double(percent) / 100 } }
            }
            try output.close()
            guard try await sum(of: file) == update.sha256 else {
                throw UpdateFailure("O arquivo não chegou inteiro. O Sossego continua como estava.")
            }
            return file
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        #else
        throw UpdateFailure("Esta cópia de teste não se atualiza.")
        #endif
    }

    #if os(Windows)
    private final class Counter: @unchecked Sendable {
        private var received = 0, shown = 0
        func add(_ count: Int, of size: Int) -> Int? {
            received += count
            let percent = min(100, received * 100 / size)
            guard percent > shown else { return nil }
            shown = percent
            return percent
        }
    }

    @concurrent private static func sum(of file: URL) async throws -> String {
        let bytes = [UInt8](try Data(contentsOf: file))
        var hash = [UInt8](repeating: 0, count: 32)
        guard wn_sha256(bytes, UInt32(bytes.count), &hash) == 1 else { throw CocoaError(.fileReadUnknown) }
        return hash.map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
    }
    #endif

    /// Começa o instalador, que espera este programa fechar, troca os arquivos e o abre de novo.
    static func install(_ installer: URL) async throws {
        #if os(Windows)
        let process = Process()
        process.executableURL = installer
        // Fora da pasta do programa, que vai ser trocada.
        process.currentDirectoryURL = installer.deletingLastPathComponent()
        process.arguments = ["/SILENT", "/NORESTART", "/ESPERAR=\(ProcessInfo.processInfo.processIdentifier)", "/REABRIR=1"]
        do { try process.run() } catch {
            throw UpdateFailure("O Windows não deixou abrir o instalador. O Sossego continua como estava.")
        }
        #endif
    }

    /// Fecha o programa pelo mesmo caminho do botão da janela, que grava as partidas.
    @MainActor static func reopen() throws {
        Quitting.run()
        exit(0)
    }

    @MainActor static func open(_ page: URL) {
        #if os(Windows)
        wn_open(page.absoluteString)
        #endif
    }
}
