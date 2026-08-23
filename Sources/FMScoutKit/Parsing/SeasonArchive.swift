import Foundation

/// 지나간 시즌의 기록을 우리가 붙잡아 둔다.
///
/// **게임은 시즌이 끝나면 상세를 안 남긴다.** 커리어 화면에 남는 것은 출장·득점·도움·평점뿐이고,
/// xG·패스 성공률·압박·스프린트는 새 시즌이 시작되면 화면에서 사라진다. 지난 시즌을 담고
/// 있을 법한 자리가 메모리에 하나 있지만(`+0x50`) 게임 화면과 대 봤을 때 세 선수 모두
/// 어긋나서 쓰지 않기로 했다 — 자세한 것은 FMProbe 의 `OFFSETS-mac.md`.
///
/// 그래서 남은 길은 **우리가 이미 하고 있던 일**이다. ``SnapshotStore``가 인게임 날짜마다
/// 덤프를 통째로 보관하므로, **한 시즌의 마지막 스냅샷이 곧 그 시즌의 최종 기록**이다.
/// 새로 읽을 것이 없고, 시즌으로 묶기만 하면 된다.
///
/// 대신 **우리가 보지 않은 시즌은 없다.** 세이브를 시작하기 전이나 프로브가 시즌 기록을
/// 읽기 전(1.31 이전)의 시즌은 아무리 뒤져도 나오지 않는다. 그 줄은 만들지 않는다 —
/// 빈 줄을 그리면 "그 시즌에 못 뛰었다"로 읽힌다.
public struct SeasonArchive: Sendable {
    public let store: SnapshotStore
    public let directory: URL

    public init(store: SnapshotStore = SnapshotStore(), directory: URL? = nil) {
        self.store = store
        self.directory = directory ?? SeasonArchive.defaultDirectory
    }

    public static var defaultDirectory: URL {
        SnapshotStore.defaultDirectory
            .deletingLastPathComponent()
            .appendingPathComponent("seasons", isDirectory: true)
    }

    // ── 시즌 ────────────────────────────────────────────────────────────────

    /// 한 시즌. 유럽식으로 **해를 걸친다.**
    public struct Season: Sendable, Hashable, Comparable {
        /// 시작하는 해. 2027/28 이면 2027.
        public let startYear: Int
        public var label: String { "\(startYear)/\(String(format: "%02d", (startYear + 1) % 100))" }
        /// 파일 이름에 쓰는 형태 — 라벨의 `/`는 경로 구분자다.
        var key: String { "\(startYear)-\(String(format: "%02d", (startYear + 1) % 100))" }
        public static func < (a: Season, b: Season) -> Bool { a.startYear < b.startYear }
    }

    /// 이 날짜가 속한 시즌.
    ///
    /// 경계는 **7월 1일**이다. 6월 30일과 7월 1일은 다른 시즌이고, 이걸 틀리면 시즌
    /// 마지막 경기와 다음 시즌 프리시즌이 한 줄에 섞인다.
    ///
    /// 달력 시즌으로 도는 리그(브라질·일본·미국)의 선수는 시즌 하나가 두 줄로 갈린다.
    /// 리그마다 경계를 달리 잡으려면 그 리그의 시즌 시작일을 알아야 하는데 덤프에 없다.
    /// 잘못 묶는 것보다 **읽은 날짜를 그대로 보여 주는 쪽**이 덜 틀리므로, 줄에는 언제
    /// 읽은 기록인지도 함께 적는다.
    public static func season(of date: FMDate) -> Season {
        Season(startYear: date.dayOfYear >= 182 ? date.year : date.year - 1)
    }

    /// 한 선수의 한 시즌.
    public struct Line: Sendable {
        public let season: Season
        public let stats: SeasonStats
        /// 대회별 기록. 이번 시즌과 같은 표를 그리라고 함께 담아 둔다.
        public let byCompetition: [CompetitionKind: SeasonStats]
        /// 그때 어느 구단이었는가.
        public let club: String?
        public let league: String?
        /// 이 기록을 읽은 인게임 날짜. 시즌이 끝나기 전에 마지막으로 읽었다면
        /// 이 날짜가 시즌 마지막 날이 아니고, 그러면 기록도 시즌 전체가 아니다.
        public let readOn: FMDate
    }

    // ── 만들기 ──────────────────────────────────────────────────────────────

    /// 보관된 스냅샷을 시즌으로 묶는다. 이미 같은 스냅샷으로 만들어 둔 시즌은 건너뛴다.
    ///
    /// 스냅샷 하나가 20MB가 넘고 푸는 데 몇 초가 걸린다. 화면을 열 때마다 다시 풀 수는
    /// 없으므로 시즌마다 **필요한 것만 뽑아** 따로 적어 둔다.
    public func rebuild() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var newest: [Season: SnapshotStore.Ref] = [:]
        for ref in store.all() {
            let s = SeasonArchive.season(of: ref.date)
            if let held = newest[s], held.date >= ref.date { continue }
            newest[s] = ref
        }

        for (season, ref) in newest {
            let target = directory.appendingPathComponent("\(season.key).json.z")
            if let held = try? readFile(target), held.readOn == packed(ref.date) { continue }
            guard let snapshot = try? store.load(ref) else { continue }

            var rows: [String: Row] = [:]
            for p in snapshot.players {
                guard let s = p.season(in: .club), s.appearances > 0 else { continue }
                let sv = p.seasonByCompetition.compactMap { kind, stats -> [Int]? in
                    kind == .club ? nil : [kind.rawValue] + stats.summaryValues
                }
                rows[String(p.id)] = Row(ss: s.summaryValues, sb: s.detail,
                                         sv: sv.isEmpty ? nil : sv,
                                         club: p.club, lg: p.league)
            }
            // 한 명도 없으면 파일을 만들지 않는다. 시즌 기록을 못 읽던 프로브로 뜬
            // 스냅샷이 그렇고, 빈 파일을 남기면 다음 실행이 그것을 "이미 만들었다"고 본다.
            guard !rows.isEmpty else { continue }

            let file = File(readOn: packed(ref.date), rows: rows)
            let data = try JSONEncoder().encode(file)
            let packedData = try (data as NSData).compressed(using: .zlib) as Data
            let temp = directory.appendingPathComponent(".\(season.key).partial")
            try packedData.write(to: temp, options: .atomic)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: temp, to: target)
        }
    }

    // ── 읽기 ────────────────────────────────────────────────────────────────

    /// 이 선수의 시즌들. **최근이 위**다.
    public func history(of uid: Player.ID) -> [Line] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        var out: [Line] = []
        for name in names where name.hasSuffix(".json.z") {
            let key = name.replacingOccurrences(of: ".json.z", with: "")
            guard let year = Int(key.split(separator: "-").first ?? ""),
                  let file = try? readFile(directory.appendingPathComponent(name)),
                  let row = file.rows[String(uid)],
                  let stats = SeasonStats(summary: row.ss, detail: row.sb),
                  let readOn = FMDate(packed: file.readOn)
            else { continue }
            var byComp: [CompetitionKind: SeasonStats] = [.club: stats]
            for r in row.sv ?? [] {
                guard let f = r.first, let kind = CompetitionKind(rawValue: f),
                      let s = SeasonStats(summary: Array(r.dropFirst()), detail: nil)
                else { continue }
                byComp[kind] = s
            }
            out.append(Line(season: Season(startYear: year), stats: stats,
                            byCompetition: byComp,
                            club: row.club, league: row.lg, readOn: readOn))
        }
        return out.sorted { $0.season > $1.season }
    }

    /// 보관된 시즌 목록 — 설정 화면에서 "무엇을 갖고 있는가"를 보여 줄 때 쓴다.
    public func seasons() -> [Season] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.compactMap { name in
            guard name.hasSuffix(".json.z"),
                  let year = Int(name.split(separator: "-").first ?? "") else { return nil }
            return Season(startYear: year)
        }.sorted(by: >)
    }

    // ── 파일 ────────────────────────────────────────────────────────────────

    private struct Row: Codable {
        let ss: [Int]
        let sb: [Int]?
        /// 대회별 요약 — `[칸 번호, 요약 14칸]`. 지난 시즌도 이번 시즌과 같은 표를
        /// 그릴 수 있어야 한다. 없으면 대회별 줄만 안 나오고 나머지는 그대로 나온다.
        let sv: [[Int]]?
        let club: String?
        let lg: String?
    }

    private struct File: Codable {
        let readOn: UInt32
        let rows: [String: Row]
    }

    private func packed(_ d: FMDate) -> UInt32 { UInt32(d.year << 16 | d.dayOfYear) }

    private func readFile(_ url: URL) throws -> File {
        let raw = try Data(contentsOf: url)
        let json = try (raw as NSData).decompressed(using: .zlib) as Data
        return try JSONDecoder().decode(File.self, from: json)
    }
}
