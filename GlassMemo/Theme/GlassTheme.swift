import SwiftUI

enum GlassPalette {
    static let azure = Color(red: 0.11, green: 0.47, blue: 0.95)
    static let azureLight = Color(red: 0.28, green: 0.64, blue: 1.0)
    static let violet = Color(red: 0.52, green: 0.38, blue: 0.96)
    static let teal = Color(red: 0.18, green: 0.72, blue: 0.66)
    static let amber = Color(red: 0.96, green: 0.65, blue: 0.24)

    static func accent(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? azureLight : azure
    }

    static func cardTint(for index: Int, scheme: ColorScheme) -> Color {
        let colors = [azure, violet, teal, amber]
        return colors[index % colors.count].opacity(scheme == .dark ? 0.10 : 0.055)
    }
}

/// 环境光背景：给毛玻璃提供折射层次
struct AmbientBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: scheme == .dark
                    ? [Color(red: 0.055, green: 0.065, blue: 0.11), Color(red: 0.09, green: 0.075, blue: 0.15)]
                    : [Color(red: 0.955, green: 0.972, blue: 1.0), Color(red: 0.935, green: 0.945, blue: 0.992)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            Circle()
                .fill(GlassPalette.azure.opacity(scheme == .dark ? 0.30 : 0.16))
                .frame(width: 340, height: 340)
                .blur(radius: 75)
                .offset(x: -145, y: -250)

            Circle()
                .fill(GlassPalette.violet.opacity(scheme == .dark ? 0.22 : 0.13))
                .frame(width: 300, height: 300)
                .blur(radius: 85)
                .offset(x: 155, y: 140)

            Circle()
                .fill(GlassPalette.teal.opacity(scheme == .dark ? 0.16 : 0.10))
                .frame(width: 270, height: 270)
                .blur(radius: 80)
                .offset(x: -120, y: 420)
        }
        .ignoresSafeArea()
    }
}

struct GlassIconButton: View {
    let symbol: String
    var tint: Color? = nil
    var prominent = false
    var size: CGFloat = 38
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: size, height: size)
        }
        .buttonStyle(AweGlassButtonStyle(prominent: prominent, tint: tint))
    }
}
