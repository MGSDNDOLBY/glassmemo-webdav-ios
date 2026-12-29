import SwiftUI

// MARK: - Awe 风格液态玻璃降级层（iOS 17+：ultraThinMaterial + 高光描边 + 轻投影）

struct AweGlass: Equatable {
    enum Kind: Equatable { case regular, identity }
    var kind: Kind = .regular
    var tintColor: Color?
    var tintOpacity: Double = 1

    static var regular: AweGlass { AweGlass() }
    static var identity: AweGlass { AweGlass(kind: .identity) }

    func tint(_ color: Color, opacity: Double = 1) -> AweGlass {
        var copy = self
        copy.tintColor = color
        copy.tintOpacity = opacity
        return copy
    }
}

private struct AweGlassModifier<S: Shape>: ViewModifier {
    let glass: AweGlass
    let shape: S
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if glass.kind == .identity {
            content
        } else {
            content.background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint = glass.tintColor {
                        shape.fill(tint.opacity(glass.tintOpacity))
                    }
                }
                .overlay {
                    shape.stroke(
                        LinearGradient(
                            colors: [
                                .white.opacity(scheme == .dark ? 0.26 : 0.78),
                                .white.opacity(scheme == .dark ? 0.04 : 0.14)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                }
                .shadow(color: .black.opacity(scheme == .dark ? 0.32 : 0.09), radius: 12, y: 4)
            }
        }
    }
}

extension View {
    func aweGlassEffect<S: Shape>(_ glass: AweGlass, in shape: S) -> some View {
        modifier(AweGlassModifier(glass: glass, shape: shape))
    }

    @ViewBuilder
    func aweSafeAreaBar<C: View>(edge: Edge, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) -> some View {
        switch edge {
        case .top: safeAreaInset(edge: .top, spacing: spacing) { content() }
        case .bottom: safeAreaInset(edge: .bottom, spacing: spacing) { content() }
        case .leading: safeAreaInset(edge: .leading, spacing: spacing) { content() }
        case .trailing: safeAreaInset(edge: .trailing, spacing: spacing) { content() }
        default: safeAreaInset(edge: .bottom, spacing: spacing) { content() }
        }
    }
}

struct AweGlassButtonStyle: ButtonStyle {
    var prominent = false
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        AweGlassButtonBody(configuration: configuration, prominent: prominent, tint: tint)
    }
}

private struct AweGlassButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    let tint: Color?
    @Environment(\.tintColor) private var themeTint
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let color = tint ?? themeTint
        configuration.label
            .foregroundStyle(prominent ? .white : color)
            .background {
                if prominent {
                    Capsule().fill(color)
                } else {
                    Capsule().fill(.ultraThinMaterial)
                }
            }
            .overlay {
                Capsule().stroke(
                    .white.opacity(prominent ? (scheme == .dark ? 0.22 : 0.34) : (scheme == .dark ? 0.24 : 0.64)),
                    lineWidth: 0.7
                )
            }
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.76 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == AweGlassButtonStyle {
    static var aweGlass: AweGlassButtonStyle { AweGlassButtonStyle() }
    static var aweGlassProminent: AweGlassButtonStyle { AweGlassButtonStyle(prominent: true) }
}

struct AweGlassEffectContainer<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View { content }
}

// MARK: - 主题色环境

private struct ThemeTintKey: EnvironmentKey {
    static let defaultValue: Color = Color(red: 0.13, green: 0.48, blue: 0.96)
}

extension EnvironmentValues {
    var tintColor: Color {
        get { self[ThemeTintKey.self] }
        set { self[ThemeTintKey.self] = newValue }
    }
}
