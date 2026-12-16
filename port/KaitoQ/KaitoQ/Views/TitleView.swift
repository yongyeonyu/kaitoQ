import SwiftUI
import UIKit

/// 타이틀 화면. 원작 타이틀 아트(TITLE) 위에 Win95 풍 메뉴 패널을 올린다.
struct TitleView: View {
    let onNewGame: () -> Void
    let onContinue: (Int, SavedGame) -> Void
    @EnvironmentObject var audio: AudioEngine
    @State private var showAbout = false
    @State private var showCredits = false
    @State private var showGallery = false
    @State private var latest: (slot: Int, saved: SavedGame)? = nil
    @State private var pulse = false
    /// 원작 타이틀 페이드 인(OPENPAL0 → OPENPAL1 → OPENPAL2, DET.EXE seg40:0x5e1).
    @State private var fadeLevel: Double = 1.0

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width / max(geo.size.height, 1) > 1.6
            let art = AssetLoader.uiImage("TITLE") ?? UIImage()
            ZStack {
                Color.black
                if compact {
                    // 아이폰 가로: 타이틀 아트를 확대·블러 처리해 좌우 여백을 채운다.
                    ZStack {
                        Image(uiImage: art)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .scaleEffect(1.15)
                            .blur(radius: 26)
                        Color.black.opacity(0.42)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                }
                Image(uiImage: art)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
                LinearGradient(colors: [Color.black.opacity(0.0), Color.black.opacity(0.35), Color.black.opacity(0.72)],
                               startPoint: .center, endPoint: .bottom)

                VStack(spacing: 8) {
                    Spacer()
                    BevelBox {
                        VStack(spacing: compact ? 6 : 8) {
                            Text("파노라마 탐정게임")
                                .font(.system(size: compact ? 11 : 12, weight: .semibold, design: .rounded))
                                .foregroundColor(Theme.sub.opacity(0.8))
                            Text(Dialogue.systemMessage(61214, fallback: "괴도 Q"))
                                .font(.system(size: compact ? 26 : 34, weight: .black, design: .rounded))
                                .foregroundColor(Theme.accent)
                            WinButton(title: Dialogue.commandHint(32768, fallback: "새로운 게임 시작"), fontSize: compact ? 16 : 15, highlight: true, minHeight: compact ? 42 : 0) {
                                audio.playSFX("KAN")
                                onNewGame()
                            }
                            if let l = latest {
                                WinButton(title: "이어하기 — \(l.saved.scenarioTitle) (SLOT \(l.slot))", fontSize: compact ? 13 : 11, minHeight: compact ? 36 : 0) {
                                    audio.playSFX("OPEN")
                                    onContinue(l.slot, l.saved)
                                }
                            }
                            HStack(spacing: 8) {
                                WinButton(title: "괴도Q에 대하여", fontSize: compact ? 13 : 12, minHeight: compact ? 38 : 0) {
                                    audio.playSFX("OPEN")
                                    showAbout = true
                                }
                                WinButton(title: "크레딧", fontSize: compact ? 13 : 12, minHeight: compact ? 38 : 0) {
                                    audio.playSFX("OPEN")
                                    showCredits = true
                                }
                            }
                            WinButton(title: "원작 자료 — 원본 그래픽 갤러리", fontSize: compact ? 12 : 11, minHeight: compact ? 32 : 0) {
                                audio.playSFX("OPEN")
                                showGallery = true
                            }
                        }
                        .padding(compact ? 12 : 16)
                        .frame(width: compact ? 400 : 360)
                    }
                    .padding(.bottom, compact ? max(8, PhoneSafeArea.insets.bottom + 4) : max(20, geo.size.height * 0.055))

                    if geo.size.height >= 600 {
                        Text("화면을 탭하면 수사 파일을 선택할 수 있습니다")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(pulse ? 0.9 : 0.4))
                            .padding(.bottom, 12)
                            .allowsHitTesting(false)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if !showAbout && !showCredits && !showGallery { onNewGame() }
            }
            DarknessOverlay(darkness: fadeLevel, animation: .easeInOut(duration: 0.45))
        }
        .ignoresSafeArea()
        .overlay {
            if showAbout { aboutOverlay }
            if showCredits { creditsOverlay }
            if showGallery { OriginalAssetsView(onClose: { showGallery = false }) }
        }
        .onAppear {
            latest = SaveManager.latest()
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { pulse = true }
            let stages = PaletteFade.titleDarkness
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { fadeLevel = PaletteFade.step(stages, 0) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { fadeLevel = PaletteFade.step(stages, 1) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) { fadeLevel = PaletteFade.step(stages, 2) }
        }
    }

    private var aboutOverlay: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
                .onTapGesture { showAbout = false }
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "괴도Q에 대하여")
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            QFaceView(width: 108)
                            Image(uiImage: AssetLoader.uiImage("DLGABOUT") ?? UIImage())
                                .resizable().interpolation(.high).scaledToFit()
                                .frame(width: 230, height: 141)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        Text(GameLibrary.shared.data.about)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Theme.text)
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(Dialogue.appTitle.replacingOccurrences(of: "\n", with: " · "))
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(Theme.sub.opacity(0.75))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        WinButton(title: "닫기", fontSize: 12) { showAbout = false }
                            .frame(width: 100)
                    }
                    .padding(16)
                }
            }
            .frame(maxWidth: 480)
            .padding(30)
        }
    }

    private var creditsOverlay: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
                .onTapGesture { showCredits = false }
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "크레딧")
                    HStack(alignment: .top, spacing: 14) {
                        Image(uiImage: AssetLoader.uiImage("CREDIT") ?? UIImage())
                            .resizable().interpolation(.high).scaledToFit()
                            .frame(width: 80, height: 340)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(GameLibrary.shared.data.credits, id: \.self) { line in
                                Text(line)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(Theme.text)
                            }
                            Text("리소스: 원작 DET.EXE / RPD / DET / MID / WAV 복원")
                                .font(.system(size: 11))
                                .foregroundColor(Theme.sub.opacity(0.7))
                            HStack(spacing: 10) {
                                Image(uiImage: AssetLoader.uiImage("FLIPFLOP") ?? UIImage())
                                    .resizable().interpolation(.high).scaledToFit().frame(height: 26)
                                Image(uiImage: AssetLoader.uiImage("ASCII") ?? UIImage())
                                    .resizable().interpolation(.high).scaledToFit().frame(height: 20)
                            }
                            WinButton(title: "닫기", fontSize: 12) { showCredits = false }
                                .frame(width: 100)
                                .padding(.top, 6)
                        }
                    }
                    .padding(16)
                }
            }
            .frame(maxWidth: 460)
            .padding(30)
        }
    }
}
