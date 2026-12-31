import Foundation
import SuiteCore
import Testing

@Suite struct AppUpdateTests {
    private static let source = "https://github.com/gabe-rbo/sossego/releases/download/"
    private static let sum = String(repeating: "ab", count: 32)

    private func release(_ tag: String, body: String = "", flags: String = #""draft":false,"prerelease":false"#,
                         asset: String = "Sossego-mac.zip", from: String = source, digest: String = "\"sha256:\(sum)\"") throws -> String {
        let text = String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
        return """
        {"tag_name":"\(tag)","body":\(text),\(flags),"assets":[{"name":"\(asset)","size":9,"digest":\(digest),
        "browser_download_url":"\(from)\(tag)/\(asset)"}]}
        """
    }

    private func find(_ releases: [String], from current: String = "0.2.0") throws -> AppUpdate? {
        try AppUpdate.find(in: Data("[\(releases.joined(separator: ","))]".utf8), newerThan: #require(AppVersion(current)),
                           asset: "Sossego-mac.zip", source: Self.source)
    }

    @Test func versionsCompareAsNumbers() throws {
        func version(_ text: String) throws -> AppVersion { try #require(AppVersion(text)) }
        #expect(try version("0.10.0") > version("0.9.9"))
        #expect(try version("v1.2") == version("1.2.0"))
        #expect(try version("0.2.1") > version("0.2"))
        #expect(try version("v0.3").description == "0.3.0")
        for bad in ["", "v", "1..2", "1.2.3.4", "1.2-beta", "-1", "+1", "1.2.x", "99999999999999999999"] { #expect(AppVersion(bad) == nil, "\(bad)") }
    }

    @Test func findsTheNewestAndTellsAllTheNews() throws {
        let update = try #require(try find([release("v0.3.0", body: "- três"), release("v0.10.0", body: "- dez"), release("v0.2.0", body: "- dois")]))
        #expect(update.version == AppVersion("0.10.0"))
        #expect(update.news.map(\.version.description) == ["0.10.0", "0.3.0"])
        #expect(update.news.map(\.lines) == [[.bullet("dez")], [.bullet("três")]])
        #expect(update.sha256 == Self.sum)
        #expect(update.file.absoluteString == Self.source + "v0.10.0/Sossego-mac.zip")
    }

    @Test func ignoresWhatCannotBeInstalled() throws {
        #expect(try find([]) == nil)
        #expect(try find([release("v0.2.0"), release("v0.1.0")]) == nil)
        #expect(try find([release("v0.3.0", flags: #""draft":true,"prerelease":false"#)]) == nil)
        #expect(try find([release("v0.3.0", flags: #""draft":false,"prerelease":true"#)]) == nil)
        #expect(try find([release("v0.3.0", asset: "Sossego-windows-instalador.exe")]) == nil)
        #expect(try find([release("v0.3.0", digest: "null")]) == nil)
        #expect(try find([release("v0.3.0", digest: "\"sha256:ab\"")]) == nil)
        #expect(try find([release("v0.3.0", from: "https://exemplo.com/")]) == nil)
        #expect(throws: (any Error).self) { try find(["{\"message\":\"limite\"}"]) }
    }

    @Test func newsLeaveOutHowToInstall() {
        let notes = """
        **85 jogos** em um app.

        ## O que mudou desde a 0.1.0

        ### Buraco
        - **Ver jogos** mostra as canastras
          dos dois lados.
        - Veja o [passo a passo](https://exemplo.com/a) e `V`.

        ### Tutoriais
        Quinze jogos
        ganharam um.

        ## Mac
        No Terminal:
        """
        let expected: [NewsLine] = [
            .heading("Buraco"), .bullet("**Ver jogos** mostra as canastras dos dois lados."),
            .bullet("Veja o passo a passo e V."), .heading("Tutoriais"), .paragraph("Quinze jogos ganharam um."),
        ]
        #expect(NewsLine.read(notes) == expected)
        #expect(NewsLine.read(notes.replacingOccurrences(of: "\n", with: "\r\n")) == expected)
        #expect(NewsLine.read("Só um conserto.\n\n```bash\ncurl\n```\n> Aviso") == [.paragraph("Só um conserto."), .paragraph("Aviso")])
        #expect(NewsLine.read("").isEmpty)
    }

    @Test func remembersWhenToAsk() throws {
        let name = "teste-atualizacao-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let memory = UpdateMemory(defaults), now = Date(timeIntervalSince1970: 1_800_000_000)
        let (third, fourth) = try (#require(AppVersion("0.3.0")), #require(AppVersion("0.4.0")))

        #expect(memory.isAutomatic && memory.isDue(at: now))
        memory.markChecked(at: now)
        #expect(!memory.isDue(at: now + 3600))
        #expect(memory.isDue(at: now + 86400))
        #expect(memory.isDue(at: now - 3600))
        memory.isAutomatic = false
        #expect(!memory.isDue(at: now + 86400))

        #expect(memory.mayAnnounce(third, at: now))
        memory.postpone(third, at: now)
        #expect(!memory.mayAnnounce(third, at: now + 86400))
        #expect(memory.mayAnnounce(fourth, at: now + 86400))
        #expect(memory.mayAnnounce(third, at: now + 4 * 86400))
        memory.skip(third)
        #expect(!memory.mayAnnounce(third, at: now + 4 * 86400))
        #expect(memory.mayAnnounce(fourth, at: now))
    }
}
