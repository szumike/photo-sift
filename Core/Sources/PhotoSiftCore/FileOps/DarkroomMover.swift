import Foundation

public struct DarkroomReport: Sendable, Equatable {
    public struct Failure: Sendable, Equatable {
        public let id: String
        public let message: String
    }

    /// Ids whose ARW (and XMP, if present) were copied to `Ciemnia/`.
    public var moved: [String] = []
    /// Ids skipped because a target file already exists in `Ciemnia/`; nothing was touched.
    public var conflicts: [String] = []
    /// Ids skipped because the photo has no ARW in the session folder.
    public var withoutRaw: [String] = []
    public var failures: [Failure] = []
}

/// Copies the ARW and XMP of photos to `<session folder>/Ciemnia/`. Session files stay in place
/// and existing files in `Ciemnia/` are never overwritten.
public struct DarkroomMover: Sendable {
    private let sidecarStore = SidecarStore()

    private let sessionFolder: URL
    private let folderName: String

    /// - Parameters:
    ///   - sessionFolder: only files lying directly in this folder are moved.
    ///   - folderName: the Darkroom subfolder (Settings).
    public init(sessionFolder: URL, folderName: String = FolderNames.standard.darkroom) {
        self.sessionFolder = sessionFolder
        self.folderName = folderName
    }

    public func send(_ items: [PhotoItem]) -> DarkroomReport {
        var report = DarkroomReport()
        let fileManager = FileManager.default

        for item in items {
            guard let rawURL = item.rawURL else {
                report.withoutRaw.append(item.id)
                continue
            }
            let root = sessionFolder.standardizedFileURL
            guard
                rawURL.deletingLastPathComponent().standardizedFileURL == root,
                item.sidecarURL.deletingLastPathComponent().standardizedFileURL == root
            else {
                report.failures.append(.init(id: item.id, message: tr("File outside the session folder", "Plik poza folderem sesji")))
                continue
            }
            let darkroom = root.appendingPathComponent(folderName, isDirectory: true)
            let hasSidecar = fileManager.fileExists(atPath: item.sidecarURL.path)

            let rawTarget = darkroom.appendingPathComponent(rawURL.lastPathComponent)
            let sidecarTarget = darkroom.appendingPathComponent(item.sidecarURL.lastPathComponent)
            if fileManager.fileExists(atPath: rawTarget.path)
                || (hasSidecar && fileManager.fileExists(atPath: sidecarTarget.path))
            {
                report.conflicts.append(item.id)
                continue
            }

            do {
                try fileManager.createDirectory(at: darkroom, withIntermediateDirectories: true)
                // Copy (an APFS clone): the RAW always stays in the session folder.
                try fileManager.copyItem(at: rawURL, to: rawTarget)
                if hasSidecar {
                    // Copy: the session XMP keeps the JPEG's edits, the Darkroom copy goes to Lightroom clean.
                    try fileManager.copyItem(at: item.sidecarURL, to: sidecarTarget)
                    try sidecarStore.clearPhotoSiftFields(at: sidecarTarget)
                }
                report.moved.append(item.id)
            } catch {
                report.failures.append(.init(id: item.id, message: error.localizedDescription))
            }
        }
        return report
    }
}
