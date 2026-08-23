import Testing
import Foundation
@testable import FMScoutKit

/// 선수 사진 찾기. **팩의 이름 규칙만 배우고, 파일은 uid 로 지어 찾는다** —
/// 매핑을 다 담으면 이 기계에서 116만 건에 30초가 걸리고, 그렇게 만든 표는
/// 뉴젠이 생길 때마다 구식이 된다.
@Suite("선수 사진")
struct PortraitTests {

    private static func pack(_ files: [String], config: String) -> URL {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("faces-\(UUID().uuidString)")
        let sub = dir.appendingPathComponent("pack")
        try? FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try? config.write(to: sub.appendingPathComponent("config.xml"),
                          atomically: true, encoding: .utf8)
        for f in files {
            FileManager.default.createFile(atPath: sub.appendingPathComponent(f).path,
                                           contents: Data([0x89, 0x50]))
        }
        return dir
    }

    private static let plain = """
    <record><list id="maps">
    <record from="1009726" to="graphics/pictures/person/1009726/portrait" />
    </list></record>
    """
    private static let prefixed = """
    <record><list id="maps">
    <record from="face_1000042" to="graphics/pictures/person/1000042/portrait"/>
    <record from="face_1000043" to="graphics/pictures/person/1000043/portrait"/>
    </list></record>
    """

    @Test("접두사 없는 팩을 읽는다")
    func plainPack() {
        let root = Self.pack(["1009726.png"], config: Self.plain)
        #expect(PortraitPacks(graphicsFolder: root).url(for: 1009726)?.lastPathComponent
                == "1009726.png")
    }

    @Test("접두사가 붙은 팩도 읽는다")
    func prefixedPack() {
        let root = Self.pack(["face_1000042.png"], config: Self.prefixed)
        #expect(PortraitPacks(graphicsFolder: root).url(for: 1000042)?.lastPathComponent
                == "face_1000042.png")
    }

    /// **이 기능의 핵심이다.** 세이브가 진행되면 뉴젠이 계속 생긴다. 매핑 표를 캐시해
    /// 두는 방식이면 이 선수는 표에 없어서 못 찾는다.
    @Test("config 에 없는 새 선수도 파일만 있으면 찾는다")
    func findsNewgensNotInTheConfig() {
        let root = Self.pack(["face_1000042.png", "face_2000999888.png"], config: Self.prefixed)
        let packs = PortraitPacks(graphicsFolder: root)
        #expect(packs.url(for: 2_000_999_888)?.lastPathComponent == "face_2000999888.png")
    }

    @Test("파일이 없으면 없다고 답한다")
    func missingFileIsNil() {
        #expect(PortraitPacks(graphicsFolder: Self.pack([], config: Self.prefixed))
                    .url(for: 1000042) == nil)
    }

    @Test("클럽 엠블럼은 초상과 섞지 않는다")
    func ignoresClubMappings() {
        let root = Self.pack(["club_small_1000.png"], config: """
        <record><list id="maps">
        <record from="club_small_1000" to="graphics/pictures/club/1000/icon"/>
        </list></record>
        """)
        #expect(PortraitPacks(graphicsFolder: root).isEmpty)
    }

    /// 한 팩 안에서 접두사가 갈리면 규칙이 아니다. 억지로 하나를 고르면 절반이
    /// 조용히 틀린 파일을 가리킨다.
    @Test("규칙이 일정하지 않은 팩은 버린다")
    func refusesInconsistentPacks() {
        let xml = """
        <record><list id="maps">
        <record from="a_1" to="graphics/pictures/person/1/portrait"/>
        <record from="b_2" to="graphics/pictures/person/2/portrait"/>
        </list></record>
        """
        #expect(PortraitPacks.prefix(in: xml) == nil)
    }

    @Test("폴더가 없으면 조용히 비어 있다")
    func missingFolderIsEmpty() {
        // 팩이 외장 디스크에 있어 안 붙어 있을 수 있다. 그때 실패가 아니라 사진이
        // 없는 것으로 다뤄야 한다 — 화면은 이름 첫 글자로 대신 그린다.
        let packs = PortraitPacks(graphicsFolder: URL(fileURLWithPath: "/nope/nothing"))
        #expect(packs.isEmpty)
        #expect(packs.url(for: 1) == nil)
    }
}

/// 이 기계의 진짜 46GB 팩으로 잰다.
@Suite("선수 사진 — 실제 팩")
struct PortraitLiveTests {
    static let folder = URL(fileURLWithPath: "/Volumes/Hyeon/FM26/graphics")

    @Test("팩을 배우는 시간과 찾는 시간")
    func realPack() throws {
        guard FileManager.default.fileExists(atPath: Self.folder.path) else { return }
        let t0 = Date()
        let packs = PortraitPacks(graphicsFolder: Self.folder)
        let learn = Date().timeIntervalSince(t0)
        print("  팩 \(packs.packCount)개 배우는 데 \(String(format: "%.1f", learn))초")

        let dump = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/FMScoutKit/probe/fmdump.json")
        guard let snap = try? DumpLoader.load(from: dump) else { return }
        let sample = Array(snap.players.prefix(2000))
        let t1 = Date()
        let hit = sample.filter { packs.url(for: $0.id) != nil }.count
        let look = Date().timeIntervalSince(t1)
        print("  \(sample.count)명 찾는 데 \(String(format: "%.2f", look))초 · 사진 있음 \(hit)명")
        for p in snap.squad.prefix(3) {
            print("   \(p.displayName) → \(packs.url(for: p.id)?.lastPathComponent ?? "없음")")
        }
        #expect(learn < 20)
    }
}

/// FM 은 폴더 이름 순에서 **뒤에 오는** 팩을 먼저 쓴다. 팩 앞에 숫자를 붙이는 관습이
/// 그래서 있다. 순서를 안 맞추면 게임과 다른 그림이 나온다 — 실제로 목록용 아이콘
/// 팩(25×18)이 먼저 걸려 76pt 로 늘어나 뭉개진 적이 있다.
@Suite("선수 사진 — 팩 우선순위")
struct PortraitPrecedenceTests {

    @Test("이름이 뒤인 팩이 이긴다")
    func laterFolderWins() {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("prec-\(UUID().uuidString)")
        let fm = FileManager.default
        for (folder, prefix) in [("00aces", "face_"), ("01GUNZO", "")] {
            let d = root.appendingPathComponent(folder)
            try? fm.createDirectory(at: d, withIntermediateDirectories: true)
            try? """
            <record><list id="maps">
            <record from="\(prefix)29232937" to="graphics/pictures/person/29232937/portrait"/>
            </list></record>
            """.write(to: d.appendingPathComponent("config.xml"), atomically: true, encoding: .utf8)
            fm.createFile(atPath: d.appendingPathComponent("\(prefix)29232937.png").path,
                          contents: Data([0x89, 0x50]))
        }
        let url = PortraitPacks(graphicsFolder: root).url(for: 29232937)
        #expect(url?.deletingLastPathComponent().lastPathComponent == "01GUNZO")
    }
}
