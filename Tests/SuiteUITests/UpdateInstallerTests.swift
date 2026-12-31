import Foundation
@testable import SuiteUI
import Testing

/// A troca do app, em pastas de mentira: ou a versão nova entra inteira, ou a antiga continua no lugar.
@Suite struct UpdateInstallerTests {
    private func folders(_ body: (_ app: URL, _ new: URL) throws -> Void) throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appending(path: "teste-troca-\(UUID().uuidString)", directoryHint: .isDirectory)
        let app = root.appending(path: "Aplicativos/Sossego.app", directoryHint: .isDirectory)
        let new = root.appending(path: "novo/Sossego.app", directoryHint: .isDirectory)
        for (folder, text) in [(app, "antiga"), (new, "nova")] {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: folder.appending(path: "versao"))
        }
        defer {
            try? files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: app.deletingLastPathComponent().path)
            try? files.removeItem(at: root)
        }
        try body(app, new)
    }

    private func version(_ app: URL) -> String? { try? String(contentsOf: app.appending(path: "versao"), encoding: .utf8) }
    private func neighbors(_ app: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: app.deletingLastPathComponent().path)
    }

    @Test func theNewOneTakesThePlace() throws {
        try folders { app, new in
            try UpdateInstaller.swap(new, into: app)
            #expect(version(app) == "nova")
            #expect(try neighbors(app) == ["Sossego.app"])
        }
    }

    @Test func aFailureKeepsTheOldOne() throws {
        try folders { app, new in
            #expect(throws: UpdateFailure.self) { try UpdateInstaller.swap(new.appending(path: "falta"), into: app) }
            #expect(version(app) == "antiga")
            #expect(try neighbors(app) == ["Sossego.app"])

            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: app.deletingLastPathComponent().path)
            #expect(throws: UpdateFailure.self) { try UpdateInstaller.swap(new, into: app) }
            #expect(version(app) == "antiga")
        }
    }
}
