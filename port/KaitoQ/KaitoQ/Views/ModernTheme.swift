import SwiftUI

// MARK: - 모던 UI 테마 (다크 글래스 · 라운드 · SF 타이포 · 앰버 액센트)

enum Theme {
    static let bg = Color(red: 0.06, green: 0.07, blue: 0.10)
    static let card = Color(red: 0.10, green: 0.115, blue: 0.15)
    static let card2 = Color(red: 0.15, green: 0.17, blue: 0.22)
    static let bar = Color(red: 0.08, green: 0.09, blue: 0.125).opacity(0.94)
    static let control = Color.white.opacity(0.09)
    static let controlPressed = Color.white.opacity(0.16)
    static let controlHi = Color(red: 1.0, green: 0.80, blue: 0.30).opacity(0.24)
    static let stroke = Color.white.opacity(0.13)
    static let strokeStrong = Color.white.opacity(0.24)
    static let text = Color.white
    static let sub = Color.white.opacity(0.62)
    static let accent = Color(red: 1.0, green: 0.80, blue: 0.30)
    static let blue = Color(red: 0.36, green: 0.66, blue: 1.0)
    static let green = Color(red: 0.32, green: 0.84, blue: 0.52)
    static let red = Color(red: 1.0, green: 0.42, blue: 0.40)
    static let orange = Color(red: 1.0, green: 0.62, blue: 0.25)
    static let radius: CGFloat = 16
}

/// 눌림 시 살짝 줄어드는 모던 버튼 스타일.
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 라운드 글래스 카드 배경.
struct GlassCardModifier: ViewModifier {
    var radius: CGFloat = Theme.radius
    var fill: Color = Theme.card
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill.opacity(0.95))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: .black.opacity(0.45), radius: 14, x: 0, y: 8)
    }
}

extension View {
    func glassCard(radius: CGFloat = Theme.radius, fill: Color = Theme.card) -> some View {
        modifier(GlassCardModifier(radius: radius, fill: fill))
    }

    /// 모던 필 버튼 배경(라운드 캡슐 + 글래스).
    func pillControl(highlight: Bool = false, height: CGFloat = 36) -> some View {
        self
            .background(
                Capsule(style: .continuous)
                    .fill(highlight ? Theme.controlHi : Theme.control)
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(highlight ? Theme.accent.opacity(0.85) : Theme.stroke, lineWidth: 1)
            )
            .frame(height: height)
    }
}

// MARK: - 원작 ACT 팔레트 페이드 오버레이 (검정 페이드 / MPWHITE 플래시)

/// 화면을 검게 덮는 페이드 오버레이. `darkness` 0=없음, 1=완전 검정.
struct DarknessOverlay: View {
    let darkness: Double
    var animation: Animation = .easeInOut(duration: 0.35)
    var body: some View {
        Color.black
            .opacity(min(max(darkness, 0), 1))
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .animation(animation, value: darkness)
    }
}

/// MPWHITE 전백 플래시(검거·엔딩 진입 연출). `intensity` 1→0으로 사라진다.
struct FlashOverlay: View {
    let intensity: Double
    var body: some View {
        Color.white
            .opacity(min(max(intensity, 0), 1))
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .animation(.easeOut(duration: 0.55), value: intensity)
    }
}
