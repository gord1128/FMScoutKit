import Testing
import Foundation
@testable import FMScoutKit

/// 구단 엠블럼 팩.
///
/// **얼굴 팩과 구조가 다르다.** 얼굴은 팩마다 `config.xml` 로 uid 와 파일을 잇는데,
/// 엠블럼 팩은 config 없이 파일 이름만으로 되는 것이 흔하다 — 실제 보스 폴더의
/// `00 logos/Clubs/Normal` 에는 config 가 없고 `1000037_club.png` 가 78,522장 들어 있다.
/// 그래서 **접두사만이 아니라 접미사도 배워야** 한다.
@Suite("구단 엠블럼")
struct EmblemTests {

    private static func make(_ folders: [(name: String, config: String?, files: [String])]) -> URL {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("emblem-\(UUID().uuidString)")
        let fm = FileManager.default
        for f in folders {
            let d = root.appendingPathComponent(f.name)
            try? fm.createDirectory(at: d, withIntermediateDirectories: true)
            if let c = f.config {
                try? c.write(to: d.appendingPathComponent("config.xml"),
                             atomically: true, encoding: .utf8)
            }
            for name in f.files {
                fm.createFile(atPath: d.appendingPathComponent(name).path,
                              contents: Data([0x89, 0x50]))
            }
        }
        return root
    }

    private static func config(_ rows: [(String, String)]) -> String {
        let body = rows.map { #"<record from="\#($0.0)" to="\#($0.1)"/>"# }.joined(separator: "\n")
        return "<record><list id=\"maps\">\n\(body)\n</list></record>"
    }

    @Test("config 로 잇는 팩을 읽는다")
    func configPack() {
        let root = Self.make([("01logos", Self.config([
            ("logo_680", "graphics/pictures/club/680/logo"),
            ("logo_681", "graphics/pictures/club/681/logo"),
        ]), ["logo_680.png", "logo_681.png"])])
        #expect(EmblemPacks(graphicsFolder: root).url(for: 680)?.lastPathComponent == "logo_680.png")
    }

    @Test("config 없이 파일 이름만으로도 읽는다")
    func conventionPack() {
        // 접미사가 붙는다 — 얼굴 팩에는 없던 모양이다.
        let root = Self.make([("00 logos", nil,
                               ["1000037_club.png", "1000038_club.png", "680_club.png"])])
        #expect(EmblemPacks(graphicsFolder: root).url(for: 680)?.lastPathComponent == "680_club.png")
    }

    @Test("접두사도 접미사도 없는 팩")
    func bareNames() {
        let root = Self.make([("logos", nil, ["680.png", "681.png", "682.png"])])
        #expect(EmblemPacks(graphicsFolder: root).url(for: 681)?.lastPathComponent == "681.png")
    }

    @Test("규칙이 갈리는 폴더는 버린다")
    func inconsistentNaming() {
        // 억지로 하나를 고르면 절반이 조용히 틀린 파일을 가리킨다.
        let root = Self.make([("logos", nil,
                               ["680_club.png", "681.png", "682logo.png", "683_club.png"])])
        #expect(EmblemPacks(graphicsFolder: root).isEmpty)
    }

    @Test("선수 사진 매핑을 구단으로 읽지 않는다")
    func personIsNotClub() {
        // 같은 형식으로 선수 초상도 들어 있다. 섞으면 선수 번호를 구단 번호로 읽어
        // 엉뚱한 엠블럼이 붙는다.
        let root = Self.make([("faces", Self.config([
            ("face_1000042", "graphics/pictures/person/1000042/portrait"),
        ]), ["face_1000042.png"])])
        #expect(EmblemPacks(graphicsFolder: root).isEmpty)
    }

    @Test("폴더 이름 순에서 뒤에 오는 팩이 이긴다")
    func laterFolderWins() {
        // FM 규칙. 얼굴 팩과 같다.
        let root = Self.make([
            ("00old", nil, ["680_club.png"]),
            ("01new", nil, ["680_club.png"]),
        ])
        #expect(EmblemPacks(graphicsFolder: root).url(for: 680)?
            .deletingLastPathComponent().lastPathComponent == "01new")
    }

    @Test("폴더가 없어도 안 깨진다")
    func missingFolder() {
        let packs = EmblemPacks(graphicsFolder: URL(fileURLWithPath: "/nope/nothing"))
        #expect(packs.isEmpty)
        #expect(packs.url(for: 680) == nil)
    }

    @Test("그림이 아닌 파일은 규칙에 안 넣는다")
    func ignoresNonImages() {
        let root = Self.make([("logos", nil,
                               ["680_club.png", "681_club.png", "readme.txt", ".DS_Store"])])
        #expect(EmblemPacks(graphicsFolder: root).url(for: 681)?.lastPathComponent
                == "681_club.png")
    }
}

/// 실제 그래픽 폴더로 재는 시험. 폴더가 안 붙어 있으면 조용히 넘어간다.
@Suite("구단 엠블럼 — 실제 폴더")
struct EmblemLiveTests {
    static let folder = URL(fileURLWithPath: "/Volumes/Hyeon/FM26/graphics")

    @Test("실제 팩에서 규칙을 배운다", .enabled(if: FileManager.default
        .fileExists(atPath: EmblemLiveTests.folder.path)))
    func learnsRealPacks() {
        let t = Date()
        let packs = EmblemPacks(graphicsFolder: Self.folder)
        let took = Date().timeIntervalSince(t)
        print("  팩 \(packs.packCount)개 · \(String(format: "%.2f", took))초")
        #expect(!packs.isEmpty)
        // 얼굴 팩이 0.6초였다. 78,522장짜리 폴더를 훑어도 그 언저리여야 한다.
        #expect(took < 8)

        // 실측으로 확인한 파일 하나 — `00 logos/Clubs/Normal/1000037_club.png`.
        let hit = packs.url(for: 1000037)
        print("  1000037 → \(hit?.lastPathComponent ?? "없음")")
        #expect(hit != nil)
    }
}

extension EmblemTests {
    @Test("small · @2x 는 팩이 아니라 크기 변종이다")
    func sizeVariantsAreNotPacks() throws {
        // 실측: `01 metallic…/clubs/small` 의 그림이 25×18 이고 `…/clubs/normal` 은 512×512다.
        // 폴더 이름 순으로만 정렬하면 small 이 normal 을 이겨 목록용 아이콘이 걸린다.
        let root = Self.make([
            ("pack/clubs/normal", nil, ["1000037.png", "1000038.png", "680.png"]),
            ("pack/clubs/small", nil, ["club_small_1000037.png", "club_small_680.png"]),
            ("pack/clubs/small/@2x", nil, ["club_small_1000037.png"]),
        ])
        let packs = EmblemPacks(graphicsFolder: root)
        let hit = try #require(packs.url(for: 1000037))
        #expect(hit.deletingLastPathComponent().lastPathComponent == "normal")
        #expect(packs.packCount == 1)
    }
}
