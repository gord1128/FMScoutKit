import Foundation

/// Groups of nations that competitions treat alike.
///
/// La Liga's rules screen does not say "EU"; it lists the nations that get **EU treatment**, and
/// the list is far wider than the union — every EFTA state, every ACP (Africa, Caribbean, Pacific)
/// member, every Turkic States member, plus Russia, Serbia, Ukraine, Morocco, Tunisia, Algeria and
/// a handful of others. That is the Cotonou Agreement and a stack of bilateral treaties showing up
/// in the game, and it is the difference between a Senegalese striker costing a quota place and
/// costing nothing.
///
/// Every name here was checked against the 204 nationalities FM actually uses in this database, so
/// a misspelling cannot silently move a player between groups.
public enum Nations {
    /// The 27 member states.
    public static let europeanUnion: Set<String> = [
        "오스트리아", "벨기에", "불가리아", "크로아티아", "키프로스", "체코", "덴마크",
        "에스토니아", "핀란드", "프랑스", "독일", "그리스", "헝가리", "아일랜드", "이탈리아",
        "라트비아", "리투아니아", "룩셈부르크", "몰타", "네덜란드", "폴란드", "포르투갈",
        "루마니아", "슬로바키아", "슬로베니아", "스페인", "스웨덴",
    ]

    /// European Free Trade Association.
    public static let efta: Set<String> = ["노르웨이", "아이슬란드", "리히텐슈타인", "스위스"]

    /// Members of the Organisation of African, Caribbean and Pacific States. North Africa is
    /// deliberately absent — Morocco, Tunisia and Algeria reach EU treatment by their own treaties
    /// and are listed separately, while Egypt and Libya reach it by neither.
    public static let acp: Set<String> = [
        // 아프리카
        "가나", "가봉", "감비아", "기니", "기니 비사우", "나미비아", "나이지리아", "남 수단",
        "남아프리카공화국", "니제르", "라이베리아", "레소토", "르완다", "마디가스카르", "말라위",
        "말리", "모리셔스", "모리타니", "모잠비크", "베냉", "보츠와나", "부룬디", "부르키나파소",
        "상투메 프린시페", "세네갈", "세이셸", "소말리아", "수단", "시에라리온", "앙골라",
        "에리트레아", "에티오피아", "우간다", "잠비아", "적도 기니", "중앙 아프리카", "짐바브웨",
        "차드", "카메룬", "카보 베르데", "케냐", "코모로", "코트디부아르", "콩고", "콩고 공화국",
        "탄자니아", "토고",
        // 카리브해
        "가이아나", "그레나다", "도미니카 공화국", "바베이도스", "바하마", "벨리즈", "빈센트",
        "세인트 루시아", "세인트 키츠 네비스", "수리남", "아이티", "앤티가 바부다", "자메이카",
        "트리니다드 토바고", "쿠바",
        // 태평양
        "동티모르", "바누아투", "솔로몬 제도", "피지",
    ]

    /// Organization of Turkic States.
    public static let turkicStates: Set<String> = [
        "튀르키예", "아제르바이잔", "카자흐스탄", "키르기스스탄", "우즈베키스탄", "투르크메니스탄",
    ]

    /// The four British associations, which Brexit turned into third countries almost everywhere.
    public static let britishAssociations: Set<String> = [
        "잉글랜드", "스코틀랜드", "웨일스", "북아일랜드",
    ]

    /// British Overseas Territories that appear in FM's nation list.
    public static let britishOverseasTerritories: Set<String> = [
        "지브롤터", "버뮤다", "몬세라트", "안길라", "영국령 버진 제도",
    ]

    /// French overseas departments and collectivities. Ligue 1 lists every one of them by name,
    /// which makes sense — their people carry French passports.
    public static let frenchOverseas: Set<String> = [
        "마르티니크", "마요트", "프랑스령 기니", "과달루프", "타히티", "뉴칼레도니아",
        "세인트 마틴",
    ]

    /// Oceania as Ligue 1 draws it: everything but New Zealand. Australia is in it because the
    /// screen says "all of Oceania", not "the Pacific islands".
    public static let oceaniaExceptNewZealand: Set<String> = [
        "호주", "피지", "바누아투", "솔로몬 제도", "뉴칼레도니아", "타히티",
    ]

    /// Everything La Liga's screen grants EU treatment to.
    ///
    /// The captured list ran to Andorra and may continue past the screenshot, so a nation missing
    /// here counts as non-EU. Kosovo is the known example.
    public static let laLigaEUEquivalent: Set<String> =
        europeanUnion.union(efta).union(acp).union(turkicStates).union([
            "러시아", "세르비아", "알바니아", "아르메니아", "모로코", "튀니지", "몰도바",
            "보스니아 헤르체고비나", "알제리", "조지아", "북마케도니아", "몬테네그로",
            "우크라이나", "안도라",
        ])

    /// Everything Ligue 1's screen grants EU treatment to — a different list from La Liga's, which
    /// is exactly why this cannot be one shared constant. Ligue 1 adds Belarus, all of Oceania bar
    /// New Zealand and every French overseas territory, and names its Turkic states one at a time
    /// rather than by the organisation, leaving Turkmenistan out.
    public static let ligue1EUEquivalent: Set<String> =
        europeanUnion.union(efta).union(acp).union(frenchOverseas)
            .union(oceaniaExceptNewZealand).union([
                "알바니아", "보스니아 헤르체고비나", "북마케도니아", "몬테네그로", "세르비아",
                "키르기스스탄", "튀르키예", "알제리", "아르메니아", "아제르바이잔", "벨라루스",
                "조지아", "카자흐스탄", "모로코", "몰도바", "우즈베키스탄", "러시아", "튀니지",
                "우크라이나", "안도라",
            ])
}
