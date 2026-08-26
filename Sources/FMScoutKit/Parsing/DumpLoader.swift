import Foundation
import OSLog

/// Who the user is managing. FMProbe resolves this from the human-manager class in
/// `staff_list` rather than the save filename, which the user is free to rename.
public struct ManagedTeam: Sendable, Hashable {
    public let manager: String
    public let club: String
    public let league: String
    public let teamID: UInt32

    /// What the club has, in pounds — the game keeps every amount in pounds whatever currency it
    /// displays, so these sit in the same unit as wages and guide values and can be compared with
    /// them directly. Zero when the dump predates FMProbe 1.28, which is why nothing here may
    /// assume a budget was read: a club with no money and a club we could not read look alike.
    public let balance: Int
    public let transferBudget: Int
    /// Per week, like every wage in the game.
    public let wageBudget: Int

    /// 구단의 시설과 관중. FMProbe 1.32 이전 덤프에는 없다 — **`nil`을 0으로 바꾸지 말 것.**
    /// 시설 0인 구단과 못 읽은 덤프가 같은 얼굴이 된다.
    public let facilities: ClubFacilities?

    /// Whether the club's finances were read at all. Old dumps carry none.
    public var hasFinances: Bool { balance != 0 || transferBudget != 0 || wageBudget != 0 }

    public init(manager: String, club: String, league: String, teamID: UInt32,
                balance: Int = 0, transferBudget: Int = 0, wageBudget: Int = 0,
                facilities: ClubFacilities? = nil) {
        self.facilities = facilities
        self.manager = manager
        self.club = club
        self.league = league
        self.teamID = teamID
        self.balance = balance
        self.transferBudget = transferBudget
        self.wageBudget = wageBudget
    }
}

/// A complete read of the loaded database at one moment.
public struct Snapshot: Sendable {
    public let me: ManagedTeam
    /// Today, in the save. Read out of game_plugin's statics — the game keeps it in a
    /// global rather than deriving it, so this is exact rather than inferred from cohorts.
    public let date: FMDate?
    public let players: [Player]

    /// 만들기 비싼 파생값들의 보관함. 값 타입인 스냅샷과 함께 실려 다닌다.
    let derived: Derived

    public init(me: ManagedTeam, date: FMDate?, players: [Player]) {
        self.me = me
        self.date = date
        self.players = players
        self.derived = Derived()
    }

    /// 나이·성장·커리어 곡선. **한 스냅샷에 한 벌뿐이다.**
    ///
    /// 셋을 만드는 데 선수 6만 8천 명을 통째로 훑는다(합쳐 1초). 그런데 이적 계획도,
    /// 재계약도, 후계도, 자리별 후보도 각자 새로 만들고 있었다 — '이적 계획' 화면을 한 번
    /// 여는 데 이 곡선이 여덟 벌 만들어졌다. 스냅샷이 그대로면 곡선도 그대로다.
    public var curves: Curves { derived.curves(players: players, today: date) }

    /// 리그마다의 수준. 만드는 데 선수 전원을 훑으므로 스냅샷당 한 벌만 만든다.
    public var leagues: LeagueTable { derived.leagues(players: players) }

    public struct Curves: Sendable {
        public let growth: DevelopmentCurve
        public let aging: AgeCurve
        public let careers: CareerCurve
    }

    /// 어떤 비교 범위에서 이 역할에 요구되는 수준. 스냅샷마다 한 번만 잰다.
    ///
    /// 자리 열넷을 진단하려면 기준선도 열넷인데, 예전에는 하나마다 6만 8천 명을 걸러 구단별로
    /// 묶고 주급순으로 줄을 세웠다. 견줄 상대는 역할과 상관이 없으니 그 추리는 한 번이면 된다.
    public func benchmark(_ role: Role, in scope: BenchmarkScope,
                          minimumFamiliarity: Familiarity = .competent) -> Benchmark {
        let pool = pool(scope)
        return derived.benchmark("\(scope.label)\u{1}\(role.id)\u{1}\(minimumFamiliarity.rawValue)") {
            Benchmark(role: role, pool: pool, minimumFamiliarity: minimumFamiliarity)
        }
    }

    /// 이 범위가 가리키는 선수 풀.
    ///
    /// 이름표로 캐시한다. 범위는 함수를 들고 다녀서 그 자체로는 견줄 수 없지만, 이름표가
    /// 범위를 정하는 값들(리그 이름·명성 구간)에서 만들어지므로 이름표가 같으면 범위도 같다.
    public func pool(_ scope: BenchmarkScope) -> BenchmarkPool {
        derived.pool(scope.label) { BenchmarkPool(scope: scope, players: players) }
    }

    /// 스냅샷 하나에서 나오는, 두 번 만들 이유가 없는 값들.
    ///
    /// 스냅샷은 값 타입이라 이런 것을 담아 둘 자리가 없어서, 참조 하나를 함께 들고 다닌다.
    /// 스냅샷을 복사해도 이 보관함은 공유된다 — 담긴 값이 `players`에서만 나오고 `players`는
    /// 바뀌지 않으므로 옳다.
    ///
    /// 잠금은 이 값들이 메인 스레드 밖에서도 채워지기 때문이다. 둘이 동시에 채우면 같은 것을
    /// 두 번 만들 뿐 답이 달라지지는 않지만, 사전과 배열이 반쯤 쓰인 채로 읽히면 안 된다.
    /// **만드는 동안에는 잠그지 않는다** — 만드는 쪽이 다시 이 보관함을 찾으면 잠긴 채로
    /// 서로를 기다리게 된다.
    final class Derived: @unchecked Sendable {
        private let lock = NSLock()
        private var _curves: Curves?
        private var _index: [UInt32: Int]?
        private var _squad: [Player]?
        private var _leagues: LeagueTable?
        private var _pools = [String: BenchmarkPool]()
        private var _benchmarks = [String: Benchmark]()

        private func read<T>(_ get: () -> T?, _ set: (T) -> Void, _ build: () -> T) -> T {
            lock.lock()
            let hit = get()
            lock.unlock()
            if let hit { return hit }
            let made = build()
            lock.lock()
            set(made)
            lock.unlock()
            return made
        }

        func curves(players: [Player], today: FMDate?) -> Curves {
            read({ _curves }, { _curves = $0 }) {
                Curves(growth: DevelopmentCurve(players: players, today: today),
                       aging: AgeCurve(players: players, today: today),
                       careers: CareerCurve(players: players, today: today))
            }
        }

        func leagues(players: [Player]) -> LeagueTable {
            read({ _leagues }, { _leagues = $0 }) { LeagueTable(players: players) }
        }

        func index(_ players: [Player]) -> [UInt32: Int] {
            read({ _index }, { _index = $0 }) {
                var i = [UInt32: Int](minimumCapacity: players.count)
                for (n, p) in players.enumerated() where i[p.id] == nil { i[p.id] = n }
                return i
            }
        }

        func squad(_ build: () -> [Player]) -> [Player] {
            read({ _squad }, { _squad = $0 }, build)
        }

        func pool(_ label: String, _ build: () -> BenchmarkPool) -> BenchmarkPool {
            read({ _pools[label] }, { _pools[label] = $0 }, build)
        }

        func benchmark(_ key: String, _ build: () -> Benchmark) -> Benchmark {
            read({ _benchmarks[key] }, { _benchmarks[key] = $0 }, build)
        }
    }

    /// Age on the current in-game date. `nil` when either date is unknown.
    public func age(of player: Player) -> Int? {
        guard let today = date else { return nil }
        return player.age(on: today)
    }

    /// Days until a contract runs out — negative once it has expired.
    public func daysRemaining(on player: Player) -> Int? {
        guard let today = date, let end = player.contractExpiry,
              let a = today.date, let b = end.date else { return nil }
        return Calendar(identifier: .gregorian).dateComponents([.day], from: a, to: b).day
    }

    /// The players the user can actually field.
    ///
    /// Team membership, not shirt numbers. FMProbe resolves each player's real side by walking
    /// club → teams → squad lists, so this already excludes the academy and the reserves, and
    /// already includes players on loan *in* — who hold no shirt number and whose contracts
    /// still name the club that owns them. Juventus comes out at 24: the contract chain said 77
    /// and shirt numbers said 22, and both were answering a different question.
    ///
    /// The team id alone is still not quite enough. A club whose B side plays in a competition
    /// this save never loaded registers that side against the senior team — Real Madrid reads 66
    /// that way, against a squad list of 26 — so where FMProbe 1.23+ marks who the club's own list
    /// names, that wins. Older dumps carry no mark and keep the previous behaviour.
    public var squad: [Player] {
        derived.squad {
            let byTeam = players.filter { $0.teamID == me.teamID }
            let confirmed = byTeam.filter { $0.squadListConfirmed == true }
            return confirmed.isEmpty ? byTeam : confirmed
        }
    }

    /// The club's other sides — reserves and age-group teams.
    public var academy: [Player] {
        players.filter { $0.club == me.club && $0.teamID != me.teamID }
    }

    /// Everyone at the club, first team and academy alike. Players out on loan are counted at
    /// the club they are playing for, not here.
    public var atTheClub: [Player] {
        players.filter { $0.club == me.club }
    }

    /// Players the club owns who are away playing for someone else. They are not available to
    /// pick, but they are assets: recall them, extend them, or sell them.
    public var loanedOut: [Player] {
        players.filter { $0.parentClub == me.club }
    }

    /// Players in the squad on loan from elsewhere. Available now, gone at the end of the deal —
    /// so a position they cover is not really covered.
    public var loanedIn: [Player] {
        squad.filter { $0.parentClub != nil }
    }

    public func players(inLeague league: String) -> [Player] {
        players.filter { $0.league == league }
    }

    /// 선수 하나를 id로. 훑지 않고 색인으로 찾는다 — 관심 목록 한 장을 그리는 데만도
    /// 이 첨자가 수십 번 불리고, 한 번이 6만 8천 명 훑기였다.
    public subscript(id: UInt32) -> Player? {
        derived.index(players)[id].map { players[$0] }
    }
}

/// **`LocalizedError` 까지 단다.** `CustomStringConvertible` 만으로는 `localizedDescription` 이
/// 이 문구를 쓰지 않는다 — Foundation 이 「The operation couldn't be completed.
/// (FMScoutKit.DumpError error 1.)」를 대신 내놓는다. 앱은 오류를 그 이름으로 그리므로,
/// 여기 무엇을 적든 화면에는 그 영문 한 줄만 떴다.
public enum DumpError: Error, LocalizedError, CustomStringConvertible {
    case fileNotFound(URL)
    case malformed(String)

    public var errorDescription: String? { description }

    public var description: String {
        switch self {
        case .fileNotFound(let u): "읽어 온 데이터 파일이 없음: \(u.path)"
        case .malformed(let m): "데이터 형식이 맞지 않음: \(m)"
        }
    }
}

/// Reads the JSON FMProbe writes.
public enum DumpLoader {
    /// 새 자리를 먼저 보고, 없으면 옛 자리를 본다. 둘 다 없으면 새 자리를 돌려준다 —
    /// 없다는 에러에 적히는 경로가 앞으로 쓸 자리여야 한다.
    public static var defaultURL: URL {
        let fm = FileManager.default
        if fm.fileExists(atPath: ProbeFiles.dump.path) { return ProbeFiles.dump }
        if fm.fileExists(atPath: ProbeFiles.legacyDump.path) { return ProbeFiles.legacyDump }
        return ProbeFiles.dump
    }

    public static func load(from url: URL = defaultURL) throws -> Snapshot {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw DumpError.fileNotFound(url)
        }
        return try load(data: Data(contentsOf: url))
    }

    /// Decode a dump already in memory — how ``SnapshotStore`` reads an archived snapshot back
    /// after decompressing it, without staging a temporary file.
    ///
    /// `JSONSerialization` 으로 직접 읽어 보았다. 40MB를 푸는 데 `Codable` 4.6초, 그쪽 3.9초로
    /// 14% 빨랐지만, 필드 뜻을 적어 둔 곳이 두 벌이 되어 FMProbe가 필드를 늘릴 때 한쪽만
    /// 고쳐도 아무도 모르게 된다. 이 읽기는 이제 메인 스레드 밖에서 도니 0.7초는 그 값을
    /// 하지 못한다 — 길은 하나로 둔다.
    public static func load(data: Data) throws -> Snapshot {
        let raw = try JSONDecoder().decode(RawDump.self, from: data)
        guard !raw.my.club.isEmpty else {
            throw DumpError.malformed("맡은 클럽을 찾지 못함 — 세이브를 불러온 뒤 다시 읽기")
        }
        // **한 명도 안 남으면 성공이 아니다.** 예전에는 `compactMap` 이 조용히 전부 버렸다.
        // 프로브가 능력치를 하나 늘리면 11만 명이 통째로 걸러지는데 `load` 는 성공하고,
        // 화면은 「연결됨」인 채로 전부 비어 있었다 — 원인을 찾을 실마리가 아무 데도 없다.
        //
        // **선수 0명은 언제나 고장이다.** 처음에는 「목록 자체가 비어 있는 것은 `my` 블록만
        // 보는 덤프라 정상」이라고 두었는데, 그 근거가 시험 픽스처였다. 프로브 쪽을 읽어 보니
        // (`Probe.cs` 의 `CmdDump`) 선수 벡터가 비면 **파일을 아예 쓰지 않고 돌아간다.**
        // 그러니 실제로 쓰인 덤프에 선수가 0명이면 벡터를 잘못 짚었거나 전부 걸러진 것이다.
        let players = raw.players.compactMap(Player.init(raw:))
        if players.isEmpty {
            Log.snapshot.error("""
                덤프에 쓸 수 있는 선수가 없음 — 실린 줄 \(raw.players.count, privacy: .public) · \
                칸 \(raw.players.first?.widthMismatch ?? "맞음", privacy: .public)
                """)
            throw DumpError.malformed(raw.players.isEmpty
                ? "덤프에 선수가 없음. 게임 버전이 이 앱이 아는 것과 다르면 이렇게 됨."
                : [
                    "선수 \(raw.players.count)명을 하나도 읽지 못함.",
                    raw.players[0].widthMismatch ?? "칸 수는 맞는데 읽히지 않음.",
                    "설정에서 FMProbe 갱신하기.",
                  ].joined(separator: " "))
        }
        Log.snapshot.info("""
            덤프 읽음 — 선수 \(players.count, privacy: .public)명 / 실린 줄 \
            \(raw.players.count, privacy: .public) · 재정 \
            \(raw.my.transferBudget != nil, privacy: .public)
            """)
        return Snapshot(
            me: ManagedTeam(manager: raw.my.manager, club: raw.my.club,
                            league: raw.my.league, teamID: raw.my.team,
                            balance: raw.my.balance ?? 0,
                            transferBudget: raw.my.transferBudget ?? 0,
                            wageBudget: raw.my.wageBudget ?? 0,
                            facilities: raw.my.facilities),
            date: raw.my.date.flatMap(FMDate.init(packed:)),
            players: players
        )
    }
}

// ── wire format ─────────────────────────────────────────────────────────────
// Field names are terse because the plugin writes ~68,000 records; keep them here
// and let the public model read well.

struct RawDump: Decodable {
    struct My: Decodable {
        let manager: String, club: String, league: String, team: UInt32
        let date: UInt32?          // absent in dumps written before FMProbe 1.9
        // absent before FMProbe 1.28
        let balance: Int?, transferBudget: Int?, wageBudget: Int?
        // absent before FMProbe 1.32
        let training: Int?, youthFacilities: Int?, youthCoaching: Int?
        let youthRecruitment: Int?, youthImportance: Int?, ownership: Int?
        let attendanceAvg: Int?, attendanceMin: Int?, attendanceMax: Int?

        var facilities: ClubFacilities? {
            guard let training, let youthFacilities, let youthCoaching,
                  let youthRecruitment, let youthImportance else { return nil }
            return ClubFacilities(
                training: training, youthFacilities: youthFacilities,
                youthCoaching: youthCoaching, youthRecruitment: youthRecruitment,
                youthImportance: youthImportance,
                ownership: ownership.flatMap(ClubFacilities.Ownership.init(rawValue:)),
                averageAttendance: attendanceAvg ?? 0,
                minimumAttendance: attendanceMin ?? 0,
                maximumAttendance: attendanceMax ?? 0)
        }
    }
    let my: My
    let players: [RawPlayer]
}

struct RawPlayer: Decodable {
    let uid: UInt32
    let first: String, last: String, common: String, nat: String
    let ca: Int, pa: Int, h: Int
    /// FMProbe 1.39 이전의 이름. **컨디션이 아니라 경기 감각이었다** — 1.40부터
    /// `sharp`로 이름을 바로잡고 `fat`·`fit`이 함께 온다. 옛 스냅샷을 읽을 때만 쓴다.
    let cond: Int?
    let sharp: Int?, fat: Int?, fit: Int?
    let rep: Int, wrep: Int, hrep: Int
    let gv: UInt32, xv: UInt32, dob: UInt32, fem: Int
    let club: String, code: String, lg: String, clubrep: Int
    /// 구단 uid — 엠블럼 팩이 이 번호로 파일 이름을 짓는다 (FMProbe 1.41~).
    let cuid: UInt32?
    let pclub: String?        // 원소속 — 임대 중일 때만 존재
    let wage: UInt32, exp: UInt32, sq: Int, cflag: Int, team: UInt32
    let tt: Int?          // 팀 유형 — FMProbe 1.17 이전 덤프엔 없음
    let sw: Int?          // 구단 스쿼드 명단으로 확인된 소속 — FMProbe 1.23 이전 덤프엔 없음
    let at: [Int], po: [Int], pers: [Int]
    let ss: [Int]?        // 전체(구단) 요약 — 출전이 없으면 아예 없다 (FMProbe 1.31~)
    let sb: [Int]?        // 전체(구단) 상세 60칸
    let sv: [[Int]]?      // 나머지 대회 칸 — [칸 번호, 요약 14칸] (FMProbe 1.36~)
    let car: [Int]?       // 통산 성적 다섯 칸 (FMProbe 1.36~)
    let tr: [Int]?        // 선호 플레이 비트맵 8칸 — 하나도 없으면 아예 없다 (FMProbe 1.32~)
    let ia: Int?, ig: Int?, u21a: Int?, u21g: Int?
    let lb: Int?, af: Int?, ct: Int?
}

extension RawPlayer {
    /// 대회 종류별 기록을 모은다. `ss`(전체 구단)와 `sv`(나머지 칸)가 같은 표에 들어간다 —
    /// 부르는 쪽에서 "이건 어느 칸이더라"를 다시 따지지 않게 하려는 것이다.
    ///
    /// **칸 번호를 모르면 버린다.** 프로브가 우리보다 앞서 나가 새 칸을 실어 보내면,
    /// 뜻을 모르는 값을 아는 척 그리느니 없는 편이 낫다.
    static func competitions(_ r: RawPlayer) -> [CompetitionKind: SeasonStats] {
        var out: [CompetitionKind: SeasonStats] = [:]
        if let ss = r.ss, let s = SeasonStats(summary: ss, detail: r.sb) { out[.club] = s }
        for row in r.sv ?? [] {
            guard let first = row.first, let kind = CompetitionKind(rawValue: first),
                  let s = SeasonStats(summary: Array(row.dropFirst()), detail: nil)
            else { continue }
            out[kind] = s
        }
        return out
    }
}

extension RawPlayer {
    /// 칸 너비가 우리가 아는 것과 다르면 **어디가 어떻게** 다른지. 맞으면 `nil`.
    ///
    /// 판정과 문구를 같은 자리에 둔다. 예전에는 `guard` 가 조용히 `nil` 을 돌려줄 뿐이라,
    /// 무엇이 안 맞았는지 아는 코드가 아무 데도 없었다.
    var widthMismatch: String? {
        if at.count != 55 { return "능력치 칸이 \(at.count)개 — 55개여야 함." }
        if po.count != 15 { return "포지션 칸이 \(po.count)개 — 15개여야 함." }
        if pers.count != 8 { return "성격 칸이 \(pers.count)개 — 8개여야 함." }
        return nil
    }
}

extension Player {
    init?(raw r: RawPlayer) {
        guard r.widthMismatch == nil else { return nil }
        self.init(
            id: r.uid,
            firstName: r.first,
            lastName: r.last,
            commonName: r.common.isEmpty ? nil : r.common,
            nationality: r.nat.isEmpty ? nil : r.nat,
            currentAbility: r.ca,
            potentialAbility: r.pa,
            heightCM: r.h,
            matchSharpness: r.sharp ?? r.cond ?? 0,
            fatigue: r.fat.map { Int(Int16(bitPattern: UInt16(truncatingIfNeeded: $0))) } ?? 0,
            condition: r.fit ?? 0,
            currentReputation: r.rep,
            worldReputation: r.wrep,
            homeReputation: r.hrep,
            // FM writes 0xFFFFFFFF for "no value set"; surface that as zero, not 4 billion.
            // It also writes a flat 300,000,000 for another kind of "no price" — 2,862 players
            // carry it in this save, and they are not a set of superstars: the median is CA 104
            // and the lowest is a CA 69 Korean lower-league player. Real guide values top out
            // near £270M (Yamal). Left alone it told the user a fourth-tier full-back costs
            // £300M, and told the advisor the same, which then said it out loud.
            guideValue: (r.gv == .max || r.gv == 300_000_000) ? 0 : Int(r.gv),
            transferValue: r.xv == .max ? 0 : Int(r.xv),
            birthDate: FMDate(packed: r.dob),
            isFemale: r.fem != 0,
            club: r.club.isEmpty ? nil : r.club,
            clubCode: r.code.isEmpty ? nil : r.code,
            league: r.lg.isEmpty ? nil : r.lg,
            clubReputation: r.clubrep,
            clubUid: r.cuid,
            parentClub: r.pclub,
            teamID: r.team,
            teamKind: r.tt.flatMap(TeamKind.init(raw:)),
            squadListConfirmed: r.sw.map { $0 != 0 },
            weeklyWage: r.wage == .max ? 0 : Int(r.wage),
            contractExpiry: FMDate(packed: r.exp),
            squadNumber: (r.sq == 255 || r.sq < 0) ? nil : r.sq,
            transferStatus: TransferStatus(flags: r.cflag),
            rawAttributes: r.at,
            positionRatings: r.po,
            personalityValues: r.pers,
            traits: r.tr.map(PlayerTrait.decode) ?? [],
            internationalCaps: r.ia ?? 0,
            internationalGoals: r.ig ?? 0,
            under21Caps: r.u21a ?? 0,
            under21Goals: r.u21g ?? 0,
            loyaltyBonus: r.lb ?? 0,
            agentFee: r.af ?? 0,
            contractKind: r.ct.flatMap(ContractKind.init(rawValue:)),
            season: r.ss.flatMap { SeasonStats(summary: $0, detail: r.sb) },
            seasonByCompetition: RawPlayer.competitions(r),
            career: r.car.flatMap(CareerTotals.init)
        )
    }
}
