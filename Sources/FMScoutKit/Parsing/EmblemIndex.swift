import Foundation

/// FM 그래픽 폴더에서 구단 엠블럼을 찾아 준다.
///
/// ``PortraitPacks`` 와 형제지만 **팩의 생김새가 다르다.** 얼굴 팩은 거의 다 `config.xml`
/// 로 uid 와 파일을 잇는데, 엠블럼 팩은 config 없이 파일 이름만으로 되는 것이 흔하다 —
/// 실측한 폴더의 `00 logos/Clubs/Normal` 에는 config 가 없고 `1000037_club.png` 가
/// **78,522장** 들어 있다.
///
/// 그래서 두 가지를 읽는다:
/// 1. `config.xml` 이 `graphics/pictures/club/<uid>/…` 로 잇는 팩 — 접두사를 배운다
/// 2. config 가 없는 폴더 — **파일 이름에서 접두사와 접미사를 함께** 배운다
///
/// 어느 쪽이든 표를 통째로 담지 않는다. 78,522장을 uid→파일로 펴 두면 세이브마다 새로
/// 생기는 구단을 못 찾고, 메모리도 그만큼 든다. **규칙만 배우고 찾을 때 이름을 지어**
/// 있는지만 본다.
public struct EmblemPacks: Sendable {
    /// 한 팩의 이름 규칙 — `접두사 + uid + 접미사`.
    struct Rule: Sendable {
        let dir: URL
        let prefix: String
        let suffix: String
    }

    private let packs: [Rule]

    public var packCount: Int { packs.count }
    public var isEmpty: Bool { packs.isEmpty }

    /// 그림으로 볼 확장자. 이것 말고는 규칙을 배울 때도 찾을 때도 안 본다.
    static let extensions = ["png", "jpg", "jpeg"]

    /// 팩이 아니라 **같은 팩의 크기 변종**인 폴더.
    ///
    /// `small`은 FM 이 목록에 쓰는 아이콘이고 `@2x`는 레티나 짝이다. 폴더 이름 순으로만
    /// 정렬하면 `…/clubs/small`이 `…/clubs/normal`을 이겨서, 512×512 대신 **25×18**이
    /// 걸린다 — 얼굴 팩에서 뭉개졌던 목록용 아이콘과 치수까지 같다.
    static let variantFolders: Set<String> = ["small", "@2x"]

    /// **폴더가 없거나 못 읽어도 실패하지 않는다.** 팩이 외장 디스크에 있으면 안 붙어
    /// 있을 수 있고, 그때는 엠블럼이 없는 것으로 다루면 된다.
    public init(graphicsFolder: URL) {
        var found = [Rule]()
        let fm = FileManager.default

        func walk(_ dir: URL, depth: Int) {
            guard depth <= 5 else { return }
            // 크기 변종 폴더는 아예 안 들어간다. 안에 들어 있는 것은 같은 구단의 작은 그림뿐이다.
            if Self.variantFolders.contains(dir.lastPathComponent.lowercased()) { return }
            let cfg = dir.appendingPathComponent("config.xml")
            if fm.fileExists(atPath: cfg.path) {
                // config 가 있으면 그 팩은 config 가 말하는 대로다. 안쪽은 그림뿐이니 멈춘다.
                if let text = try? String(contentsOf: cfg, encoding: .utf8),
                   let prefix = Self.prefix(in: text) {
                    found.append(Rule(dir: dir, prefix: prefix, suffix: ""))
                }
                return
            }
            let kids = (try? fm.contentsOfDirectory(at: dir,
                                                    includingPropertiesForKeys: [.isDirectoryKey],
                                                    options: [.skipsHiddenFiles])) ?? []
            var hadChildDirectory = false
            for k in kids {
                if (try? k.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    hadChildDirectory = true
                    walk(k, depth: depth + 1)
                }
            }
            // 하위 폴더가 없는 잎이면 이름 규칙을 배워 본다. 폴더를 이미 훑었으므로
            // 파일 이름은 손에 있다 — 78,522개를 훑는 데 0.04초였다.
            if !hadChildDirectory, let rule = Self.rule(dir: dir, names: kids.map(\.lastPathComponent)) {
                found.append(rule)
            }
        }
        walk(graphicsFolder, depth: 0)

        // **FM 은 폴더 이름 순에서 뒤에 오는 팩을 먼저 쓴다.** 얼굴 팩과 같은 규칙이다.
        packs = found.sorted {
            $0.dir.path.localizedStandardCompare($1.dir.path) == .orderedDescending
        }
    }

    /// 이 구단의 엠블럼 파일. 없으면 `nil`.
    public func url(for clubUid: UInt32) -> URL? {
        let fm = FileManager.default
        for p in packs {
            for ext in Self.extensions {
                let f = p.dir.appendingPathComponent("\(p.prefix)\(clubUid)\(p.suffix).\(ext)")
                if fm.fileExists(atPath: f.path) { return f }
            }
        }
        return nil
    }

    // ── 규칙 배우기 ──────────────────────────────────────────────────────────

    /// `config.xml` 앞부분에서 이름 규칙을 배운다. **`club` 만 본다** — 같은 형식으로
    /// 선수 초상도 들어 있어서, 섞으면 선수 번호를 구단 번호로 읽어 엉뚱한 엠블럼이 붙는다.
    static func prefix(in xml: String, sample: Int = 40) -> String? {
        let pattern = #"from="([^"]+)"\s+to="graphics/pictures/club/(\d+)/"#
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

    /// config 가 없는 폴더의 파일 이름에서 규칙을 배운다.
    ///
    /// `1000037_club.png` → 접두사 없음 · uid `1000037` · 접미사 `_club`.
    ///
    /// **한 폴더 안에서 규칙이 갈리면 버린다.** 억지로 하나를 고르면 절반이 조용히 틀린
    /// 파일을 가리킨다 — 엠블럼은 틀려도 그림이 나오기 때문에 알아채기 어렵다.
    static func rule(dir: URL, names: [String], sample: Int = 40) -> Rule? {
        var seen = Set<Pair>()
        var n = 0
        for name in names.sorted() {
            let url = URL(fileURLWithPath: name)
            guard Self.extensions.contains(url.pathExtension.lowercased()) else { continue }
            guard let p = Self.split(url.deletingPathExtension().lastPathComponent) else { continue }
            seen.insert(p)
            n += 1
            if seen.count > 1 { return nil }     // 갈리는 순간 버린다
            if n >= sample { break }
        }
        guard n > 0, let only = seen.first else { return nil }
        return Rule(dir: dir, prefix: only.prefix, suffix: only.suffix)
    }

    private struct Pair: Hashable { let prefix: String; let suffix: String }

    /// 파일 이름(확장자 뺀 것)을 `접두사 + 숫자 + 접미사`로 가른다.
    ///
    /// 숫자가 **세 자리 이상**이어야 한다. FM 의 uid 는 그보다 짧지 않고, 두 자리까지
    /// 받아 주면 `1.png` 같은 파일이 규칙을 만든다.
    private static func split(_ stem: String) -> Pair? {
        guard let first = stem.firstIndex(where: \.isNumber) else { return nil }
        var end = first
        while end < stem.endIndex, stem[end].isNumber { end = stem.index(after: end) }
        guard stem.distance(from: first, to: end) >= 3 else { return nil }
        // 숫자가 여러 덩이면 어느 쪽이 uid 인지 알 수 없다.
        guard !stem[end...].contains(where: \.isNumber) else { return nil }
        return Pair(prefix: String(stem[..<first]), suffix: String(stem[end...]))
    }
}
