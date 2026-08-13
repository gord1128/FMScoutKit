# FMScoutKit

Football Manager 26 세이브 덤프를 읽어 역할 적합도·성장·노화·등록 규정을 계산하는 Swift 패키지. [FMScout](https://github.com/gord1128/FMScout) 앱이 쓰는 규칙 엔진이고, 딸린 CLI로 앱 없이도 돌릴 수 있다.

```text
$ fmscout --as Juventus

  Juventus  ·  이탈리아 세리에 A
  감독 (가정)   ·   2025-07-12   ·   1군 24명   ·   DB 68,132명
  스냅샷 2025-07-12 갱신 · 10MB · 총 1개
  …
```

## 무엇이 들어 있나

- **덤프 파싱** — `DumpLoader`가 6만 8천 명짜리 JSON을 읽어 `Snapshot` 하나로 만든다. 파생값(성장 곡선, 리그 백분위, 벤치마크)은 스냅샷당 한 번만 계산하고 캐시한다
- **역할 점수** — 역할 68개. 역할이 지명한 속성만 0~100으로 정규화한다. 메타 계층(가속·속도가 가장 무겁다) 반영
- **성장과 노화** — 포지션군 성장 곡선과 나이별 실현 계수. 노화는 속성 단위로 먹인다. 32세 윙백은 −2.2, 같은 나이 골키퍼는 +2.3
- **등록 규정** — 대회별 정원·비EU 쿼터·외국인 골키퍼 금지
- **이적 계획** — 유지 / 재계약 / 로테이션 / 정리 / 영입 분류와 후보 순위
- **스냅샷 보관과 비교** — 인게임 날짜별로 쌓고 두 시점의 차이를 낸다
- **조언자** — Gemini 호출과 질문 의도 해석. 규칙 엔진이 계산을 끝낸 뒤 그 결론만 넘긴다

`potentialAbility`는 이 패키지 안에서만 접근 가능한 `internal` 값이다. 앱은 이 경계 때문에 실수로도 잠재 능력을 표시할 수 없다.

## 요구 사항

| 항목 | 값 |
| --- | --- |
| Swift | 6.0 |
| 플랫폼 | macOS 15 이상 |
| 입력 | FMProbe가 만든 `fmdump.json` (아래 경로) |

`fmadvisor-spike`가 쓰는 온디바이스 모델은 macOS 26 이상에서만 있다. 그 아래에서는 해당 실행 파일만 못 쓰고 라이브러리와 `fmscout`은 그대로 돈다.

## 쓰는 법

패키지 의존성으로 넣을 때.

```swift
.package(url: "https://github.com/gord1128/FMScoutKit.git", branch: "main")
```

```swift
import FMScoutKit

let snapshot = try DumpLoader.load()          // 기본값은 probe/fmdump.json
for player in snapshot.squad {
    guard let best = player.bestRole() else { continue }
    print(player.displayName, best.role.koreanName, best.score)
}
```

CLI는 덤프를 읽어 스쿼드를 출력하고, 지나간 인게임 날짜를 스냅샷으로 붙잡아 둔다. 덤프 파일은 읽을 때마다 덮어써지므로 여기서 잡아 두지 않으면 그 시점은 사라진다.

```bash
swift build -c release
.build/release/fmscout --as Juventus
```

| 인자 | 하는 일 |
| --- | --- |
| `<경로>` | 읽을 덤프. 생략하면 `~/Library/Application Support/FMScoutKit/probe/fmdump.json` |
| `--as <클럽>` | 이 클럽의 매니저인 것처럼 본다 |
| `--find <이름>` | 선수를 이름으로 찾는다 |
| `--ask <질문>` | 조언자에게 묻는다. API 키가 필요하다 |
| `--context` | 조언자에게 넘어가는 컨텍스트를 그대로 출력한다 |
| `--snapshots` | 보관된 스냅샷 목록 |
| `--diff` | 최근 두 스냅샷의 차이 |
| `--store <경로>` | 보관함 위치를 바꾼다. 실제 보관함을 건드리지 않고 시험할 때 |

## 설정

조언자만 API 키를 쓴다. 두 자리를 순서대로 보고 환경변수가 먼저다. 저장은 파일에만 한다.

| 자리 | 값 |
| --- | --- |
| 환경변수 | `GEMINI_API_KEY` |
| 파일 | `~/.config/fmscout/gemini.key` |

## 알려진 제약

- **경기 기록·평점이 덤프에 없다.** 90분당 지표나 최근 폼을 쓰는 계산은 만들 수 없다.
- **이적 가치(`transferValue`)는 DB 전원이 미설정이다.** 금액은 가이드 가치를 쓴다. 가이드 가치도 19%는 비어 있고, `300,000,000`은 값이 아니라 센티널이다.
- **금액은 전부 파운드로 저장된다.** 게임이 표시 통화와 무관하게 GBP로 저장하므로 주급과 예산을 비교하는 데 환산이 필요 없다. 환율은 세이브마다 다를 수 있는 DB 값이라 하드코딩하면 안 된다.
- **홈그로운은 정확히 판정하지 못한다.** 15~21세 훈련지 데이터가 덤프에 없다.
- 오프셋은 FM26 특정 빌드 기준이다. 게임이 패치되면 덤프 쪽(FMProbe)부터 어긋난다.

## 테스트

```bash
swift test
```

169개가 32개 스위트에 있다. 상당수는 무엇이 나오는지가 아니라 **무엇이 나오지 않는지**를 검사한다. 브리핑에 "경기"나 "평점"이 섞이지 않는지, 스냅샷이 하나뿐일 때 변화 항목이 아예 빠지는지 같은 것들이다.

## 라이선스

MIT([`LICENSE`](LICENSE)). 옮겨 온 남의 소스는 없다.

`Tools/fm26_roles.csv`는 예외다. FM26의 역할표를 옮겨 적은 것이라 저작권이 Sports Interactive에 있다. 속성 가중치의 근거인 FM-Arena 실측도 남이 잰 값이다. 둘 다 사실을 모은 것이지 이 패키지가 쓴 코드가 아니다.
