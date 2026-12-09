import Foundation
import Testing
import PhotoSiftTestSupport
@testable import PhotoSiftCore

/// ⌘E: exporting the current photo or the grid selection to Album/ without the sheet.
@MainActor
@Suite("SessionExportTargetsTests")
struct SessionExportTargetsTests {
    private let fileManager = FileManager.default

    private func make(_ spec: FixtureFolder.Spec) throws -> (Session, URL) {
        let fixture = try FixtureFolder.make(spec)
        return (try Session(folder: fixture.url, saveDelay: .zero), fixture.url)
    }

    private func exists(_ folder: URL, _ name: String) -> Bool {
        fileManager.fileExists(atPath: folder.appendingPathComponent(name).path)
    }

    @Test func exportsOnlyTheCurrentPhoto() async throws {
        let (session, folder) = try make(.init(pairs: ["A1", "A2"]))
        let summary = await session.exportTargets()
        #expect(summary.copied == 1)
        #expect(exists(folder, "Album/A1.JPG"))
        #expect(!exists(folder, "Album/A2.JPG"))
        #expect(session.exportStatuses["A1"] == .current)
        #expect(session.exportCount == 1)
        #expect(session.currentID == "A1")
        #expect(!session.isExporting)
        #expect(session.toast?.text == "A1 → Album/")
        #expect(session.toast?.subtext == nil)
    }

    @Test func rendersAnEditedPhoto() async throws {
        let (session, folder) = try make(.init(pairs: ["A1"]))
        session.updateEdit { $0.temperature = 30 }
        let summary = await session.exportTargets()
        #expect(summary.rendered == 1 && summary.copied == 0)
        #expect(exists(folder, "Album/A1.JPG"))
        #expect(session.exportStatuses["A1"] == .current)
    }

    @Test func upToDatePhotoWritesNothing() async throws {
        let (session, _) = try make(.init(pairs: ["A1"]))
        await session.exportTargets()
        let summary = await session.exportTargets()
        #expect(summary == ExportSummary())
        #expect(session.toast?.text == "A1 is up to date in Album/")
    }

    @Test func markedForDeletionIsSkippedAndNotTrashed() async throws {
        let (session, folder) = try make(.init(pairs: ["A1"]))
        session.toggleDeletion()
        let summary = await session.exportTargets()
        #expect(summary == ExportSummary())
        #expect(exists(folder, "A1.JPG") && exists(folder, "A1.ARW"))
        #expect(!exists(folder, "Album/A1.JPG"))
        #expect(session.toast?.text == "A1 is marked for deletion")
    }

    @Test func rawOnlyHasNothingToExport() async throws {
        let (session, folder) = try make(.init(rawOnly: ["R1"]))
        await session.exportTargets()
        #expect(!exists(folder, "Album"))
        #expect(session.toast?.text == "R1 has no JPEG to export")
    }

    @Test func foreignFileIsNotOverwritten() async throws {
        let (session, folder) = try make(.init(pairs: ["A1"]))
        let album = folder.appendingPathComponent("Album", isDirectory: true)
        try fileManager.createDirectory(at: album, withIntermediateDirectories: true)
        let foreign = album.appendingPathComponent("A1.JPG")
        try Data("not ours".utf8).write(to: foreign)
        await session.exportTargets()
        #expect(try Data(contentsOf: foreign) == Data("not ours".utf8))
        #expect(session.toast?.text == "Album/ already has another A1 file")
    }

    @Test func gridSelectionExportsSelectedAndSkipsMarked() async throws {
        let (session, folder) = try make(.init(pairs: ["A1", "A2", "A3", "A4"]))
        session.toggleView()
        session.select("A2")
        session.toggleDeletion()
        session.select("A1")
        session.select("A2", modifiers: .command)
        session.select("A3", modifiers: .command)
        let summary = await session.exportTargets()
        #expect(summary.copied == 2)
        #expect(exists(folder, "Album/A1.JPG") && exists(folder, "Album/A3.JPG"))
        #expect(!exists(folder, "Album/A2.JPG") && !exists(folder, "Album/A4.JPG"))
        #expect(exists(folder, "A2.JPG"))
        #expect(session.toast?.text == "2 photos → Album/")
        #expect(session.toast?.subtext == "Skipped: 1.")
    }

}
