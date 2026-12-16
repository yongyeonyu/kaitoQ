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
            let dbg = ProcessInfo.processInfo.environment["KAITOQ_DEBUG"]
            if dbg == "about" { showAbout = true }
            if dbg == "strings" { showStrings = true }
            if dbg == "dialogs" { showDialogs = true }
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

/// 원작 문자열 테이블(0x8006) 보관함 — 호칭/애칭(1014..1048), 시스템 메시지(61204..61216), 미배선 보고 메시지(7430).
struct OriginalStringsView: View {
    var compact: Bool = false
    let onClose: () -> Void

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
                    TitleStrip(text: "원작 문자열 보관함 — 호칭 · 시스템 메시지")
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
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: compact ? 230 : 280)
                    WinButton(title: "닫기", fontSize: 11, highlight: true, minHeight: compact ? 30 : 0) { onClose() }
                        .frame(width: 100)
                        .padding(.bottom, 10)
                }
            }
            .frame(width: compact ? 420 : 460)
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
        AssetGroup(title: "지역 지도·마스크", names: ["MP01INF", "MP01INFO", "MP01MSKR", "MP01MSKS", "MP01MSKT", "MP01SAT", "MP02INF", "MP02INFO", "MP02MSKR", "MP02MSKS", "MP02MSKT", "MP02SAT", "MP03INF", "MP03INFO", "MP03MSKR", "MP03MSKS", "MP03MSKT", "MP03SAT", "MP04INF", "MP04INFO", "MP04MSKR", "MP04MSKS", "MP04MSKT", "MP04SAT", "MP05INF", "MP05INFO", "MP05MSKR", "MP05MSKS", "MP05MSKT", "MP05SAT"])
    ]

    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 8)]

    var body: some View {
        ZStack {
            Color.black.opacity(0.72)
                .ignoresSafeArea()
                .onTapGesture { onClose() }
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "원작 자료실 — 원본 RPD 그래픽 \(Self.groups.reduce(0) { $0 + $1.names.count })종")
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Self.groups) { g in
                                Text(g.title)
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

/// 원작 다이얼로그 4종(32868 About · 32869 지도 최대크기 · 32923 타이틀 통지 · 33078 지도의 선택) 열람.
struct OriginalDialogsView: View {
    var compact: Bool = false
    let onClose: () -> Void
    @State private var sel = 0

    private var list: [OrigDialogFile.Dialog] { OrigDialogs.list }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { onClose() }
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "원작 다이얼로그 레이아웃 — DET.EXE 0x8005 템플릿")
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
                    WinButton(title: "닫기", fontSize: 12, highlight: true, minHeight: 34) { onClose() }
                        .frame(width: 120)
                        .padding(.vertical, 8)
                }
            }
            .frame(maxWidth: 680)
            .padding(.horizontal, 20)
        }
        .onAppear {
            if let v = ProcessInfo.processInfo.environment["KAITOQ_DIALOG"].flatMap({ Int($0) }),
               let i = list.firstIndex(where: { $0.id == v }) { sel = i }
        }
    }
}
