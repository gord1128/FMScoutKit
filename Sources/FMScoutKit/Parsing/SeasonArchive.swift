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

        var ledger = readLedger()
        defer { writeLedger(ledger) }

        for (season, ref) in newest {
            let target = directory.appendingPathComponent("\(season.key).json.z")
            if ledger.isDone(season.key, from: packed(ref.date),
                             fileExists: { FileManager.default.fileExists(atPath: target.path) }) {
                continue
            }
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
            // 한 명도 없으면 파일을 만들지 않는다 — 시즌 기록을 못 읽던 프로브로 뜬
            // 스냅샷이 그렇다. **그래도 해 봤다는 사실은 적어 둔다.** 예전에는 그냥 넘어갔고,
            // 그래서 그 시즌은 다시 읽을 때마다 25MB 스냅샷을 처음부터 다시 풀었다 —
            // 결과는 늘 0명이었고, 영원히 그랬다. 실측으로 시즌 하나에 8초씩이었다.
            guard !rows.isEmpty else {
                ledger.seasons[season.key] = .init(readOn: packed(ref.date), rows: 0)
                continue
            }

            let file = File(readOn: packed(ref.date), rows: rows)
            let data = try JSONEncoder().encode(file)
            let packedData = try (data as NSData).compressed(using: .zlib) as Data
            let temp = directory.appendingPathComponent(".\(season.key).partial")
            // 스냅샷 보관과 같은 순서다 — 새것을 다 만들어 놓고 마지막에 자리를 바꾼다.
            defer { try? FileManager.default.removeItem(at: temp) }
            try packedData.write(to: temp, options: .atomic)
            if FileManager.default.fileExists(atPath: target.path) {
                _ = try FileManager.default.replaceItemAt(target, withItemAt: temp)
            } else {
                try FileManager.default.moveItem(at: temp, to: target)
            }
            ledger.seasons[season.key] = .init(readOn: packed(ref.date), rows: rows.count)
        }
    }

    // ── 장부 ────────────────────────────────────────────────────────────────

    /// 어느 시즌을 어느 스냅샷에서 뽑아 봤는지.
    ///
    /// **큰 파일을 열지 않고 답하려고 있다.** 예전에는 「이미 만들었나」를 묻는 데 시즌
    /// 파일을 통째로 디코드했다 — 정수 하나를 견주자고 63,126줄을 세웠고, 실측 5초였다.
    /// 파일 머리를 엿보는 방법은 쓸 수 없다. `readOn` 이 22MB 문서의 **끝**에 실린다
    /// (확인함) — 그리고 그 자리는 `Codable` 이 정해 주는 것이라 기대면 안 된다.
    ///
    /// **한 명도 못 뽑은 시즌도 적는다.** 그 자체가 "해 봤고 없었다"는 답이고, 더 새 스냅샷이
    /// 생기면 `readOn` 이 달라져 저절로 다시 해 본다.
    private struct Ledger: Codable {
        struct Entry: Codable {
            let readOn: UInt32
            /// 뽑아낸 줄 수. 0이면 파일을 안 만들었다는 뜻이라 파일이 없는 것이 정상이다.
            let rows: Int
        }
        var seasons: [String: Entry] = [:]

        /// 이 시즌을 이 스냅샷으로 이미 해 봤는가.
        ///
        /// 줄이 있었다는데 파일이 없으면 **안 한 것으로 본다** — 사람이 지웠거나 옮겼을 때
        /// 장부만 믿으면 그 시즌이 영영 돌아오지 않는다.
        func isDone(_ key: String, from readOn: UInt32, fileExists: () -> Bool) -> Bool {
            guard let e = seasons[key], e.readOn == readOn else { return false }
            return e.rows == 0 || fileExists()
        }
    }

    private var ledgerURL: URL { directory.appendingPathComponent("index.json") }

    /// 못 읽으면 빈 장부다 — 전부 다시 해 본다. 느릴 뿐 틀리지 않는다.
    private func readLedger() -> Ledger {
        guard let data = try? Data(contentsOf: ledgerURL),
              let l = try? JSONDecoder().decode(Ledger.self, from: data) else { return Ledger() }
        return l
    }

    private func writeLedger(_ l: Ledger) {
        guard let data = try? JSONEncoder().encode(l) else { return }
        try? data.write(to: ledgerURL, options: .atomic)
    }

    // ── 읽기 ────────────────────────────────────────────────────────────────

    /// 이 선수의 시즌들. **최근이 위**다.
    public func history(of uid: Player.ID) -> [Line] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        var out: [Line] = []
        for name in names where name.hasSuffix(".json.z") {
            let key = name.replacingOccurrences(of: ".json.z", with: "")
            guard let year = Int(key.split(separator: "-").first ?? ""),
                  let (row, packedDate) = pluck(uid, from: directory.appendingPathComponent(name)),
                  let stats = SeasonStats(summary: row.ss, detail: row.sb),
                  let readOn = FMDate(packed: packedDate)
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

    /// 시즌 파일에서 **이 선수의 줄 하나만** 꺼낸다.
    ///
    /// `Codable` 로 통째로 디코드하면 63,126개의 `Row` 를 다 세운다 — 실측 4.2초다. 그중
    /// 우리가 쓰는 것은 하나다. `JSONSerialization` 은 같은 파일을 1.0초에 훑고, 나머지
    /// 줄은 `Row` 로 세우지 않고 지나간다.
    ///
    /// (`DumpLoader` 는 반대로 `Codable` 을 지킨다. 그쪽은 필드가 예순 개짜리 스키마라
    /// 뜻을 적어 둘 곳이 두 벌이 되면 프로브가 필드를 늘릴 때 조용히 어긋난다. 여기서
    /// 꺼내는 것은 이름 다섯 개뿐이고, 그마저 `Row` 가 여전히 단일 출처다.)
    private func pluck(_ uid: Player.ID, from url: URL) -> (row: Row, readOn: UInt32)? {
        guard let raw = try? Data(contentsOf: url),
              let json = try? (raw as NSData).decompressed(using: .zlib) as Data,
              let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let readOn = root["readOn"] as? UInt32,
              let rows = root["rows"] as? [String: Any],
              let one = rows[String(uid)] as? [String: Any],
              let ss = one["ss"] as? [Int]
        else { return nil }
        return (Row(ss: ss,
                    sb: one["sb"] as? [Int],
                    sv: one["sv"] as? [[Int]],
                    club: one["club"] as? String,
                    lg: one["lg"] as? String),
                readOn)
    }
}
