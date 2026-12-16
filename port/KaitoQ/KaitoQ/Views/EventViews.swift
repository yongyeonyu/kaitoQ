import SwiftUI
import UIKit

// MARK: - 엔딩 (괴도Q 검거 성공)

struct EndingView: View {
    let onReturn: () -> Void
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine
    @State private var appear = false
    @State private var showOriginal = false
    @State private var origStep = 0
    /// 원작 엔딩 연출: MPWHITE 전백 플래시 → ENDMSG1..6 점진 페이드(seg39:0x2b2).
    @State private var flash: Double = 1.0
    @State private var fadeStage = 0

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 500
            ZStack {
                Image(uiImage: AssetLoader.uiImage("WALL") ?? AssetLoader.uiImage("ENDBG") ?? UIImage())
                    .resizable().interpolation(.high).scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
                LinearGradient(colors: [Color.black.opacity(0.1), Color.black.opacity(0.78)],
                               startPoint: .top, endPoint: .bottom)

                VStack(spacing: compact ? 7 : 12) {
                    Spacer(minLength: 4)
                    HStack(spacing: compact ? 8 : 10) {
                        Image(uiImage: AssetLoader.uiImage("ENDBAL") ?? UIImage())
                            .resizable().interpolation(.high)
                            .frame(width: compact ? 40 : 52, height: compact ? 40 : 52)
                        Text("사건 해결!")
                            .font(.system(size: compact ? 30 : 40, weight: .black, design: .rounded))
                            .foregroundColor(Theme.accent)
                            .shadow(color: .black.opacity(0.6), radius: 8, y: 3)
                    }
                    Text("보스, [Q]를 체포했습니다. 사건이 종료되었습니다!")
                        .font(.system(size: compact ? 14 : 17, weight: .bold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)

                    VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                        statRow("검거 장소", model.nodeFullLabel(model.thief.node))
                        statRow("담당", model.arrestCredit ?? model.staffName(model.selectedStaff))
                        statRow("수사 소요", model.elapsedText)
                        statRow("남은 시간", "제 \(model.day)일 \(model.hour)시간 \(model.minute)분")
                        statRow("범행 피해", "\(model.crimes)건")
                        statRow("검거한 부하", "\(model.underlings.filter { $0.captured }.count)명 / \(model.underlings.count)명")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, compact ? 8 : 12)
                    .frame(maxWidth: 440)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.black.opacity(0.55))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Theme.accent.opacity(0.55), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 4)

                    Text(celebrationLine)
                        .font(.system(size: compact ? 11.5 : 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                        .multilineTextAlignment(.center)
                        .lineSpacing(compact ? 1 : 3)
                        .padding(.horizontal, 24)

                    HStack(spacing: 10) {
                        WinButton(title: "원작 엔딩 보기", fontSize: compact ? 13 : 14, minHeight: compact ? 36 : 0) {
                            origStep = 0
                            showOriginal = true
                            audio.playSFX("OPEN")
                        }
                        .frame(width: 160)
                        WinButton(title: "타이틀로", fontSize: compact ? 14 : 15, highlight: true, minHeight: compact ? 36 : 0) { onReturn() }
                            .frame(width: 160)
                    }
                    .padding(.top, 2)
                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 20)
                .opacity(appear ? 1 : 0)
            }
            FlashOverlay(intensity: flash)
            DarknessOverlay(darkness: PaletteFade.step(PaletteFade.endingDarkness, fadeStage),
                            animation: .easeInOut(duration: 0.18))
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeOut(duration: 0.8)) { appear = true }
            audio.playBGM("HAPPY")
            flash = 0.0
            let steps = PaletteFade.endingDarkness.count
            for k in 0..<steps {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + Double(k) * 0.16) { fadeStage = k }
            }
            if ProcessInfo.processInfo.environment["KAITOQ_DEBUG"] == "origending" {
                origStep = 0
                showOriginal = true
            }
        }
        .overlay {
            if showOriginal {
                ZStack {
                    Color.black
                    VStack(spacing: 14) {
                        Image(uiImage: AssetLoader.uiImage(origStep == 0 ? "ENDMSG" : "ENDCONT") ?? UIImage())
                            .resizable().interpolation(.high).scaledToFit()
                            .frame(maxWidth: 620, maxHeight: 300)
                        Text(origStep == 0 ? "탭하면 계속됩니다" : "탭하면 닫힙니다")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundColor(Theme.sub)
                    }
                }
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    if origStep == 0 {
                        origStep = 1
                    } else {
                        showOriginal = false
                        audio.playBGM("HAPPY")
                    }
                }
                .onAppear { audio.playBGM("ENDING") }
            }
        }
    }

    private func statRow(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(key)
                .font(.system(size: 11.5, weight: .bold))
                .foregroundColor(Theme.accent.opacity(0.95))
                .frame(width: 80, alignment: .leading)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
    }

    private var celebrationLine: String {
        // 원작 승리 대사 블록(6900: 체력 등급 5×14변형) + 서장 대사(7040: 3변형) + 형사 잡담(6000)
        let staffStamina = model.staff.first(where: { model.staffName($0.id) == model.arrestCredit })?.stamina
            ?? model.selectedState.stamina
        let tier = Dialogue.victoryTier(staffStamina)
        let win = Dialogue.tiered(6900, tier: tier, fallback: "이제야 체포를 했군!")
        let chief = Dialogue.pick(7040, fallback: "수고했어! [Q]를 체포했다고. 경찰대에 [Q]를 인계하고 쉬도록!")
        let chatter = Dialogue.tiered(6000, tier: Int.random(in: 0..<5), fallback: "")
        return [win, chief, chatter].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

// MARK: - 게임 오버 (수사 실패)

struct GameOverView: View {
    let onRetry: () -> Void
    let onReturn: () -> Void
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine
    /// 원작 BLACK.ACT 전흑에서 서서히 밝아지는 패배 연출.
    @State private var fade: Double = 1.0

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 500
            ZStack {
                LinearGradient(colors: [Theme.bg, Color.black], startPoint: .top, endPoint: .bottom)
                VStack(spacing: compact ? 8 : 12) {
                    Image(uiImage: AssetLoader.uiImage("GAMEOVER") ?? UIImage())
                        .resizable().interpolation(.high).scaledToFit()
                        .frame(maxWidth: min(geo.size.width * 0.62, 600),
                               maxHeight: geo.size.height * (compact ? 0.40 : 0.6))
                    Text(model.defeatTitle.map { "\($0) — 괴도Q는 도주했습니다…" } ?? "수사 시간이 종료되었습니다. 괴도Q는 도주했습니다…")
                        .font(.system(size: compact ? 15 : 18, weight: .bold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                    Text(defeatLine)
                        .font(.system(size: compact ? 11.5 : 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                    Text(Dialogue.systemMessage(61213, fallback: "한가지 충고를 하겠다. 같은 지도를 선택하여 다시수사하는 것이 어떨지? 처음부터 다시시작하는것이 좋겠다. 하하하.."))
                        .font(.system(size: compact ? 9.5 : 10.5, weight: .semibold))
                        .foregroundColor(Theme.sub.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 18)
                    Text("\(model.scenario.title) · 수사 소요 \(model.elapsedText) · 범행 피해 \(model.crimes)건")
                        .font(.system(size: compact ? 11 : 12, weight: .semibold))
                        .foregroundColor(Theme.accent.opacity(0.9))
                    HStack(spacing: 14) {
                        WinButton(title: "다시 도전", fontSize: compact ? 14 : 15, highlight: true, minHeight: compact ? 38 : 0) { onRetry() }.frame(width: compact ? 140 : 150)
                        WinButton(title: "타이틀로", fontSize: compact ? 14 : 15, minHeight: compact ? 38 : 0) { onReturn() }.frame(width: compact ? 140 : 150)
                    }
                    .padding(.top, compact ? 2 : 4)
                }
                .padding(compact ? 12 : 20)
            }
            DarknessOverlay(darkness: fade, animation: .easeInOut(duration: 0.9))
        }
        .ignoresSafeArea()
        .onAppear {
            audio.playBGM("GAMEOVER")
            // KAITOQ_FADEHOLD=1 이면 원작 BLACK 페이드 시작 상태(전흑)를 유지해 검증 캡처를 돕는다.
            if ProcessInfo.processInfo.environment["KAITOQ_FADEHOLD"] == nil { fade = 0.0 }
        }
    }

    private var defeatLine: String {
        if let m = model.defeatMessage, !m.isEmpty {
            let extra = Dialogue.pick(8330, fallback: "시간이 없다. 맙소사! 결국 시간이 흘러 이런 결과를 갖다니... 한심하다!")
            return m + "\n" + extra
        }
        return "시간이 없습니다! 이곳에서 [Q]의 도주를 막아야 합니다."
    }
}
