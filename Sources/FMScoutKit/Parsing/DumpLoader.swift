import Foundation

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

    /// Whether the club's finances were read at all. Old dumps carry none.
    public var hasFinances: Bool { balance != 0 || transferBudget != 0 || wageBudget != 0 }

    public init(manager: String, club: String, league: String, teamID: UInt32,
                balance: Int = 0, transferBudget: Int = 0, wageBudget: Int = 0) {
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

    public init(me: ManagedTeam, date: FMDate?, players: [Player]) {
        self.me = me
        self.date = date
        self.players = players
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
        let byTeam = players.filter { $0.teamID == me.teamID }
        let confirmed = byTeam.filter { $0.squadListConfirmed == true }
        return confirmed.isEmpty ? byTeam : confirmed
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

    public subscript(id: UInt32) -> Player? {
        players.first { $0.id == id }
    }
}

public enum DumpError: Error, CustomStringConvertible {
    case fileNotFound(URL)
    case malformed(String)

    public var description: String {
        switch self {
        case .fileNotFound(let u): "덤프 파일이 없습니다: \(u.path)"
        case .malformed(let m): "덤프 형식이 올바르지 않습니다: \(m)"
        }
    }
}

/// Reads the JSON FMProbe writes.
public enum DumpLoader {
    public static var defaultURL: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("fmdump.json")
    }

    public static func load(from url: URL = defaultURL) throws -> Snapshot {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw DumpError.fileNotFound(url)
        }
        return try load(data: Data(contentsOf: url))
    }

    /// Decode a dump already in memory — how ``SnapshotStore`` reads an archived snapshot back
    /// after decompressing it, without staging a temporary file.
    public static func load(data: Data) throws -> Snapshot {
        let raw = try JSONDecoder().decode(RawDump.self, from: data)
        guard !raw.my.club.isEmpty else {
            throw DumpError.malformed("맡은 클럽을 찾지 못했습니다 (my.club 비어 있음)")
        }
        return Snapshot(
            me: ManagedTeam(manager: raw.my.manager, club: raw.my.club,
                            league: raw.my.league, teamID: raw.my.team,
                            balance: raw.my.balance ?? 0,
                            transferBudget: raw.my.transferBudget ?? 0,
                            wageBudget: raw.my.wageBudget ?? 0),
            date: raw.my.date.flatMap(FMDate.init(packed:)),
            players: raw.players.compactMap(Player.init(raw:))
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
    }
    let my: My
    let players: [RawPlayer]
}

struct RawPlayer: Decodable {
    let uid: UInt32
    let first: String, last: String, common: String, nat: String
    let ca: Int, pa: Int, h: Int, cond: Int
    let rep: Int, wrep: Int, hrep: Int
    let gv: UInt32, xv: UInt32, dob: UInt32, fem: Int
    let club: String, code: String, lg: String, clubrep: Int
    let pclub: String?        // 원소속 — 임대 중일 때만 존재
    let wage: UInt32, exp: UInt32, sq: Int, cflag: Int, team: UInt32
    let tt: Int?          // 팀 유형 — FMProbe 1.17 이전 덤프엔 없음
    let sw: Int?          // 구단 스쿼드 명단으로 확인된 소속 — FMProbe 1.23 이전 덤프엔 없음
    let at: [Int], po: [Int], pers: [Int]
}

extension Player {
    init?(raw r: RawPlayer) {
        guard r.at.count == 55, r.po.count == 15, r.pers.count == 8 else { return nil }
        self.init(
            id: r.uid,
            firstName: r.first,
            lastName: r.last,
            commonName: r.common.isEmpty ? nil : r.common,
            nationality: r.nat.isEmpty ? nil : r.nat,
            currentAbility: r.ca,
            potentialAbility: r.pa,
            heightCM: r.h,
            condition: r.cond,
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
            parentClub: r.pclub,
            teamID: r.team,
            teamKind: r.tt.flatMap(TeamKind.init(raw:)),
            squadListConfirmed: r.sw.map { $0 != 0 },
            weeklyWage: r.wage == .max ? 0 : Int(r.wage),
            contractExpiry: FMDate(packed: r.exp),
            squadNumber: (r.sq == 255 || r.sq < 0) ? nil : r.sq,
            rawAttributes: r.at,
            positionRatings: r.po,
            personalityValues: r.pers
        )
    }
}
