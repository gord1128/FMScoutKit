#!/usr/bin/env python3
"""FM26 역할 표를 Swift로 옮긴다.

입력은 `fm26_roles.csv` — 역할 68개(공격 시 40, 수비 시 28)와 각 역할의 primary/secondary
속성. 손으로 적으면 727행을 옮겨 적다 어딘가 틀리고, 틀린 자리가 조용히 점수를 바꾼다.

    python3 Tools/generate-roles.py > Sources/FMScoutKit/Scoring/Roles+FM26.swift

CSV가 주지 않는 것이 둘 있어서 여기서 정한다:

* **포지션.** CSV에는 포지션 *군*만 있다. "Full-Back / Wing-Back"은 DL/DR과 WBL/WBR을 함께
  묶고, "Attacking Midfielder"는 가운데(AMC)와 측면(AML/AMR)을 함께 묶는다. 역할 이름으로
  가르되, 추론이 아니라 아래 표에 적어 둔다 — 이전에 "그 포지션을 포함하는 첫 역할"로
  고르게 뒀다가 왼쪽 미드가 윙백으로 평가된 적이 있다.
* **한국어 이름.** 게임의 한국어 표기를 따르되, 게임에 없는 조합은 뜻이 통하게 옮긴다.
"""
import csv, pathlib, re, sys

HERE = pathlib.Path(__file__).parent

# ── 포지션 ──────────────────────────────────────────────────────────────────
# 역할 이름에서 먼저 찾고(앞에서부터), 없으면 군 기본값을 쓴다. 순서가 중요하다 —
# "Inside Wing-Back"은 "Wing-Back"보다 먼저 걸려야 한다.
BY_NAME = [
    ("Wide Centre-Back",  ["dc"]),
    ("Wing-Back",         ["wbl", "wbr"]),
    ("Full-Back",         ["dl", "dr"]),
    ("Wide Midfielder",   ["ml", "mr"]),
    ("Winger",            ["aml", "amr"]),   # FM26에서 윙어는 공격형 미드 라인이다
    ("Wide Forward",      ["aml", "amr"]),
    ("Inside Forward",    ["aml", "amr"]),
]
BY_GROUP = {
    "Goalkeeper":               ["gk"],
    "Centre-Back":              ["dc", "sw"],
    "Full-Back / Wing-Back":    ["dl", "dr"],
    "Defensive Midfielder":     ["dm"],
    "Central Midfielder":       ["mc"],
    "Wide Midfielder / Winger": ["ml", "mr"],
    "Attacking Midfielder":     ["amc"],
    "Striker":                  ["st"],
}

def positions(role: str, group: str) -> list[str]:
    for needle, pos in BY_NAME:
        if needle in role:
            return pos
    return BY_GROUP[group]

# ── 한국어 이름 ─────────────────────────────────────────────────────────────
KOREAN = {
    # 골키퍼
    "Goalkeeper": "골키퍼", "Ball-Playing Goalkeeper": "볼 플레잉 골키퍼",
    "No-Nonsense Goalkeeper": "안전 위주 골키퍼",
    "Line-Holding Keeper": "라인 유지 골키퍼", "Sweeper Keeper": "스위퍼 키퍼",
    # 센터백
    "Centre-Back": "센터백", "Ball-Playing Centre-Back": "볼 플레잉 센터백",
    "No-Nonsense Centre-Back": "안전 위주 센터백", "Wide Centre-Back": "와이드 센터백",
    "Advanced Centre-Back": "전진 센터백", "Overlapping Centre-Back": "오버래핑 센터백",
    "Covering Centre-Back": "커버링 센터백", "Stopping Centre-Back": "스토퍼 센터백",
    "Covering Wide Centre-Back": "커버링 와이드 센터백",
    "Stopping Wide Centre-Back": "스토퍼 와이드 센터백",
    # 풀백 · 윙백
    "Full-Back": "풀백", "Inside Full-Back": "인사이드 풀백",
    "Holding Full-Back": "홀딩 풀백", "Pressing Full-Back": "압박 풀백",
    "Wing-Back": "윙백", "Inside Wing-Back": "인사이드 윙백",
    "Playmaking Wing-Back": "플레이메이킹 윙백", "Advanced Wing-Back": "전진 윙백",
    "Holding Wing-Back": "홀딩 윙백", "Pressing Wing-Back": "압박 윙백",
    # 수비형 미드필더
    "Defensive Midfielder": "수비형 미드필더", "Box-to-Box Midfielder": "박스투박스 미드필더",
    "Box-to-Box Playmaker": "박스투박스 플레이메이커", "Deep-Lying Playmaker": "딥라잉 플레이메이커",
    "Half-Back": "하프백", "Dropping Defensive Midfielder": "내려서는 수비형 미드필더",
    "Pressing Defensive Midfielder": "압박 수비형 미드필더",
    "Screening Defensive Midfielder": "차단형 수비형 미드필더",
    "Wide Covering Defensive Midfielder": "측면 커버 수비형 미드필더",
    # 중앙 미드필더
    "Central Midfielder": "중앙 미드필더", "Advanced Playmaker": "전진 플레이메이커",
    "Midfield Playmaker": "중원 플레이메이커", "Wide Central Midfielder": "와이드 중앙 미드필더",
    "Pressing Central Midfielder": "압박 중앙 미드필더",
    "Screening Central Midfielder": "차단형 중앙 미드필더",
    "Wide Covering Central Midfielder": "측면 커버 중앙 미드필더",
    # 측면 미드필더
    "Wide Midfielder": "측면 미드필더", "Tracking Wide Midfielder": "추적형 측면 미드필더",
    "Wide Outlet Wide Midfielder": "측면 출구 측면 미드필더",
    # 윙어 · 공격형 미드필더
    "Winger": "윙어", "Inside Winger": "인사이드 윙어", "Playmaking Winger": "플레이메이킹 윙어",
    "Inside Outlet Winger": "안쪽 출구 윙어", "Tracking Winger": "추적형 윙어",
    "Wide Outlet Winger": "측면 출구 윙어",
    "Attacking Midfielder": "공격형 미드필더", "Channel Midfielder": "채널 미드필더",
    "Free Role": "프리 롤", "Second Striker": "세컨드 스트라이커",
    "Wide Forward": "와이드 포워드", "Inside Forward": "인사이드 포워드",
    "Central Outlet Attacking Midfielder": "중앙 출구 공격형 미드필더",
    "Splitting Outlet Attacking Midfielder": "분산 출구 공격형 미드필더",
    "Tracking Attacking Midfielder": "추적형 공격형 미드필더",
    # 스트라이커
    "Centre Forward": "센터 포워드", "Channel Forward": "채널 포워드",
    "Deep-Lying Forward": "딥라잉 포워드", "False Nine": "폴스 나인",
    "Poacher": "포처", "Target Forward": "타깃 포워드",
    "Central Outlet Centre Forward": "중앙 출구 센터 포워드",
    "Splitting Outlet Centre Forward": "분산 출구 센터 포워드",
    "Tracking Centre Forward": "추적형 센터 포워드",
}

# CSV의 표기 → 우리 열거형의 이름. 두 곳이 다르게 적는 것들만.
ATTR_ALIAS = {"Jumping": "jumpingReach", "Team Work": "teamwork"}

def swift_attr(name: str) -> str:
    if name in ATTR_ALIAS:
        return ATTR_ALIAS[name]
    parts = re.sub(r"[^A-Za-z ]", " ", name).split()
    return parts[0].lower() + "".join(p.capitalize() for p in parts[1:])


def known_attributes() -> set[str]:
    """Attribute.swift가 실제로 선언한 이름들. 철자가 어긋나면 여기서 걸린다 —
    Swift 컴파일러가 잡아 주긴 하지만, 그때는 왜 틀렸는지가 안 보인다."""
    src = (HERE.parent / "Sources/FMScoutKit/Model/Attribute.swift").read_text()
    # `case crossing = 0x00, dribbling, ...` 은 줄바꿈으로 이어져서 선언부를 줄 단위로 읽으면
    # 뒷부분을 놓친다. 대신 englishName 스위치를 읽는다 — 모든 속성이 거기 정확히 한 번씩 나온다.
    return set(re.findall(r"case \.(\w+):", src))


def ident(role: str) -> str:
    parts = re.sub(r"[^A-Za-z0-9 ]", " ", role).split()
    return parts[0].lower() + "".join(p.capitalize() for p in parts[1:])


def main() -> None:
    rows = list(csv.DictReader(open(HERE / "fm26_roles.csv")))
    roles: dict[tuple[str, str], dict] = {}
    for r in rows:
        k = (r["role"], r["phase"])
        e = roles.setdefault(k, {"group": r["position_group"], "primary": [], "secondary": []})
        e[r["attribute_priority"]].append(r["attribute_name"])

    missing = [r for (r, _) in roles if r not in KOREAN]
    if missing:
        sys.exit(f"한국어 이름 없음: {missing}")

    known = known_attributes()
    used = {swift_attr(r["attribute_name"]) for r in rows}
    unknown = sorted(a for a in used if a not in known)
    if unknown:
        sys.exit(f"Attribute에 없는 속성: {unknown}")

    out = ['''// 이 파일은 생성됩니다 — 직접 고치지 마세요.
//   python3 Tools/generate-roles.py > Sources/FMScoutKit/Scoring/Roles+FM26.swift
//
// 출처: Tools/fm26_roles.csv (JelmerBouma1985/fm-ai-assistent에서 가져옴).
// FM26은 듀티를 없애고 역할을 **공격 시 / 수비 시** 두 벌로 나눴다. 여기 담긴 68개가
// 그 두 벌이다 — 공격 40, 수비 28. 수비 역할의 속성이 두셋뿐인 것은 빠뜨린 게 아니라
// 그렇게 정의돼 있어서다: SI는 수비 역할 적합도를 "포지션 친숙도 + 그 역할의 핵심 속성"
// 이라고만 말한다.
//
// 교차 검증: SI 공식 소개 글이 예로 든 역할(No-Nonsense Goalkeeper, Ball-Playing
// Goalkeeper, Overlapping Centre-Back, Wide Forward, Channel Forward)이 모두 여기 있다.

import Foundation

public extension Role {
''']

    def emit(phase: str, label: str) -> None:
        out.append(f"    // ── {label} ──────────────────────────────────────────\n")
        for (role, ph), e in roles.items():
            if ph != phase:
                continue
            pos = ", ".join(f".{p}" for p in positions(role, e["group"]))
            key = ", ".join(f".{swift_attr(a)}" for a in e["primary"])
            # 수비 역할은 부수 속성이 없다. 빈 Set은 `[]` 여야 한다 — `[:]`는 딕셔너리다.
            pref = ", ".join(f".{swift_attr(a)}" for a in e["secondary"])
            out.append(
                f'    static let {ident(role)}{"OOP" if phase == "Out of Possession" else ""} = Role(\n'
                f'        id: "{ident(role)}{"-oop" if phase == "Out of Possession" else ""}",\n'
                f'        name: "{role}", koreanName: "{KOREAN[role]}",\n'
                f'        phase: .{"outOfPossession" if phase == "Out of Possession" else "inPossession"},\n'
                f'        positions: [{pos}],\n'
                f'        key: [{key}],\n'
                f'        preferred: [{pref}])\n\n')

    emit("In Possession", "공격 시")
    emit("Out of Possession", "수비 시")

    ip = [f"{ident(r)}" for (r, p) in roles if p == "In Possession"]
    oop = [f"{ident(r)}OOP" for (r, p) in roles if p == "Out of Possession"]
    out.append("    /// 공격 시 역할 " + str(len(ip)) + "개.\n")
    out.append("    static let inPossessionRoles: [Role] = [\n        "
               + ",\n        ".join(ip) + "]\n\n")
    out.append("    /// 수비 시 역할 " + str(len(oop)) + "개.\n")
    out.append("    static let outOfPossessionRoles: [Role] = [\n        "
               + ",\n        ".join(oop) + "]\n")
    out.append("}\n")
    print("".join(out))


main()
