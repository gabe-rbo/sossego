import AppKit
import CryptoKit
import SuiteCore

/// Quanto do arquivo já chegou, de 0 a 1.
@MainActor @Observable
final class UpdateProgress {
    var fraction = 0.0
}

/// Por que uma atualização não deu certo, em palavras para quem joga.
struct UpdateFailure: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

/// A parte da atualização que depende do sistema. A do Windows fica em `Windows/Shared`.
///
/// O app não tem conta de desenvolvedor da Apple, então a confiança vem de onde a instalação já tira a dela: a conexão
/// segura com o GitHub e a soma que ele publica para cada arquivo.
enum UpdateInstaller {
    static let asset = "Sossego-mac.zip"

    static var version: AppVersion? {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init)
    }

    /// O app só se troca onde pode escrever. Aberto direto da pasta de downloads, ele roda de uma cópia que não se altera.
    static var canInstall: Bool {
        let app = Bundle.main.bundleURL
        return app.pathExtension == "app" && !app.path.contains("/AppTranslocation/")
            && FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
            && FileManager.default.isWritableFile(atPath: app.path)
    }

    private static let session: URLSession = {
        let options = URLSessionConfiguration.ephemeral
        options.timeoutIntervalForRequest = 20
        options.httpAdditionalHeaders = ["User-Agent": "Sossego"]
        return URLSession(configuration: options)
    }()

    private static func check(_ response: URLResponse) throws {
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 { throw URLError(.badServerResponse) }
    }

    static func read(_ url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        try check(response)
        return data
    }

    private final class Watcher: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionTask?
        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) { lock.withLock { self.task = task } }
        var received: Int64 { lock.withLock { task?.countOfBytesReceived ?? 0 } }
    }

    /// Baixa, confere e deixa a versão nova pronta em uma pasta à parte. Nada do app instalado muda.
    static func prepare(_ update: AppUpdate, progress: UpdateProgress) async throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "Sossego-atualizacao-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let watcher = Watcher()
            let meter = Task { @MainActor in
                while !Task.isCancelled {
                    progress.fraction = min(1, Double(watcher.received) / Double(max(1, update.size)))
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
            defer { meter.cancel() }
            let (file, response) = try await session.download(from: update.file, delegate: watcher)
            try check(response)
            let zip = folder.appending(path: asset)
            try FileManager.default.moveItem(at: file, to: zip)
            try Task.checkCancellation()
            return try await unpack(zip, update)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    /// Fora da thread principal: a janela continua respondendo.
    @concurrent private static func unpack(_ zip: URL, _ update: AppUpdate) async throws -> URL {
        let sum = SHA256.hash(data: try Data(contentsOf: zip, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
        guard sum == update.sha256 else { throw UpdateFailure("O arquivo não chegou inteiro. O Sossego continua como estava.") }
        let folder = zip.deletingLastPathComponent().appending(path: "novo", directoryHint: .isDirectory)
        let app = folder.appending(path: "Sossego.app", directoryHint: .isDirectory)
        let damaged = UpdateFailure("O arquivo baixado está com defeito. O Sossego continua como estava.")
        guard run("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path]),
              run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]),
              let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist")),
              info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
              (info["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init) == update.version
        else { throw damaged }
        if let needed = info["LSMinimumSystemVersion"] as? String {
            let numbers = needed.split(separator: ".").compactMap { Int($0) } + [0, 0, 0]
            let system = OperatingSystemVersion(majorVersion: numbers[0], minorVersion: numbers[1], patchVersion: numbers[2])
            guard ProcessInfo.processInfo.isOperatingSystemAtLeast(system) else {
                throw UpdateFailure("Esta versão precisa do macOS \(needed) ou mais novo.")
            }
        }
        return app
    }

    private static func run(_ tool: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    /// Põe a versão nova no lugar da que está aberta. Se algo falhar, a antiga volta.
    @concurrent static func install(_ new: URL) async throws {
        try swap(new, into: Bundle.main.bundleURL)
        try? FileManager.default.removeItem(at: new.deletingLastPathComponent().deletingLastPathComponent())
    }

    static func swap(_ new: URL, into app: URL) throws {
        let files = FileManager.default
        let mark = "\(ProcessInfo.processInfo.processIdentifier)"
        let ready = app.deletingLastPathComponent().appending(path: ".Sossego-novo.\(mark)", directoryHint: .isDirectory)
        let old = app.deletingLastPathComponent().appending(path: ".Sossego-antigo.\(mark)", directoryHint: .isDirectory)
        let refused = UpdateFailure("O Mac não deixou trocar o app. O Sossego continua como estava.")
        // A antiga só sai do lugar com a nova inteira na mesma pasta.
        do { try files.copyItem(at: new, to: ready) } catch {
            try? files.removeItem(at: ready)
            throw refused
        }
        do { try files.moveItem(at: app, to: old) } catch {
            try? files.removeItem(at: ready)
            throw refused
        }
        do { try files.moveItem(at: ready, to: app) } catch {
            try? files.moveItem(at: old, to: app)
            try? files.removeItem(at: ready)
            throw refused
        }
        try? files.removeItem(at: old)
    }

    /// Fecha o app, que grava as partidas ao sair, e abre a versão nova só depois: as duas juntas gravariam uma por cima da outra.
    @MainActor static func reopen() throws {
        let helper = Process()
        helper.executableURL = URL(filePath: "/bin/sh")
        helper.arguments = [
            "-c", #"n=0; while kill -0 "$1" 2>/dev/null; do n=$((n+1)); [ $n -gt 300 ] && exit; sleep 0.2; done; exec /usr/bin/open "$2""#,
            "sh", "\(ProcessInfo.processInfo.processIdentifier)", Bundle.main.bundleURL.path,
        ]
        try helper.run()
        // Uma folha aberta impediria o app de fechar.
        for window in NSApp.windows { window.preventsApplicationTerminationWhenModal = false }
        NSApp.terminate(nil)
    }

    @MainActor static func open(_ page: URL) { NSWorkspace.shared.open(page) }
}
