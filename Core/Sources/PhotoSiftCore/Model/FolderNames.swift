import Foundation

/// Names of the subfolders Photo Sift writes in a session folder; editable in Settings.
public struct FolderNames: Equatable, Sendable {
    /// Where "Send to Darkroom" moves the RAWs (folder target).
    public var darkroom: String
    /// Where Export writes the finished JPEGs.
    public var album: String

    public static let standard = FolderNames(darkroom: "Darkroom", album: "Album")

    public init(darkroom: String, album: String) {
        self.darkroom = darkroom
        self.album = album
    }

    /// A single path component: not empty, no "/" or ":", not hidden, not "." or "..".
    public static func isValid(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed == name, !trimmed.hasPrefix(".") else { return false }
        return !trimmed.contains("/") && !trimmed.contains(":")
    }

    /// Both names valid and different from each other (case-insensitive, as on APFS).
    public var isValid: Bool {
        Self.isValid(darkroom) && Self.isValid(album) && darkroom.lowercased() != album.lowercased()
    }
}
