import Foundation
import UIKit

// MARK: - 시나리오 / 지도 그래프 (DET 파일에서 추출한 데이터)

/// DET 레코드 1개에 대응하는 거점(전철역·삼거리·다리·배·출구 등).
struct ScenarioNode: Codable, Identifiable, Hashable {
    let idx: Int
    let name: String
    let line: String
    let kind: String
    let label: String       // 예: "백호동 3가", "다리", "출구 1"
    let full: String        // 예: "백호동 3가 전철역"
    let cls: Int            // 1795~1805: 전철 노선, 769: 도로, 1026: 다리, 1032: 배
    let sub: Int
    let x: Int
    let y: Int
    let deg: Int
    let links: [[Int]]      // [[이웃 idx, 연결 번호], ...] — 두 번째 값은 DET 원본의 고유 연결 번호(0..N-1).

    var id: Int { idx }
    var point: CGPoint { CGPoint(x: x, y: y) }
    var isExit: Bool { name == "出口" }
    var isBridgeOrBoat: Bool { cls == 1026 || cls == 1032 }


}

struct Scenario: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let synopsis: String
    let map: String
    let policeNode: Int
    let hotelNode: Int
    let museumNodes: [Int]
    let exitNodes: [Int]
    let hideoutNode: Int
    let qStartNode: Int
    let underlingNodes: [Int]
    let nodeCount: Int
    let nodes: [ScenarioNode]
    /// 원작 DET 잔여 영역의 연결 경로 폴리라인. 키는 "시작idx-도착idx", 값은 (x,y) 목록.
    let routes: [String: [[Int]]]?
    /// MSKR/MSKS/MSKT 마스크로 판정한 간선 지형. 키는 "min-max"(노드 idx 오름차순),
    /// 값은 r=도로, b=교량·선로 일부, t=선로 전용, s=수역 전용, u=마스크 밖.
    let terrain: [String: String]?
    /// DET 링크 레코드(+0x00)의 간선 클래스. 키는 연결 번호(문자열), 값은 769(도로)/1026(다리)/1028(전철)/1032(배).
    /// 원작 seg13:0xc10 경로 탐색이 이 클래스로 형사별 이동 비용을 고른다.
    let linkClasses: [String: Int]?
}

/// DET 링크 클래스(16진수 원본 값).
enum LinkClass {
    static let road = 0x301      // 769  도로
    static let bridge = 0x402    // 1026 다리
    static let subway = 0x404    // 1028 전철
    static let ferry = 0x408     // 1032 배
}

struct ScenarioFile: Codable {
    let version: Int
    let timeLimitSeconds: Int
    let scenarios: [Scenario]
}

// MARK: - 공통 게임 데이터

struct StaffDef: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let face: String        // FACE 이미지 접두사 (예: "FACE1" -> FACE10..FACE14, FACE13Z)
    let role: String
    let stamina: Int        // 1...5 (추정 — 원작 표에 대응 수치 없음)
    let insight: Int        // 1...5 (추정 — 원작 표에 대응 수치 없음)
    let line: String
    // MARK: 원작 DET.EXE 형사 테이블 (seg62 0x19e8 / 0x1a20 / 0x1a4a)
    /// 간선 클래스별 경로 비용 1...3 (seg13:0xc10 최단경로 가중치).
    let costRoad: Int       // 0x301 도로
    let costBridge: Int     // 0x402 다리
    let costSubway: Int     // 0x404 전철
    let costFerry: Int      // 0x408 배
    /// 대기 게이지 상한(ms). seg11:0x17fc 가 0xc36 을 이 값으로 클램프한다.
    let idleMs: Int
    let reserved: Int       // timer3[2] (0 또는 -1)
    /// 원작 ability3[0..2]: 하품/지루함 임계 횟수(0xc44), 탐문 정보 입수 확률(/256, 0xc3a), 취조 자백 확률(/256, 0xc3c).
    /// 근거: seg11:0x25fa(하품), seg11:0x348f→0x35da(`rand()%256 < 0xc3a`), seg11:0x7183→0x718c(`rand()%256 < 0xc3c`).
    let yawnCount: Int
    let tipRate: Int
    let confessRate: Int

    func cost(forLinkClass cls: Int) -> Int {
        switch cls {
        case LinkClass.subway: return costSubway
        case LinkClass.ferry: return costFerry
        case LinkClass.bridge: return costBridge
        default: return costRoad
        }
    }
}

struct GameDataFile: Codable {
    let staff: [StaffDef]
    let suspects: [String]
    let statuses: [String]
    let speedNames: [String]
    let speedMultipliers: [Int]
    /// 원작 속도표(DET.EXE autodata 0x224, 6행): [간격 ms, 스텝]. 없으면 기본값 사용.
    let speedTable: [[Int]]?
    let about: String
    let credits: [String]
}

/// 번들 리소스(maps.json / gamedata.json)를 한 번만 로드해 공유한다.
final class GameLibrary {
    static let shared = GameLibrary()

    let scenarioFile: ScenarioFile
    let data: GameDataFile

    var scenarios: [Scenario] { scenarioFile.scenarios }
    var timeLimit: Int { scenarioFile.timeLimitSeconds }

    private init() {
        let decoder = JSONDecoder()
        if let url = Bundle.main.url(forResource: "maps", withExtension: "json"),
           let raw = try? Data(contentsOf: url),
           let file = try? decoder.decode(ScenarioFile.self, from: raw) {
            scenarioFile = file
        } else {
            scenarioFile = ScenarioFile(version: 1, timeLimitSeconds: 444630, scenarios: [])
        }
        if let url = Bundle.main.url(forResource: "gamedata", withExtension: "json"),
           let raw = try? Data(contentsOf: url),
           let file = try? decoder.decode(GameDataFile.self, from: raw) {
            data = file
        } else {
            data = GameDataFile(
                staff: [],
                suspects: ["용의자 A", "용의자 B", "용의자 C", "용의자 D"],
                statuses: ["대기중", "이동중", "휴식중", "탐문 수사중", "아지트 수색중", "취조중", "구속중", "검문소 설치중"],
                speedNames: ["최저속", "저속", "표준1", "표준2", "고속", "최고속"],
                speedMultipliers: [2, 4, 5, 10, 20, 40],
                speedTable: nil,
                about: "파노라마 탐정게임 괴도 Q\nCopyright (C) 1995 by FlipFlop",
                credits: []
            )
        }
    }
}

// MARK: - 저장 슬롯

struct SavedGame: Codable {
    var scenarioIndex: Int
    var scenarioTitle: String
    var savedAt: Date
    var state: GameSnapshot
}

struct SlotSummary {
    let slot: Int
    let title: String
    let remainingText: String
    let dateText: String
    let scenarioIndex: Int
}

enum SaveManager {
    static let slotCount = 3

    private static var directory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("saves", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func url(slot: Int) -> URL {
        directory.appendingPathComponent("slot\(slot).json")
    }

    static func save(snapshot: GameSnapshot, scenarioIndex: Int, scenarioTitle: String, slot: Int) -> Bool {
        let saved = SavedGame(scenarioIndex: scenarioIndex, scenarioTitle: scenarioTitle, savedAt: Date(), state: snapshot)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        guard let raw = try? encoder.encode(saved) else { return false }
        do {
            try raw.write(to: url(slot: slot), options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func load(slot: Int) -> SavedGame? {
        guard let raw = try? Data(contentsOf: url(slot: slot)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(SavedGame.self, from: raw)
    }

    static func delete(slot: Int) {
        try? FileManager.default.removeItem(at: url(slot: slot))
    }

    static func summary(slot: Int) -> SlotSummary? {
        guard let g = load(slot: slot) else { return nil }
        let f = DateFormatter()
        f.dateFormat = "yyyy.MM.dd HH:mm"
        let sec = g.state.remainingSeconds
        let d = sec / 86400, h = (sec % 86400) / 3600, m = (sec % 3600) / 60
        return SlotSummary(slot: slot, title: g.scenarioTitle,
                           remainingText: "제 \(d)일 \(h)시간 \(m)분 남음",
                           dateText: f.string(from: g.savedAt),
                           scenarioIndex: g.scenarioIndex)
    }

    /// 가장 최근에 저장된 슬롯 (타이틀의 "이어하기"용)
    static func latest() -> (slot: Int, saved: SavedGame)? {
        var best: (Int, SavedGame)?
        for s in 1...slotCount {
            if let g = load(slot: s) {
                if best == nil || g.savedAt > best!.1.savedAt { best = (s, g) }
            }
        }
        return best
    }
}

// MARK: - 원작 ACT 팔레트 페이드 단계 (DET.EXE seg40:0x5e1 / seg39:0x2b2 / autodata 0x1a·0x2e·0x41)

/// `palette_fades.json` — 17개 ACT 팔레트(768B VGA) 휘도에서 산출한 단계별 "어두움"(0=원본, 1=완전 검정).
struct PaletteFadeData: Codable {
    struct Stage: Codable { let act: String; let luminance: Double; let darkness: Double? }
    struct Luminance: Codable { let act: String; let luminance: Double }
    let title: [Stage]      // OPENPAL0 → OPENPAL1 → OPENPAL2 (타이틀 페이드 인 3단계)
    let ending: [Stage]     // ENDMSG1 → … → ENDMSG6 (엔딩 메시지 페이드 6단계)
    let map: [Stage]        // DET_00(밝음) … DET_03(어두움) 지도 명도 변주
    let flash: Luminance    // MPWHITE 전백 플래시
    let black: Luminance    // BLACK 전흑
    let endingBase: Luminance
}

enum PaletteFade {
    static let data: PaletteFadeData? = {
        guard let url = Bundle.main.url(forResource: "palette_fades", withExtension: "json"),
              let raw = try? Data(contentsOf: url),
              let d = try? JSONDecoder().decode(PaletteFadeData.self, from: raw) else { return nil }
        return d
    }()
    /// 타이틀 페이드 인 검정 오버레이 불투명도(단계별). 데이터가 없으면 고전적 3단계 값.
    static var titleDarkness: [Double] {
        let v = (data?.title ?? []).compactMap { $0.darkness }
        return v.isEmpty ? [0.50, 0.03, 0.0] : v
    }
    /// 엔딩 메시지 페이드 검정 오버레이 불투명도.
    static var endingDarkness: [Double] {
        let v = (data?.ending ?? []).compactMap { $0.darkness }
        return v.isEmpty ? [0.21, 0.17, 0.13, 0.08, 0.04, 0.0] : v
    }
    /// 모달(대화·기능 메뉴·이벤트) 열림 시 지도 어둡기 — 원작 DET_03(지도 팔레트 최저 명도) 기준.
    static var mapDim: Double {
        if let v = data?.map.last?.darkness { return v }
        return 0.124
    }
    /// 단계 수 기준 보간(애니메이션용).
    static func step(_ arr: [Double], _ i: Int) -> Double {
        guard !arr.isEmpty else { return 0 }
        return arr[min(max(i, 0), arr.count - 1)]
    }
}
