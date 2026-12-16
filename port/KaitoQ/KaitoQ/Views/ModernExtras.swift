import SwiftUI
import UIKit
import Combine

// MARK: - 괴도Q 얼굴 애니메이션 (FACE80~82, 원작 3프레임)

struct QFaceView: View {
    var width: CGFloat = 110
    @State private var idx = 0
    private let timer = Timer.publish(every: 0.9, on: .main, in: .common).autoconnect()

    var body: some View {
        Image(uiImage: AssetLoader.uiImage("FACE8\(idx)") ?? UIImage())
            .resizable().interpolation(.high).scaledToFit()
            .frame(width: width)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
            .onReceive(timer) { _ in
                withAnimation(.easeInOut(duration: 0.2)) { idx = (idx + 1) % 3 }
            }
    }
}

// MARK: - 공유 시트 (EPS/BMP 내보내기)

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - 원작 [기능] 메뉴 (DET.EXE 메뉴 리소스 0x8004 트리 그대로)

struct FeatureMenuView: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine
    var compact: Bool = false
    @State private var shareItem: ShareItem?
    @State private var status: String?
    @State private var showAbout = false
    @State private var showStrings = false
    @State private var showDialogs = false
    /// 원작 DET.EXE 아이콘(MFCICON 0x8001)을 iOS 대체 앱 아이콘으로 적용한 상태.
    @State private var retroIcon: Bool = AppIconSwitcher.isRetro
    /// 원작 명령 설명(문자열 32768..32787) — 마지막으로 누른 항목의 설명을 하단에 표시.
    @State private var hint: String = Dialogue.commandHint(32768, fallback: "새로운 게임 시작")

    /// 원작 메뉴 리소스의 게임 속도 단축키(Ctrl+1..6)와 명령 ID(0x8005..0x800a).
    private static let speedShortcuts: [String] = ["1", "2", "3", "4", "5", "6"]

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { model.showFeatureMenu = false }
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "기능(&F) — 원작 메뉴")
                    VStack(alignment: .leading, spacing: 7) {
                        Text("원작 [기능(&F)] 메뉴 구조: 게임 속도(&G) · 음악(&M) · 효과음(&S) · 수사판 표시(&C) · 괴도 Q에 대하여(&A)")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(Theme.sub.opacity(0.85))
                            .fixedSize(horizontal: false, vertical: true)
                        Text("키보드 단축키(원작 0x8009): ^1~^6 속도 · ^⇧0~6 형사 선택 · ^⇧N 연결 번호 · ^Q 괴도 표시 · ^L/^S 불러오기·저장 · ^M EPS · ^N 새 게임")
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(Theme.sub.opacity(0.65))
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 4) {
                            Text("원작 명령 설명")
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                .foregroundColor(Theme.accent.opacity(0.9))
                            Text(hint)
                                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(Theme.text.opacity(0.85))
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.05)))

                        // 게임 속도(&G) — 최저속(Ctrl+1) .. 최고속(Ctrl+6)
                        HStack(spacing: 4) {
                            Text("게임 속도(&G)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundColor(Theme.accent)
                            Spacer(minLength: 2)
                            Text("Ctrl+1…6 · \(model.speedDetail)")
                                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(Theme.sub.opacity(0.75))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        HStack(spacing: 4) {
                            ForEach(Array(model.librarySpeedNames.enumerated()), id: \.offset) { idx, name in
                                let on = model.speedIndex == idx
                                Button {
                                    model.setSpeed(idx)
                                    hint = Dialogue.commandHint(32773 + idx, fallback: hint)
                                    audio.playSFX("KAN")
                                } label: {
                                    VStack(spacing: 1) {
                                        Text(name)
                                            .font(.system(size: 10, weight: .bold, design: .rounded))
                                            .foregroundColor(on ? Theme.accent : Theme.text)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.6)
                                        Text("^\(Self.speedShortcuts[min(idx, Self.speedShortcuts.count - 1)])")
                                            .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                                            .foregroundColor(Theme.sub.opacity(0.7))
                                    }
                                    .padding(.horizontal, 2)
                                    .padding(.vertical, 4)
                                    .frame(maxWidth: .infinity, minHeight: compact ? 34 : 32)
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? Theme.controlHi : Theme.control))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(on ? Theme.accent.opacity(0.8) : Theme.stroke, lineWidth: 1))
                                }
                                .buttonStyle(PressScaleStyle())
                                .keyboardShortcut(KeyEquivalent(Character(Self.speedShortcuts[min(idx, Self.speedShortcuts.count - 1)])), modifiers: .control)
                            }
                        }

                        // 음악(&M) / 효과음(&S)
                        HStack(spacing: 6) {
                            WinButton(title: "음악(&M) — \(audio.musicEnabled ? "ON" : "OFF")",
                                      fontSize: 11, highlight: audio.musicEnabled, minHeight: compact ? 34 : 0) {
                                audio.musicEnabled.toggle()
                                hint = Dialogue.commandHint(32786, fallback: hint)
                                audio.playSFX("KAN")
                            }
                            WinButton(title: "효과음(&S) — \(audio.sfxEnabled ? "ON" : "OFF")",
                                      fontSize: 11, highlight: audio.sfxEnabled, minHeight: compact ? 34 : 0) {
                                audio.sfxEnabled.toggle()
                                hint = Dialogue.commandHint(32787, fallback: hint)
                                audio.playSFX("KAN")
                            }
                        }

                        // 수사판 표시(&C) — 원작에서는 '연결 번호 표시'
                        WinButton(title: "수사판 표시(&C) · 연결 번호 표시 — \(model.showLinkNumbers ? "ON" : "OFF")",
                                  fontSize: 11, highlight: model.showLinkNumbers, minHeight: compact ? 34 : 0) {
                            model.showLinkNumbers.toggle()
                            hint = Dialogue.commandHint(32779, fallback: hint)
                            audio.playSFX("KAN")
                        }
                        // 원작 명령 32784 '괴도 표시 바꿈'(Ctrl+Q): Q 마커를 핀 ↔ 얼굴(FACE80) 전환
                        WinButton(title: "괴도 표시 바꿈(^Q) — \(model.qFaceMarker ? "얼굴 아이콘" : "기본 핀")",
                                  fontSize: 11, highlight: model.qFaceMarker, minHeight: compact ? 34 : 0) {
                            model.toggleQMarker()
                            hint = Dialogue.commandHint(32784, fallback: hint)
                            audio.playSFX("KAN")
                        }

                        // MFC 크롬 활용: 원작 DET.EXE 아이콘(0x8001)을 iOS 대체 앱 아이콘으로 전환
                        WinButton(title: "홈 화면 아이콘 — \(retroIcon ? "원작 EXE Q" : "원작 박스아트")",
                                  fontSize: 11, highlight: retroIcon, minHeight: compact ? 34 : 0) {
                            let next = !retroIcon
                            AppIconSwitcher.setRetro(next) { _ in retroIcon = next }
                            hint = "원작 DET.EXE 아이콘(MFCICON 0x8001)을 홈 화면 아이콘으로 씁니다."
                            audio.playSFX("KAN")
                        }

                        HStack(spacing: 6) {
                            WinButton(title: "게임 데이타 EPS 파일 작성 (^M)", fontSize: 10.5, minHeight: compact ? 32 : 0) {
                                hint = Dialogue.commandHint(32772, fallback: hint)
                                audio.playSFX("KAN")
                                if let url = ExportManager.writeEPS(model: model) {
                                    shareItem = ShareItem(url: url)
                                    status = "EPS 저장 완료: \(url.lastPathComponent)"
                                } else {
                                    status = "EPS 파일 작성 실패"
                                }
                            }
                            WinButton(title: "Map OffScreen BMP 저장", fontSize: 10.5, minHeight: compact ? 32 : 0) {
                                hint = Dialogue.commandHint(32781, fallback: hint)
                                audio.playSFX("KAN")
                                if let url = ExportManager.writeMapBMP(model: model) {
                                    shareItem = ShareItem(url: url)
                                    status = "BMP 저장 완료: \(url.lastPathComponent)"
                                } else {
                                    status = "BMP 파일 저장 실패"
                                }
                            }
                        }
                        if let s = status {
                            Text(s)
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(Theme.accent)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(spacing: 6) {
                            WinButton(title: "괴도 Q에 대하여(&A)...", fontSize: 11, minHeight: compact ? 32 : 0) {
                                audio.playSFX("KAN")
                                showAbout = true
                            }
                            WinButton(title: "원작 문자열 보관함", fontSize: 10.5, minHeight: compact ? 32 : 0) {
                                audio.playSFX("OPEN")
                                showStrings = true
                            }
                            WinButton(title: "원작 다이얼로그", fontSize: 10.5, minHeight: compact ? 32 : 0) {
                                audio.playSFX("OPEN")
                                showDialogs = true
                            }
                            WinButton(title: "닫기", fontSize: 11, highlight: true, minHeight: compact ? 32 : 0) {
                                model.showFeatureMenu = false
                            }
                        }
                    }
                    .padding(10)
                }
            }
            .frame(width: compact ? 420 : 440)

            if showAbout {
                AboutBoxView(compact: compact) { showAbout = false }
            }
            if showStrings {
                OriginalStringsView(compact: compact) { showStrings = false }
            }
            if showDialogs {
                OriginalDialogsView(compact: compact) { showDialogs = false }
            }
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .onAppear {
            let env = ProcessInfo.processInfo.environment
            let dbg = env["KAITOQ_DEBUG"]
            if dbg == "about" { showAbout = true }
            if dbg == "strings" { showStrings = true }
            if dbg == "dialogs" { showDialogs = true }
        }
    }
}

/// 원작 DET.EXE 아이콘(MFCICON 0x8001: 검은 실루엣 + 노란 Q)을 iOS 대체 앱 아이콘(AppIconRetro)으로 전환한다.
/// Info.plist의 CFBundleAlternateIcons는 에셋 카탈로그의 ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES로 생성된다.
enum AppIconSwitcher {
    static let retroName = "AppIconRetro"
    private static let key = "kaitoq_retro_icon"
    static var isRetro: Bool { UserDefaults.standard.bool(forKey: key) }

    /// print는 simctl 콘솔 캡처가 불안정하므로 NSLog(통합 로그) + Documents/icon_switch.txt 파일에도 남긴다.
    private static func log(_ msg: String) {
        print(msg)
        NSLog("%@", msg)
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let url = dir.appendingPathComponent("icon_switch.txt")
        let line = msg + "\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(Data(line.utf8))
            try? h.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    static func setRetro(_ on: Bool, completion: ((Error?) -> Void)? = nil) {
        UserDefaults.standard.set(on, forKey: key)
        let app = UIApplication.shared
        guard app.supportsAlternateIcons else {
            log("[ICON] alternate icons unsupported")
            completion?(nil)
            return
        }
        let target: String? = on ? retroName : nil
        if app.alternateIconName == target {
            log("[ICON] alternate icon already \(target ?? "primary")")
            completion?(nil)
            return
        }
        log("[ICON] request alternate icon -> \(target ?? "primary") current=\(app.alternateIconName ?? "primary") state=\(app.applicationState.rawValue)")
        app.setAlternateIconName(target) { err in
            // 시스템 확인 알림('아이콘을 변경했습니다')을 확인하면 완료 핸들러가 호출된다.
            // 알림이 취소/종료로 핸들러가 3072(NSUserCancelledError)를 받아도 실제 아이콘은 이미 바뀌어 있을 수 있어 상태를 재확인한다.
            let actual = app.alternateIconName
            let ok = err == nil || actual == target
            log("[ICON] alternate icon -> \(on ? retroName : "primary") err=\(String(describing: err)) now=\(actual ?? "primary") ok=\(ok)")
            DispatchQueue.main.async { completion?(ok ? nil : err) }
        }
    }
}

/// 원작 다이얼로그 32868 '괴도Q에 대하여' + VS_VERSIONINFO(DET MFC Application 1.0.010).
struct AboutBoxView: View {
    var compact: Bool = false
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { onClose() }
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "괴도Q에 대하여(&A)...")
                    VStack(spacing: 8) {
                        Text("파노라마 탐정게임 괴도 Q")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundColor(Theme.text)
                        Text("Copyright (C) 1995 by FlipFlop")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundColor(Theme.sub)
                        Text("DET MFC Application 1.0.010\nWindows 3.1 / Win16 NE 실행 파일\n원작: FlipFlop / News1 / ASCII")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(Theme.sub.opacity(0.8))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        WinButton(title: "OK", fontSize: 11, highlight: true, minHeight: compact ? 32 : 0) { onClose() }
                            .frame(width: 120)
                    }
                    .padding(14)
                }
            }
            .frame(width: compact ? 300 : 330)
        }
    }
}

/// 원작 문자열 테이블(0x8006) 보관함 — 호칭/애칭(1014..1048), 시스템 메시지(61204..61216), 미배선 보고 메시지(7430), MFC 프레임워크 문자열 84.
struct OriginalStringsView: View {
    var compact: Bool = false
    let onClose: () -> Void

    private struct MfcFile: Codable {
        struct Item: Codable, Identifiable { let id: Int; let text: String }
        let count: Int
        let strings: [Item]
    }
    private static let mfcStrings: [MfcFile.Item] = {
        guard let url = Bundle.main.url(forResource: "mfc_strings", withExtension: "json"),
              let raw = try? Data(contentsOf: url),
              let f = try? JSONDecoder().decode(MfcFile.self, from: raw) else { return [] }
        return f.strings
    }()
    @State private var showMfc = false

    private var systemLines: [(Int, String)] {
        (61204...61216).compactMap { id in
            let s = Dialogue.systemMessage(id)
            return s.isEmpty ? nil : (id, s)
        }
    }

    private var reportLines: [(Int, String)] {
        [7430].compactMap { id in
            let s = Dialogue.message(id)
            return s.isEmpty ? nil : (id, s)
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { onClose() }
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "원작 문자열 보관함 — 호칭 · 시스템 메시지 · MFC 문자열")
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                section("시스템 메시지 (61204~61216)", systemLines)
                                section("보고 메시지 (7430)", reportLines)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("호칭/애칭 (1014~1048, \(Dialogue.addresses.count)개)")
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundColor(Theme.accent)
                                    Text(Dialogue.addresses.joined(separator: " · "))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundColor(Theme.text)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                mfcSection.id("mfc")
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: compact ? 230 : 280)
                        .onAppear {
                            if ProcessInfo.processInfo.environment["KAITOQ_MFC"] != nil {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { proxy.scrollTo("mfc", anchor: .top) }
                            }
                        }
                    }
                    WinButton(title: "닫기", fontSize: 11, highlight: true, minHeight: compact ? 30 : 0) { onClose() }
                        .frame(width: 100)
                        .padding(.bottom, 10)
                }
            }
            .frame(width: compact ? 420 : 460)
        }
        .onAppear {
            if ProcessInfo.processInfo.environment["KAITOQ_MFC"] != nil { showMfc = true }
        }
    }

    /// MFC 프레임워크 문자열 84개(툴바·상태바·파일 대화상자·문서 템플릿) — 게임 로직 미사용, 원문 보존.
    @ViewBuilder
    private var mfcSection: some View {
        Button(action: { showMfc.toggle() }) {
            HStack(spacing: 4) {
                Text("MFC 프레임워크 문자열 (\(Self.mfcStrings.count)개)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.accent)
                Text(showMfc ? "접기 ▲" : "펼치기 ▼")
                    .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.sub.opacity(0.8))
            }
        }.buttonStyle(.plain)
        if showMfc {
            Text("툴바·상태바·파일 대화상자·문서 템플릿 등 MFC 프레임워크가 사용하는 문자열 — 게임 플레이에는 쓰이지 않는다.")
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(Theme.sub.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            section("", Self.mfcStrings.map { ($0.id, $0.text) })
        }
    }

    private func section(_ title: String, _ items: [(Int, String)]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(Theme.accent)
            ForEach(items, id: \.0) { id, s in
                HStack(alignment: .top, spacing: 6) {
                    Text("\(id)")
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.sub.opacity(0.65))
                        .frame(width: 34, alignment: .leading)
                    Text(s)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: - 원작 자료실 (원본 RPD 그래픽 갤러리)

struct AssetGroup: Identifiable {
    let title: String
    let names: [String]
    var id: String { title }
}

struct OriginalAssetsView: View {
    let onClose: () -> Void

    private static let groups: [AssetGroup] = [
        AssetGroup(title: "타이틀·엔딩", names: ["ALWHEAD", "ASCII", "ENDBAL", "ENDBG", "ENDCONT", "ENDMSG", "FLIPFLOP", "TITLE", "T_BUT", "WALL"]),
        AssetGroup(title: "형사·인물", names: ["FACE00", "FACE01", "FACE02", "FACE03", "FACE03Z", "FACE04", "FACE10", "FACE11", "FACE12", "FACE13", "FACE13Z", "FACE14", "FACE20", "FACE21", "FACE22", "FACE23", "FACE23Z", "FACE24", "FACE30", "FACE31", "FACE32", "FACE33", "FACE33Z", "FACE34", "FACE40", "FACE41", "FACE42", "FACE43", "FACE43Z", "FACE44", "FACE50", "FACE51", "FACE52", "FACE53", "FACE53Z", "FACE54", "FACE60", "FACE61", "FACE62", "FACE63", "FACE63Z", "FACE64", "FACE80", "FACE81", "FACE82", "FACERIGT", "STAFF01", "STFBAL1", "STFBAL1R", "STFBAL2", "STFBAL2R", "STFNAME"]),
        AssetGroup(title: "이벤트 일러스트", names: ["EVENT01", "EVENT02", "EVENT03", "EVENT04", "EVENT05", "EVENT06", "EVENT07", "EVENT08", "EVENT09", "EVENT10", "EVENT11", "EVENT12", "EVENT13", "EVENT14", "EVENT15", "EVENT16", "GAMEOVER"]),
        AssetGroup(title: "원작 UI 스프라이트", names: ["BALYES", "BTNBAL", "BTNCTRL", "BTNPOL", "BTNSTF", "BTNTAKU", "CLKBK", "CNCTCURS", "CNTDOWN", "CREDIT", "DAYS", "DLGABOUT", "DLGCOMBG", "DLGIMARK", "DLGPOLCM", "DLGPOLMK", "DLGQMK", "DLGSLCT", "DLGTAKU", "DLGWORD", "IMARK", "KAN", "KOKOBAL1", "KOKOBAL2", "LHAND", "MVCHIP", "NEWS", "RADARL1", "RADARL2", "SHAND", "TSCALE"]),
        AssetGroup(title: "지역 지도·마스크", names: ["MP01INF", "MP01INFO", "MP01MSKR", "MP01MSKS", "MP01MSKT", "MP01SAT", "MP02INF", "MP02INFO", "MP02MSKR", "MP02MSKS", "MP02MSKT", "MP02SAT", "MP03INF", "MP03INFO", "MP03MSKR", "MP03MSKS", "MP03MSKT", "MP03SAT", "MP04INF", "MP04INFO", "MP04MSKR", "MP04MSKS", "MP04MSKT", "MP04SAT", "MP05INF", "MP05INFO", "MP05MSKR", "MP05MSKS", "MP05MSKT", "MP05SAT"]),
        AssetGroup(title: "MFC 크롬 — DET.EXE NE 리소스 (툴바 비트맵 8 · 커서 27 · 아이콘 1)", names: Self.chromeNames)
    ]

    /// DET.EXE RT_BITMAP(0x8002) 8종 + RT_CURSOR(0x8001) 27종 + RT_ICON(0x8003) 1종 → work/re/gen_chrome.py 추출 PNG(×3 최근접 확대).
    static let chromeNames: [String] = {
        let bmp = ["8002", "809c", "f90d", "f90e", "f90f", "f910", "f911", "f912"].map { "MFCBMP_\($0)" }
        let cur = (0x8002...0x801c).map { String(format: "MFCCUR_%04x", $0) }
        return bmp + cur + ["MFCICON_8001"]
    }()

    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 8)]

    var body: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture { onClose() }
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "원작 자료실 — 원본 그래픽 \(Self.groups.reduce(0) { $0 + $1.names.count })종 (RPD 140 · MFC 크롬 \(Self.chromeNames.count))")
                    ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Self.groups) { g in
                                Text(g.title)
                                    .id(g.title)
                                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                    .foregroundColor(Theme.accent)
                                LazyVGrid(columns: columns, spacing: 8) {
                                    ForEach(g.names, id: \.self) { name in
                                        VStack(spacing: 3) {
                                            Image(uiImage: AssetLoader.uiImage(name) ?? UIImage())
                                                .resizable().interpolation(.high).scaledToFit()
                                                .frame(height: 56)
                                                .frame(maxWidth: .infinity)
                                                .padding(4)
                                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.05)))
                                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.stroke, lineWidth: 0.8))
                                            Text(name)
                                                .font(.system(size: 8, weight: .semibold, design: .monospaced))
                                                .foregroundColor(Theme.sub.opacity(0.8))
                                                .lineLimit(1)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(10)
                    }
                    .frame(maxHeight: 330)
                    .onAppear {
                        if ProcessInfo.processInfo.environment["KAITOQ_GALLERY"] == "chrome", let last = Self.groups.last {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { proxy.scrollTo(last.title, anchor: .top) }
                        }
                    }
                    }
                    WinButton(title: "닫기", fontSize: 12, highlight: true, minHeight: 34) { onClose() }
                        .frame(width: 120)
                        .padding(.vertical, 8)
                }
            }
            .frame(maxWidth: 640)
            .padding(.horizontal, 20)
        }
    }
}

// MARK: - 원작 다이얼로그 템플릿 (DET.EXE 0x8005 → orig_dialogs.json)

struct OrigDialogFile: Codable {
    struct Item: Codable, Identifiable {
        let ctrlId: Int?
        let cls: String
        let x: Int
        let y: Int
        let cx: Int
        let cy: Int
        let style: Int
        let text: String
        var id: String { "\(cls)-\(x)-\(y)-\(cx)-\(cy)-\(text.prefix(8))" }
        enum CodingKeys: String, CodingKey { case ctrlId = "id", cls, x, y, cx, cy, style, text }
    }
    struct Dialog: Codable, Identifiable {
        let id: Int
        let title: String
        let x: Int
        let y: Int
        let cx: Int
        let cy: Int
        let items: [Item]
    }
    let dluToPx: Double
    let dialogs: [Dialog]
}

enum OrigDialogs {
    static let data: OrigDialogFile? = {
        guard let url = Bundle.main.url(forResource: "orig_dialogs", withExtension: "json"),
              let raw = try? Data(contentsOf: url),
              let d = try? JSONDecoder().decode(OrigDialogFile.self, from: raw) else { return nil }
        return d
    }()
    static var list: [OrigDialogFile.Dialog] { data?.dialogs ?? [] }
    /// 10pt 굴림 기준 1 DLU = 2px (Win16 MulDiv(dlu, baseUnitX, 4), baseUnitX=8).
    static let dlu: CGFloat = 2.0
}

/// DET.EXE 다이얼로그 템플릿(DLGTEMPLATE)을 원작 좌표 그대로 그리는 Win95 풍 박스.
struct OriginalDialogView: View {
    let dialog: OrigDialogFile.Dialog
    var onButton: ((OrigDialogFile.Item) -> Void)? = nil
    private let s = OrigDialogs.dlu

    var body: some View {
        let w = CGFloat(dialog.cx) * s
        let h = CGFloat(dialog.cy) * s
        ZStack(alignment: .topLeading) {
            Color(red: 0.78, green: 0.78, blue: 0.78)
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Text(dialog.title)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
                .frame(width: w - 4, height: 18)
                .background(LinearGradient(colors: [Color(red: 0.0, green: 0.0, blue: 0.55),
                                                    Color(red: 0.12, green: 0.38, blue: 0.78)],
                                           startPoint: .leading, endPoint: .trailing))
                ZStack(alignment: .topLeading) {
                    ForEach(dialog.items) { item in
                        control(item)
                    }
                }
                .frame(width: w - 4, height: h - 22, alignment: .topLeading)
            }
            .padding(2)
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .overlay(Rectangle().stroke(Color.black, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 6, x: 0, y: 3)
    }

    @ViewBuilder
    private func control(_ it: OrigDialogFile.Item) -> some View {
        let px = CGFloat(it.x) * s
        let py = CGFloat(it.y) * s
        let cw = CGFloat(it.cx) * s
        let ch = CGFloat(it.cy) * s
        let hasCtrlChar = it.text.unicodeScalars.contains { $0.value < 32 && $0.value != 10 }
        if it.cls == "BUTTON" {
            Button(action: { onButton?(it) }) {
                Text(it.text)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.black)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .frame(width: cw, height: ch)
                    .background(Color(white: 0.78))
                    .overlay(Rectangle().stroke(Color(white: 0.3), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .offset(x: px, y: py)
        } else if hasCtrlChar {
            // 32868 첫 STATIC = SS_ICON(리소스 아이콘 자리) → 원작 Q 얼굴로 대체
            Image(uiImage: AssetLoader.uiImage("FACE80") ?? UIImage())
                .resizable().interpolation(.high).scaledToFit()
                .frame(width: cw, height: ch)
                .offset(x: px, y: py)
        } else {
            Text(it.text)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(.black)
                .lineSpacing(1)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: cw, height: ch, alignment: .topLeading)
                .offset(x: px, y: py)
        }
    }
}

/// 원작 다이얼로그 열람 — ① DET.EXE 0x8005 템플릿 4종(DLU 좌표) ② DLG*.RPD 원본 픽셀 9종(터치 영역 위젯).
struct OriginalDialogsView: View {
    var compact: Bool = false
    let onClose: () -> Void
    @State private var sel = 0
    @State private var pixelMode = false
    @State private var pixelSel = 0
    @State private var pixelPick: Int? = nil

    private var list: [OrigDialogFile.Dialog] { OrigDialogs.list }
    private var pixels: [PixelDialogSpec] { PixelDialogs.list }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { onClose() }
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: pixelMode ? "원작 픽셀 다이얼로그 — DLG*.RPD \(pixels.count)종"
                                               : "원작 다이얼로그 레이아웃 — DET.EXE 0x8005 템플릿")
                    HStack(spacing: 6) {
                        modeButton("템플릿 (DLU \(list.count)종)", on: !pixelMode) { pixelMode = false }
                        modeButton("원작 픽셀 RPD (\(pixels.count)종)", on: pixelMode) { pixelMode = true }
                    }
                    .padding(.top, 8)
                    if pixelMode {
                        pixelBody
                    } else {
                        templateBody
                    }
                    WinButton(title: "닫기", fontSize: 12, highlight: true, minHeight: 34) { onClose() }
                        .frame(width: 120)
                        .padding(.vertical, 8)
                }
            }
            .frame(maxWidth: 680)
            .padding(.horizontal, 20)
        }
        .onAppear {
            let env = ProcessInfo.processInfo.environment
            if let v = env["KAITOQ_DIALOG"] {
                if let iv = Int(v), let i = list.firstIndex(where: { $0.id == iv }) {
                    sel = i
                } else if let pi = pixels.firstIndex(where: { $0.name == v }) {
                    pixelMode = true
                    pixelSel = pi
                }
            }
            if env["KAITOQ_DIALOGPIXEL"] != nil { pixelMode = true }
        }
    }

    private func modeButton(_ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundColor(on ? Theme.accent : Theme.sub)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(on ? Theme.accent.opacity(0.18) : Theme.card2))
        }.buttonStyle(.plain)
    }

    @ViewBuilder
    private var templateBody: some View {
        if list.isEmpty {
            Text("다이얼로그 데이터를 불러오지 못했습니다.").font(.system(size: 12)).foregroundColor(Theme.sub).padding(20)
        } else {
            HStack(spacing: 6) {
                ForEach(Array(list.enumerated()), id: \.element.id) { idx, d in
                    Button(action: { sel = idx }) {
                        Text("\(d.id) \(d.title.isEmpty ? "—" : d.title)")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(sel == idx ? Theme.accent : Theme.sub)
                            .lineLimit(1)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Capsule().fill(sel == idx ? Theme.accent.opacity(0.18) : Theme.card2))
                    }.buttonStyle(.plain)
                }
            }
            .padding(.top, 8)
            let d = list[min(sel, list.count - 1)]
            ScrollView([.horizontal, .vertical]) {
                VStack(spacing: 6) {
                    OriginalDialogView(dialog: d)
                    Text("ID \(d.id) · \(d.cx)×\(d.cy) DLU → \(Int(CGFloat(d.cx) * OrigDialogs.dlu))×\(Int(CGFloat(d.cy) * OrigDialogs.dlu))px · 컨트롤 \(d.items.count)개")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.sub.opacity(0.8))
                }
                .padding(14)
            }
            .frame(maxWidth: 640, maxHeight: 330)
        }
    }

    @ViewBuilder
    private var pixelBody: some View {
        if pixels.isEmpty {
            Text("RPD 데이터를 불러오지 못했습니다.").font(.system(size: 12)).foregroundColor(Theme.sub).padding(20)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(pixels.enumerated()), id: \.element.id) { idx, p in
                        Button(action: { pixelSel = idx; pixelPick = nil }) {
                            Text(p.name)
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(pixelSel == idx ? Theme.accent : Theme.sub)
                                .lineLimit(1)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(pixelSel == idx ? Theme.accent.opacity(0.18) : Theme.card2))
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)
            }
            .padding(.top, 8)
            let spec = pixels[min(pixelSel, pixels.count - 1)]
            OriginalPixelDialogView(spec: spec) { pick in pixelPick = pick }
                .frame(maxWidth: 640)
                .frame(height: compact ? 200 : 290)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .id(spec.name)
            Text("\(spec.name) · \(spec.title) · 원본 픽셀 \(spec.width)×\(spec.height) 정수배 확대 · 터치 영역 \(spec.hotspots.count)개")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundColor(Theme.sub.opacity(0.8))
                .lineLimit(2)
                .padding(.horizontal, 10)
            Text(PixelDialogs.resultText(spec, picked: pixelPick))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(Theme.accent)
                .padding(.top, 2)
                .padding(.bottom, 4)
        }
    }
}

// MARK: - 원작 픽셀 다이얼로그 (DLG*.RPD 비트맵 + 히트영역 → 재사용 위젯)

/// RPD 비트맵 위에 겹치는 터치 영역(원본 픽셀 좌표).
struct PixelHotspot: Identifiable {
    let id: Int
    let rect: CGRect
    let label: String
}

/// 원작 DLG*.RPD 픽셀 다이얼로그 1종의 사양.
struct PixelDialogSpec: Identifiable {
    let name: String        // 번들 에셋명 (예: "DLGSLCT")
    let title: String
    let width: Int
    let height: Int
    let hotspots: [PixelHotspot]
    var id: String { name }
    var size: CGSize { CGSize(width: width, height: height) }
}

enum PixelDialogs {
    /// DLG*.RPD 9종: 비트맵 크기(px)와 상호작용 영역. 좌표는 rpd_png 실측 기준.
    static let list: [PixelDialogSpec] = [
        PixelDialogSpec(name: "DLGSLCT", title: "함께 이동할까요?", width: 152, height: 104, hotspots: [
            PixelHotspot(id: 0, rect: CGRect(x: 5, y: 20, width: 142, height: 30), label: "위 선택지"),
            PixelHotspot(id: 1, rect: CGRect(x: 5, y: 53, width: 142, height: 45), label: "아래 선택지")
        ]),
        PixelDialogSpec(name: "DLGIMARK", title: "수사기록 (아이콘 2×6)", width: 68, height: 196, hotspots: {
            var hs: [PixelHotspot] = []
            for r in 0..<6 {
                for c in 0..<2 {
                    let i = r * 2 + c
                    hs.append(PixelHotspot(id: i, rect: CGRect(x: c == 0 ? 3 : 36, y: 15 + Int(Double(r) * 28.3), width: 29, height: 27),
                                           label: "수사기록 아이콘 \(i + 1)"))
                }
            }
            return hs
        }()),
        PixelDialogSpec(name: "DLGTAKU", title: "수사판 (시계·일시)", width: 248, height: 128, hotspots: [
            PixelHotspot(id: 0, rect: CGRect(x: 6, y: 18, width: 68, height: 66), label: "시계"),
            PixelHotspot(id: 1, rect: CGRect(x: 6, y: 86, width: 50, height: 18), label: "일시 표시줄"),
            PixelHotspot(id: 2, rect: CGRect(x: 80, y: 18, width: 164, height: 104), label: "수사판 패널")
        ]),
        PixelDialogSpec(name: "DLGWORD", title: "대사 창", width: 248, height: 164, hotspots: [
            PixelHotspot(id: 0, rect: CGRect(x: 22, y: 20, width: 174, height: 56), label: "입력창"),
            PixelHotspot(id: 1, rect: CGRect(x: 8, y: 86, width: 232, height: 72), label: "본문 패널")
        ]),
        PixelDialogSpec(name: "DLGCOMBG", title: "공용 대화상자", width: 216, height: 128, hotspots: [
            PixelHotspot(id: 0, rect: CGRect(x: 180, y: 2, width: 32, height: 14), label: "타이틀 버튼"),
            PixelHotspot(id: 1, rect: CGRect(x: 12, y: 22, width: 140, height: 16), label: "말풍선"),
            PixelHotspot(id: 2, rect: CGRect(x: 8, y: 42, width: 200, height: 80), label: "본문")
        ]),
        PixelDialogSpec(name: "DLGPOLCM", title: "경찰 명령 창", width: 192, height: 88, hotspots: [
            PixelHotspot(id: 0, rect: CGRect(x: 160, y: 2, width: 28, height: 14), label: "타이틀 버튼"),
            PixelHotspot(id: 1, rect: CGRect(x: 10, y: 22, width: 172, height: 20), label: "입력 필드")
        ]),
        PixelDialogSpec(name: "DLGPOLMK", title: "검찰 마크", width: 38, height: 91, hotspots: [
            PixelHotspot(id: 0, rect: CGRect(x: 0, y: 0, width: 38, height: 91), label: "마크")
        ]),
        PixelDialogSpec(name: "DLGQMK", title: "괴도 Q 마크", width: 38, height: 91, hotspots: [
            PixelHotspot(id: 0, rect: CGRect(x: 0, y: 0, width: 38, height: 91), label: "마크")
        ]),
        PixelDialogSpec(name: "DLGABOUT", title: "괴도Q에 대하여", width: 336, height: 206, hotspots: [
            PixelHotspot(id: 0, rect: CGRect(x: 0, y: 0, width: 336, height: 206), label: "닫기")
        ])
    ]

    static func resultText(_ spec: PixelDialogSpec, picked: Int?) -> String {
        guard let p = picked, let h = spec.hotspots.first(where: { $0.id == p }) else {
            return "영역을 탭해 보세요 — 원본 픽셀 \(spec.width)×\(spec.height) 그대로, 터치 영역 \(spec.hotspots.count)개"
        }
        return "선택: \(h.label) (#\(h.id))"
    }
}

/// DLG*.RPD 비트맵을 정수배 최근접 확대로 그리고 히트영역을 터치 가능한 버튼으로 겹친 위젯.
struct OriginalPixelDialogView: View {
    let spec: PixelDialogSpec
    var onPick: ((Int) -> Void)? = nil
    @State private var picked: Int? = nil

    var body: some View {
        GeometryReader { geo in
            let scale = max(1, floor(min(geo.size.width / spec.size.width, geo.size.height / spec.size.height)))
            ZStack(alignment: .topLeading) {
                Image(uiImage: AssetLoader.uiImage(spec.name) ?? UIImage())
                    .resizable().interpolation(.none)
                    .frame(width: spec.size.width * scale, height: spec.size.height * scale)
                ForEach(spec.hotspots) { h in
                    Button(action: { picked = h.id; onPick?(h.id) }) {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(picked == h.id ? Color.orange.opacity(0.28) : Color.white.opacity(0.001))
                            .overlay(RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .stroke(picked == h.id ? Color.orange : Color.clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .frame(width: h.rect.width * scale, height: h.rect.height * scale)
                    .offset(x: h.rect.minX * scale, y: h.rect.minY * scale)
                    .accessibilityLabel(h.label)
                }
            }
            .frame(width: spec.size.width * scale, height: spec.size.height * scale)
            .overlay(Rectangle().stroke(Color.black.opacity(0.65), lineWidth: 1))
            .shadow(color: .black.opacity(0.5), radius: 6, x: 0, y: 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
