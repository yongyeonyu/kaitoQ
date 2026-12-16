import Foundation

/// 원작 `DET.EXE` 문자열 테이블에서 추출한 대사/메시지 블록(`detlines.json`)을 조회한다.
///
/// - 블록 번호는 원작 문자열 ID의 기준값(예: 1600 = 도착 인사 5등급×14변형).
/// - `%1`(형사), `%2`(방향), `%3`(동료), `%4`(부하), `%5`(장소), `%7`(지역/방향), `%8`(장소) 치환자를 지원한다.
enum Dialogue {
    private static let table: [String: [String]] = {
        guard let url = Bundle.main.url(forResource: "detlines", withExtension: "json"),
              let raw = try? Data(contentsOf: url),
              let obj = try? JSONDecoder().decode([String: [String]].self, from: raw) else {
            return [:]
        }
        return obj
    }()

    /// 문자열 치환자(%1..%8)를 인자로 바꾼다.
    static func format(_ s: String, _ args: [String: String]) -> String {
        guard !args.isEmpty else { return s }
        var out = s
        for k in args.keys.sorted(by: { $0.count > $1.count }) {
            out = out.replacingOccurrences(of: "%\(k)", with: args[k] ?? "")
        }
        return out
    }

    static func lines(_ base: Int) -> [String] {
        table[String(base)] ?? []
    }

    /// 블록에서 무작위 변형을 고른다. 블록이 없으면 `fallback`.
    static func pick(_ base: Int, _ args: [String: String] = [:], fallback: String = "") -> String {
        let arr = lines(base).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let s = arr.randomElement() else { return fallback }
        return format(s, args)
    }

    /// 5등급×14변형 블록(1600 도착, 6000 잡담, 6900 승리)에서 등급·변형을 골라 뽑는다.
    static func tiered(_ base: Int, tier: Int, _ args: [String: String] = [:], fallback: String = "") -> String {
        let arr = lines(base)
        guard arr.count >= 14 else { return pick(base, args, fallback: fallback) }
        let groups = max(1, arr.count / 14)
        let g = min(max(tier, 0), groups - 1)
        var pool: [String] = []
        for v in 0..<14 {
            let s = arr[g * 14 + v]
            if !s.trimmingCharacters(in: .whitespaces).isEmpty { pool.append(s) }
        }
        guard let s = pool.randomElement() else { return fallback }
        return format(s, args)
    }

    /// 체력(0...100)으로 도착 인사 등급(0 최상 ~ 4 한계)을 정한다.
    static func staminaTier(_ stamina: Double) -> Int {
        if stamina >= 80 { return 0 }
        if stamina >= 58 { return 1 }
        if stamina >= 36 { return 2 }
        if stamina >= 18 { return 3 }
        return 4
    }

    /// 승리 대사 등급: 남은 체력이 많을수록 상위 등급.
    static func victoryTier(_ stamina: Double) -> Int {
        staminaTier(stamina)
    }

    // MARK: - 미사용 문자열 테이블 배선 (원작 DET.EXE 0x8006)

    /// 단일 메시지 블록(예: 7140·7460·61204)을 조회한다. 비어 있으면 `fallback`.
    static func message(_ id: Int, _ args: [String: String] = [:], fallback: String = "") -> String {
        let arr = lines(id).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard let s = arr.first else { return format(fallback, args) }
        return format(s, args)
    }

    /// 원작 앱/문서 제목(문자열 ID 2).
    static var appTitle: String {
        message(2, fallback: "파노라마 탐정게임 괴도Q\n괴도Q\nDET DOCUMENT")
    }

    /// 원작 호칭/애칭 테이블(1014..1048)의 비어 있지 않은 항목.
    static var addresses: [String] {
        lines(1014).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// 원작 명령 설명(32768..32787) — 기능 메뉴·저장/로드 패널 힌트.
    static func commandHint(_ id: Int, fallback: String = "") -> String {
        let arr = lines(32768)
        let idx = id - 32768
        guard idx >= 0, idx < arr.count, !arr[idx].isEmpty else { return fallback }
        return arr[idx]
    }

    /// 원작 시스템 메시지(61204..61216).
    static func systemMessage(_ id: Int, fallback: String = "") -> String {
        let arr = lines(61204)
        let idx = id - 61204
        guard idx >= 0, idx < arr.count, !arr[idx].isEmpty else { return fallback }
        return arr[idx]
    }

    /// 원작 명령 승낙 대사(1500 블록: 7명 × 2변형). `seg18:0x168e` — 등급(tier) < 4 이면 `1500 + 2×형사 + rand%2`.
    /// (1114 블록은 거부·인사가 섞인 혼합 블록이므로 승낙 대사로 쓰지 않는다.)
    static func ack(staff: Int? = nil, fallback: String = "알겠습니다.") -> String {
        if let s = staff { return staffPair(1500, staff: s, fallback: fallback) }
        return pick(1500, fallback: fallback)
    }

    /// 원작 거부 대사(1250 블록: 7명 × 2변형). `seg18:0x168e` — 등급(tier) ≥ 4 이면 `1250 + 2×형사 + rand%2`.
    static func refusalLine(staff: Int, fallback: String = "보스, 너무 힘들어서 이일은 할수 없습니다.") -> String {
        staffPair(1250, staff: staff, fallback: fallback)
    }

    /// 원작 형사별 2변형 블록 조회: `base + 2×형사 + rand%2` (seg18:0x168e, seg11:0x26c7 계열과 동일한 인덱싱).
    static func staffPair(_ base: Int, staff: Int, _ args: [String: String] = [:], fallback: String = "") -> String {
        let arr = lines(base)
        let s = min(max(staff, 0), 6)
        let idx = s * 2 + Int.random(in: 0..<2)
        guard idx < arr.count, !arr[idx].trimmingCharacters(in: .whitespaces).isEmpty else {
            return pick(base, args, fallback: fallback)
        }
        return format(arr[idx], args)
    }

    /// 원작 형사별 컨디션 대사(5700 블록: 7명 × 5등급 × 2변형 = 평면 70줄).
    /// 인덱스 = 형사번호×10 + 등급×2 + 변형. 같은 체력에서는 같은 변형을 유지한다.
    static func conditionLine(staff: Int, stamina: Double) -> String {
        let arr = lines(5700)
        let tier = min(max(staminaTier(stamina), 0), 4)
        let base = min(max(staff, 0), 6) * 10 + tier * 2
        guard base + 1 < arr.count else { return "" }
        let pool = [arr[base], arr[base + 1]].filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !pool.isEmpty else { return "" }
        return pool[abs(Int(stamina)) % pool.count]
    }

    // MARK: - 원작 형사 피로 게이지 (DET.EXE CStaff: timer3[0] = 게이지 상한 ms)

    /// seg54:0x1a86 — 게이지(ms)/상한(ms)을 0..255 로 환산한다. 정수 연산 순서를 원작과 동일하게 유지한다.
    /// `R = floor(gauge·1024 / floor(max·1024/255))`
    static func fatigueRaw(_ gaugeMs: Double, _ maxMs: Double) -> Int {
        guard maxMs > 0 else { return 0 }
        let g = min(max(gaugeMs, 0), maxMs)
        let denom = Int((maxMs * 1024).rounded(.down)) / 255
        guard denom > 0 else { return 0 }
        return min(255, Int((g * 1024).rounded(.down)) / denom)
    }

    /// seg54:0x2ae8 — 피로 레벨 0...9. `floor(R·1024 / 0x6666(26214))`
    static func fatigueLevel(_ gaugeMs: Double, _ maxMs: Double) -> Int {
        let r = fatigueRaw(gaugeMs, maxMs)
        return min(9, (r * 1024) / 26214)
    }

    /// seg54:0x1636 — 컨디션 등급 0...4. `floor(R·1024 / 0xcccc(52428))`
    static func fatigueTier(_ gaugeMs: Double, _ maxMs: Double) -> Int {
        let r = fatigueRaw(gaugeMs, maxMs)
        return min(4, (r * 1024) / 52428)
    }

    /// seg11:0x2000~0x200c — 원작 도착 인사 등급 0...9. `floor(R·10 / 256)`
    /// (도착 대사 1600 블록은 `1600 + 10×형사 + 이 값` 으로 인덱싱한다).
    static func fatigueGrade(_ gaugeMs: Double, _ maxMs: Double) -> Int {
        let r = fatigueRaw(gaugeMs, maxMs)
        return min(9, (r * 10) / 256)
    }

    /// 70줄 블록(7명×10변형)의 원작 인덱싱 `base + 10×형사 + 변형(0..9)`.
    /// 도착 인사 1600(등급 고정)·승리 대사 6900(rand%10)·잡담 6000(rand%10)이 이 형식이다.
    static func staffVariant10(_ base: Int, staff: Int, variant: Int, _ args: [String: String] = [:], fallback: String = "") -> String {
        let arr = lines(base)
        let s = min(max(staff, 0), 6)
        let v = min(max(variant, 0), 9)
        let idx = s * 10 + v
        guard idx < arr.count, !arr[idx].trimmingCharacters(in: .whitespaces).isEmpty else { return format(fallback, args) }
        return format(arr[idx], args)
    }

    /// 도착 인사(1600 블록): `1600 + 10×형사 + fatigueGrade` (seg11:0x2000).
    static func arrivalLine(staff: Int, grade: Int, _ args: [String: String] = [:], fallback: String = "") -> String {
        staffVariant10(1600, staff: staff, variant: grade, args, fallback: fallback)
    }

    /// 승리 대사(6900 블록): `6900 + 10×형사 + rand%10` (seg11:0x888a~0x889e).
    static func victoryLine(staff: Int, fallback: String = "") -> String {
        staffVariant10(6900, staff: staff, variant: Int.random(in: 0..<10), fallback: fallback)
    }

    /// 형사 잡담(6000 블록): `6000 + 10×형사 + rand%10` (seg11:0x7e8c~0x7ea3).
    static func chatterLine(staff: Int, fallback: String = "") -> String {
        staffVariant10(6000, staff: staff, variant: Int.random(in: 0..<10), fallback: fallback)
    }

    /// 휴식 완료(2300 블록): `2300 + 2×형사 + rand%2` (seg11:0x6dfc~0x6e16).
    static func restDoneLine(staff: Int, fallback: String = "보스, 피로가 다 풀렸습니다. 문제없습니다.") -> String {
        staffPair(2300, staff: staff, fallback: fallback)
    }

    /// 5700 블록 컨디션 대사: `5700 + 10×형사 + 2×등급 + 변형` (seg18:0x1313).
    static func fatigueConditionLine(staff: Int, tier: Int, variant: Int? = nil) -> String {
        let arr = lines(5700)
        let s = min(max(staff, 0), 6)
        let t = min(max(tier, 0), 4)
        let v = variant ?? Int.random(in: 0..<2)
        let idx = s * 10 + t * 2 + (v & 1)
        guard idx < arr.count else { return "" }
        return arr[idx]
    }

    /// 자율 발언 블록(1200 잡담 / 2000·2100·2200 피로 호소): `base + 2×형사 + 변형` (seg11:0x26c7·0x1979·0x19e7·0x1a5b).
    static func staffRemarkLine(base: Int, staff: Int, variant: Int? = nil) -> String {
        let arr = lines(base)
        let s = min(max(staff, 0), 6)
        let v = variant ?? Int.random(in: 0..<2)
        let idx = s * 2 + (v & 1)
        guard idx < arr.count else { return "" }
        return arr[idx]
    }
}
