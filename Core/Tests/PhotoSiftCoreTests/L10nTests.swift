import Testing
@testable import PhotoSiftCore

/// Uses the explicit `in:` parameter only: `L10n.language` is global and tests run in parallel.
@Suite("L10nTests")
struct L10nTests {
    @Test func trPicksTheLanguage() {
        #expect(L10n.tr("Delete", "Usuń", in: .en) == "Delete")
        #expect(L10n.tr("Delete", "Usuń", in: .pl) == "Usuń")
    }

    @Test func photos() {
        #expect(L10n.photos(1, in: .en) == "1 photo")
        #expect(L10n.photos(0, in: .en) == "0 photos")
        #expect(L10n.photos(3, in: .en) == "3 photos")
        #expect(L10n.photos(1, in: .pl) == "1 zdjęcie")
        #expect(L10n.photos(3, in: .pl) == "3 zdjęcia")
        #expect(L10n.photos(5, in: .pl) == "5 zdjęć")
    }

    @Test func rawFiles() {
        #expect(L10n.rawFiles(1, in: .en) == "1 RAW file")
        #expect(L10n.rawFiles(2, in: .en) == "2 RAW files")
        #expect(L10n.rawFiles(1, in: .pl) == "1 plik RAW")
        #expect(L10n.rawFiles(2, in: .pl) == "2 pliki RAW")
        #expect(L10n.rawFiles(7, in: .pl) == "7 plików RAW")
    }

    @Test func list() {
        #expect(L10n.list([], in: .en) == "")
        #expect(L10n.list(["JPEG"], in: .en) == "JPEG")
        #expect(L10n.list(["JPEG", "ARW"], in: .en) == "JPEG and ARW")
        #expect(L10n.list(["JPEG", "ARW", "XMP"], in: .en) == "JPEG, ARW and XMP")
        #expect(L10n.list(["JPEG", "ARW", "XMP"], in: .pl) == "JPEG, ARW i XMP")
    }

    @Test func plural() {
        func mask(_ count: Int, _ language: AppLanguage) -> String {
            L10n.plural(count, en: "mask", "masks", pl: "maska", "maski", "masek", in: language)
        }
        #expect(mask(1, .en) == "mask")
        #expect(mask(2, .en) == "masks")
        #expect(mask(1, .pl) == "maska")
        #expect(mask(3, .pl) == "maski")
        #expect(mask(5, .pl) == "masek")
        #expect(mask(22, .pl) == "maski")
    }
}
