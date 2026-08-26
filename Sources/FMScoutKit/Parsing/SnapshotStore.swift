import Foundation
import OSLog

/// Keeps every read of the save, one per in-game day, so the past can be compared with the present.
///
/// **This exists because the past cannot be re-read.** FMProbe writes to a single file and
/// overwrites it, so until now every dump destroyed the one before it. Growth tracking, the intake
/// radar and transfer detection all need two points in time, and no amount of later work recovers a
/// day the user already played through. Archiving is therefore cheap, automatic and lossless: the
/// whole dump is kept, gzipped, rather than a reduced form someone would later wish had one more
/// field. 41 MB compresses to about 10.
///
/// Snapshots are keyed by the **in-game** date, not the wall clock. Two reads on the same in-game
/// day are the same squad and only one is kept; a read after the user plays a month forward is a
/// new point even if it happens minutes later.
public struct SnapshotStore: Sendable {
    public let directory: URL

    public init(directory: URL? = nil) {
        self.directory = directory ?? SnapshotStore.defaultDirectory
    }

    public static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("FMScoutKit/snapshots", isDirectory: true)
    }

    /// One archived read.
    public struct Ref: Sendable, Hashable, Comparable {
        public let date: FMDate
        public let url: URL
        public let byteCount: Int
        /// When it was archived, in real time — for "you last read this 4 days ago".
        public let capturedAt: Date

        public static func < (a: Ref, b: Ref) -> Bool { a.date < b.date }
    }

    public enum ArchiveResult: Sendable {
        /// Written for the first time.
        case archived(Ref)
        /// The same in-game day was already held; the newer read took its place.
        case replaced(Ref)
        /// The stored snapshot stood because the new dump carries less than it does.
        case alreadyHave(Ref)
        /// The dump carries no in-game date (FMProbe before 1.9), so there is nothing to key on.
        case undatable

        public var ref: Ref? {
            switch self {
            case .archived(let r), .replaced(let r), .alreadyHave(let r): r
            case .undatable: nil
            }
        }
    }

    // ── writing ─────────────────────────────────────────────────────────────

    /// Copy a dump into the store, keyed by its in-game date.
    ///
    /// One snapshot per in-game day, and **the newest read of that day wins.** A day is not one
    /// moment — sign someone at noon and the squad you read in the evening is a different squad.
    /// Keeping the first read of the day meant a fresh read changed nothing on screen: the store
    /// declined it and then handed back the stale copy it already had.
    ///
    /// The one thing that still refuses to be overwritten is a dump that carries *less* than what
    /// is stored (see `carriesLess`). Losing a good snapshot to a degraded read is not a refresh.
    @discardableResult
    public func archive(dumpAt url: URL = DumpLoader.defaultURL) throws -> ArchiveResult {
        let raw = try Data(contentsOf: url)
        guard let date = try SnapshotStore.inGameDate(ofDumpData: raw) else {
            Log.snapshot.error("인게임 날짜를 못 찾아 보관 못 함 — 덤프 \(raw.count, privacy: .public)바이트")
            return .undatable
        }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let target = fileURL(for: date)
        let existing = ref(at: target)
        if let existing, carriesLess(raw, than: target) {
            return .alreadyHave(existing)
        }

        // **보관된 날짜를 먼저 지우지 않는다.** 예전에는 지우고 나서 압축했는데, 그 사이에
        // 압축이나 쓰기가 실패하면(디스크가 찼을 때가 그렇다) 지나간 인게임 날짜가 통째로
        // 사라졌다 — 이 저장소가 존재하는 이유가 그 날짜는 다시 읽을 수 없다는 것이다.
        // 새것을 옆에 다 만들어 놓고 마지막에 자리를 바꾼다. 그 전에 실패하면 옛것이 그대로다.
        let packed = try (raw as NSData).compressed(using: .zlib) as Data
        let temp = directory.appendingPathComponent(".\(key(for: date)).partial")
        // 실패해서 나가는 길에도 반쯤 쓴 임시 파일을 남기지 않는다.
        defer { try? FileManager.default.removeItem(at: temp) }
        try packed.write(to: temp, options: .atomic)
        // `existing` 이 아니라 **파일이 실제로 있는지**로 가른다 — 자리에 파일은 있는데
        // 이름이나 속성을 못 읽어 `ref(at:)` 가 nil 을 낸 경우에도 옛것을 밟지 않는다.
        if FileManager.default.fileExists(atPath: target.path) {
            // 자리 바꾸기는 원자적이다. 실패하면 옛 스냅샷이 자리에 그대로 남는다.
            _ = try FileManager.default.replaceItemAt(target, withItemAt: temp)
        } else {
            try FileManager.default.moveItem(at: temp, to: target)
        }

        guard let written = ref(at: target) else {
            throw CocoaError(.fileWriteUnknown)
        }
        Log.snapshot.info("""
            보관함 — \(existing == nil ? "새로" : "갈아끼움", privacy: .public) \
            \(self.key(for: date), privacy: .public) · \(written.byteCount / 1_000_000, privacy: .public)MB
            """)
        return existing == nil ? .archived(written) : .replaced(written)
    }

    // ── reading ─────────────────────────────────────────────────────────────

    /// Every snapshot held, oldest first.
    public func all() -> [Ref] {
        let names = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles])) ?? []
        return names.compactMap(ref(at:)).sorted()
    }

    public var latest: Ref? { all().last }
    public var earliest: Ref? { all().first }

    public func load(_ ref: Ref) throws -> Snapshot {
        let packed = try Data(contentsOf: ref.url)
        let raw = try (packed as NSData).decompressed(using: .zlib) as Data
        return try DumpLoader.load(data: raw)
    }

    /// Total bytes held, so the caller can tell the user when pruning is worth it.
    public var byteCount: Int { all().reduce(0) { $0 + $1.byteCount } }

    public func remove(_ ref: Ref) throws {
        try FileManager.default.removeItem(at: ref.url)
    }

    // ── internals ───────────────────────────────────────────────────────────

    private func key(for date: FMDate) -> String {
        String(format: "%04d-%03d", date.year, date.dayOfYear)
    }

    private func fileURL(for date: FMDate) -> URL {
        directory.appendingPathComponent("\(key(for: date)).json.z")
    }

    private func ref(at url: URL) -> Ref? {
        guard url.pathExtension == "z",
              let date = SnapshotStore.date(fromKey: url.deletingPathExtension()
                  .deletingPathExtension().lastPathComponent),
              let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        else { return nil }
        return Ref(date: date, url: url, byteCount: values.fileSize ?? 0,
                   capturedAt: values.contentModificationDate ?? .distantPast)
    }

    static func date(fromKey key: String) -> FMDate? {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let y = Int(parts[0]), let d = Int(parts[1]),
              let packed = UInt32(exactly: y << 16 | d) else { return nil }
        return FMDate(packed: packed)
    }

    /// Whether a fresh dump of a date already held is worth keeping instead of the stored one.
    ///
    /// A date is archived because it cannot be read again once the save moves on, so the stored
    /// copy normally wins and re-dumping the same day changes nothing. The exception is a probe
    /// that has learnt to read something new: re-dumping 12 July after the budgets became readable
    /// should leave the archive better than it was, not silently keep the older, thinner copy.
    /// Upgrades only ever add — a dump missing what the archive has is never written over it.
    /// Whether a new dump holds less than the one already stored for that day.
    ///
    /// Only the club's money is checked, because that is the part a read actually loses: an older
    /// FMProbe, or one that could not reach the finance block, still produces a complete-looking
    /// squad with the money missing. A newer read is normally better and takes the slot; this is
    /// the one case where "newer" is not "better".
    private func carriesLess(_ raw: Data, than target: URL) -> Bool {
        guard let stored = try? Data(contentsOf: target),
              let old = try? (stored as NSData).decompressed(using: .zlib) as Data
        else { return false }
        return SnapshotStore.hasFinances(inDumpData: old)
            && !SnapshotStore.hasFinances(inDumpData: raw)
    }

    /// 덤프의 `my` 블록만. 선수 목록이 시작되기 전까지다.
    ///
    /// **창을 바이트 수로 못 박지 않는다.** 예전에는 앞 4096바이트였다. 지금 이 블록은
    /// 390바이트라 열 배 여유가 있지만, 프로브가 필드를 늘릴 때마다 자라 왔다(처음엔 다섯
    /// 개, 지금은 열다섯 개). 넘는 날 이 함수는 조용히 `nil` 을 내고, 그 뜻은 **그 인게임
    /// 날짜가 보관되지 않는다**는 것이다 — 다시 읽을 수 없는 날이 그렇게 사라진다.
    /// 그래서 앞쪽에서 못 찾으면 전체를 한 번 더 훑는다. 흔한 길이 아니라 값도 그때만 든다.
    ///
    /// **자르는 자리가 한글 한가운데일 수 있다.** UTF-8이 실패하면 Latin-1로 읽는다 —
    /// 어떤 바이트든 받아 주고, 우리가 찾는 것(ASCII 열쇠와 숫자)은 그대로 남는다.
    ///
    /// 경계표는 `"players":` 다. 콜론까지 넣는 이유는 **값이 아니라 열쇠만 맞히기** 위해서다 —
    /// 콜론이 없으면 `"club":"players"` 같은 값에도 걸려 `my` 가 앞에서 잘린다.
    static func header(ofDumpData data: Data) -> String {
        func text(_ d: Data) -> String {
            String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) ?? ""
        }
        let marker = Data("\"players\":".utf8)
        let window = Data(data.prefix(8192))
        if let r = window.range(of: marker) { return text(window.prefix(upTo: r.lowerBound)) }
        guard let r = data.range(of: marker) else { return text(window) }
        return text(Data(data.prefix(upTo: r.lowerBound)))
    }

    /// Whether a dump's `my` block carries the club's money. Peeks the head rather than decoding.
    static func hasFinances(inDumpData data: Data) -> Bool {
        header(ofDumpData: data).contains("\"transferBudget\":")
    }

    /// Pull just the in-game date out of a dump without decoding sixty-eight thousand players.
    ///
    /// 날짜는 `my` 안에 있으므로 문서를 통째로 파싱할 이유가 없다 — 그러면 켤 때마다 몇 초다.
    /// **`my` 안에서만 찾는다.** 선수 줄까지 훑으면 언젠가 선수의 어떤 칸이 `date` 라는
    /// 이름을 얻는 날 엉뚱한 숫자를 인게임 날짜로 읽게 된다.
    static func inGameDate(ofDumpData data: Data) throws -> FMDate? {
        let head = header(ofDumpData: data)
        guard let range = head.range(of: "\"date\":") else { return nil }
        let digits = head[range.upperBound...].prefix(while: { $0.isNumber || $0 == " " })
            .trimmingCharacters(in: .whitespaces)
        guard let packed = UInt32(digits) else { return nil }
        return FMDate(packed: packed)
    }
}
