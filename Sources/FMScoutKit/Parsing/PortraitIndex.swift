import Foundation

/// FM 그래픽 폴더에서 선수 사진을 찾아 준다.
///
/// FM 은 팩마다 `config.xml` 로 uid 와 파일 이름을 잇는다:
/// ```xml
/// <record from="face_1000042" to="graphics/pictures/person/1000042/portrait"/>
/// ```
///
/// **매핑을 다 담지 않는다. 팩의 이름 규칙만 배운다.**
///
/// 이 기계의 팩에는 초상 매핑이 116만 건 있고, 전부 읽어 uid→파일 표를 만들면 30초가
/// 걸린다(외장 디스크라 더 느리다). 그런데 팩마다 이름이 `접두사 + uid` 한 규칙으로
/// 붙는다 — 실측으로 `iconface_` · `face_` · 접두사 없음 셋이었고 99~100% 가 그 규칙을
/// 따랐다. 그래서 앞부분 몇 줄만 읽어 접두사를 배우고, 찾을 때 파일 이름을 지어
/// 있는지만 본다.
///
/// **이 방식이라야 새 선수가 된다.** 세이브가 진행되면 뉴젠이 계속 생긴다. 표를 캐시해
/// 두면 캐시에 없는 uid 를 만날 때마다 다시 30초를 써야 하는데, 규칙으로 찾으면 그런
/// 일이 아예 없다.
public struct PortraitPacks: Sendable {
    /// (팩 폴더, 파일 이름 접두사)
    private let packs: [(dir: URL, prefix: String)]

    public var packCount: Int { packs.count }
    public var isEmpty: Bool { packs.isEmpty }

    /// **폴더가 없거나 못 읽어도 실패하지 않는다.** 팩이 외장 디스크에 있으면 안 붙어
    /// 있을 수 있고, 그때는 사진이 없는 것으로 다루면 된다 — 화면은 이름 첫 글자로
    /// 대신 그린다. 여기서 오류를 내면 팩이 없는 사람은 앱을 못 쓴다.
    public init(graphicsFolder: URL) {
        var found = [(dir: URL, prefix: String)]()
        let fm = FileManager.default

        // **팩 폴더 안으로는 들어가지 않는다.** 그냥 훑으면 46GB 트리를 전부 걸어야 하고,
        // 얼굴 팩 하나에 파일이 54만 개라 26초가 걸렸다. 팩은 중첩되지 않으므로
        // `config.xml` 을 찾은 폴더에서 멈추면 그 큰 폴더들을 아예 안 열게 된다.
        func walk(_ dir: URL, depth: Int) {
            guard depth <= 5 else { return }
            let cfg = dir.appendingPathComponent("config.xml")
            if fm.fileExists(atPath: cfg.path) {
                if let text = try? String(contentsOf: cfg, encoding: .utf8),
                   let prefix = Self.prefix(in: text) {
                    found.append((dir, prefix))
                }
                return                      // 여기서 멈춘다 — 안쪽은 그림 파일뿐이다
            }
            let kids = (try? fm.contentsOfDirectory(at: dir,
                                                    includingPropertiesForKeys: [.isDirectoryKey],
                                                    options: [.skipsHiddenFiles])) ?? []
            for k in kids where (try? k.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                walk(k, depth: depth + 1)
            }
        }
        walk(graphicsFolder, depth: 0)

        // **FM 은 폴더 이름 순에서 뒤에 오는 팩을 먼저 쓴다.** 사람들이 팩 앞에 숫자를
        // 붙이는 이유가 이것이다 — `02need` 가 `00aces` 를 덮어쓴다.
        //
        // 순서를 안 맞추면 그림이 나오긴 해도 게임과 다른 그림이 나온다. 실제로
        // 벨링엄은 세 팩에 다 있는데 `00iconfaces` 것은 **25×18** 짜리 목록용 아이콘이라,
        // 먼저 걸리면 76pt 로 늘어나 뭉개진다. 게임이 쓰는 `01GUNZO` 것은 350×350 이다.
        packs = found.sorted {
            $0.dir.path.localizedStandardCompare($1.dir.path) == .orderedDescending
        }
    }

    /// 이 선수의 사진 파일. 없으면 `nil`.
    ///
    /// 팩 수만큼 파일 존재만 확인한다 — 이 기계에서 넷이라 사실상 즉시다.
    public func url(for uid: UInt32) -> URL? {
        let fm = FileManager.default
        for (dir, prefix) in packs {
            for ext in ["png", "jpg", "jpeg"] {
                let f = dir.appendingPathComponent("\(prefix)\(uid).\(ext)")
                if fm.fileExists(atPath: f.path) { return f }
            }
        }
        return nil
    }

    /// `config.xml` 앞부분에서 이름 규칙을 배운다.
    ///
    /// **`person` 만 본다.** 같은 형식으로 클럽 엠블럼도 들어 있어서
    /// (`to="graphics/pictures/club/1000/icon"`), 섞으면 구단 번호를 선수 번호로 읽어
    /// 엉뚱한 사람 얼굴이 붙는다.
    ///
    /// 몇 줄만 보고 정한다. 다만 **한 팩 안에서 접두사가 갈리면 규칙이 아니므로 버린다** —
    /// 억지로 하나를 고르면 절반이 조용히 틀린 파일을 가리킨다.
    static func prefix(in xml: String, sample: Int = 40) -> String? {
        let pattern = #"from="([^"]+)"\s+to="graphics/pictures/person/(\d+)/"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = xml as NSString
        var seen = Set<String>()
        var n = 0
        re.enumerateMatches(in: xml, range: NSRange(location: 0, length: ns.length)) { m, _, stop in
            guard let m else { return }
            let name = ns.substring(with: m.range(at: 1))
            let uid = ns.substring(with: m.range(at: 2))
            guard name.hasSuffix(uid) else { return }
            seen.insert(String(name.dropLast(uid.count)))
            n += 1
            if n >= sample { stop.pointee = true }
        }
        return seen.count == 1 ? seen.first : nil
    }
}
