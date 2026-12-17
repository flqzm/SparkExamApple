import SwiftUI

public struct SparkBadgeIcon: View {
    public let systemName: String
    public let color: Color
    public var size: CGFloat

    public init(systemName: String, color: Color, size: CGFloat = 26) {
        self.systemName = systemName
        self.color = color
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(color.opacity(0.14))
            Image(systemName: systemName)
                .font(.system(size: size * 0.54, weight: .semibold))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
    }
}

public struct SparkSurfaceCard<Content: View>: View {
    public var cornerRadius: CGFloat
    public var isGlassEnabled: Bool
    @ViewBuilder public let content: () -> Content

    public init(
        cornerRadius: CGFloat = 22,
        isGlassEnabled: Bool = true,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.isGlassEnabled = isGlassEnabled
        self.content = content
    }

    public var body: some View {
        content()
            .padding(18)
            .background {
                if isGlassEnabled {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                        )
                } else {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.secondary.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .strokeBorder(Color.secondary.opacity(0.16), lineWidth: 1)
                        )
                }
            }
            .shadow(color: .black.opacity(0.06), radius: 12, y: 6)
    }
}

public struct SparkGlassActionButton: View {
    public let title: String
    public let systemImage: String
    public let tint: Color?
    public let isGlassEnabled: Bool
    public let action: () -> Void

    public init(
        _ title: String,
        systemImage: String,
        tint: Color? = nil,
        isGlassEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.isGlassEnabled = isGlassEnabled
        self.action = action
    }

    public var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, macOS 26.0, *), isGlassEnabled {
            Button(action: action) {
                Label(title, systemImage: systemImage)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
            .glassEffect(
                tint != nil ? .regular.tint(tint!.opacity(0.26)).interactive() : .regular.interactive(),
                in: .capsule
            )
        } else {
            fallbackButton
        }
        #else
        fallbackButton
        #endif
    }

    private var fallbackButton: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background((tint ?? Color.accentColor).opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

public enum SparkRootTab: String, CaseIterable, Identifiable, Sendable {
    case home = "备考主页"
    case advice = "备考攻略"
    case notes = "原生笔记"
    case analytics = "打卡统计"

    public var id: String { rawValue }

    public var shortTitle: String {
        switch self {
        case .home: return "主页"
        case .advice: return "攻略"
        case .notes: return "笔记"
        case .analytics: return "统计"
        }
    }

    public var systemImage: String {
        switch self {
        case .home: return "flame.fill"
        case .advice: return "book.pages"
        case .notes: return "pencil.and.scribble"
        case .analytics: return "chart.line.uptrend.xyaxis"
        }
    }
}

public struct SparkLiquidTabBar: View {
    @Binding public var selection: SparkRootTab
    public let accentColor: Color
    public let isGlassEnabled: Bool
    public let onOpenSettings: () -> Void

    @Namespace private var glassNamespace

    public init(
        selection: Binding<SparkRootTab>,
        accentColor: Color,
        isGlassEnabled: Bool,
        onOpenSettings: @escaping () -> Void
    ) {
        self._selection = selection
        self.accentColor = accentColor
        self.isGlassEnabled = isGlassEnabled
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        #if os(iOS)
        iosTabBar
        #else
        macTabBar
        #endif
    }

    #if os(iOS)
    @ViewBuilder
    private var iosTabBar: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), isGlassEnabled {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        ForEach(SparkRootTab.allCases) { tab in
                            let selected = selection == tab
                            Button {
                                withAnimation(.spring(duration: 0.3, bounce: 0.2)) {
                                    selection = tab
                                }
                            } label: {
                                VStack(spacing: 2) {
                                    Image(systemName: tab.systemImage)
                                        .font(.system(size: 16, weight: .semibold))
                                    Text(tab.shortTitle)
                                        .font(.caption2.weight(selected ? .bold : .medium))
                                }
                                .foregroundStyle(selected ? accentColor : .primary)
                                .frame(minWidth: 52, minHeight: 40)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(
                                selected ? .regular.tint(accentColor.opacity(0.22)).interactive() : .clear.interactive(),
                                in: .capsule
                            )
                            .glassEffectID(tab.rawValue, in: glassNamespace)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .glassEffect(.regular, in: .capsule)

                    Button(action: onOpenSettings) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                }
                .padding(.horizontal, 12)
            }
        } else {
            iosFallbackTabBar
        }
        #else
        iosFallbackTabBar
        #endif
    }

    private var iosFallbackTabBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(SparkRootTab.allCases) { tab in
                    let selected = selection == tab
                    Button {
                        selection = tab
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 16, weight: .semibold))
                            Text(tab.shortTitle)
                                .font(.caption2.weight(selected ? .bold : .medium))
                        }
                        .foregroundStyle(selected ? .white : .primary)
                        .frame(minWidth: 52, minHeight: 40)
                        .background(selected ? accentColor : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(.regularMaterial, in: Capsule())

            Button(action: onOpenSettings) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(.regularMaterial, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
    }
    #endif

    @ViewBuilder
    private var macTabBar: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, macOS 26.0, *), isGlassEnabled {
            GlassEffectContainer(spacing: 14) {
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        ForEach(SparkRootTab.allCases) { tab in
                            let selected = selection == tab
                            Button {
                                withAnimation(.spring(duration: 0.32, bounce: 0.2)) {
                                    selection = tab
                                }
                            } label: {
                                Label(tab.rawValue, systemImage: tab.systemImage)
                                    .font(.subheadline.weight(selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? accentColor : .primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                            }
                            .buttonStyle(.plain)
                            .glassEffect(
                                selected ? .regular.tint(accentColor.opacity(0.22)).interactive() : .clear.interactive(),
                                in: .capsule
                            )
                            .glassEffectID(tab.rawValue, in: glassNamespace)
                        }
                    }
                    .padding(6)
                    .glassEffect(.regular, in: .capsule)

                    Button(action: onOpenSettings) {
                        Label("控制中心", systemImage: "slider.horizontal.3")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
            }
        } else {
            macFallbackTabBar
        }
        #else
        macFallbackTabBar
        #endif
    }

    private var macFallbackTabBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(SparkRootTab.allCases) { tab in
                    let selected = selection == tab
                    Button {
                        selection = tab
                    } label: {
                        Label(tab.rawValue, systemImage: tab.systemImage)
                            .font(.subheadline.weight(selected ? .semibold : .medium))
                            .foregroundStyle(selected ? .white : .primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(selected ? accentColor : Color.clear, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(5)
            .background(.regularMaterial, in: Capsule())

            Button(action: onOpenSettings) {
                Label("控制中心", systemImage: "slider.horizontal.3")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.regularMaterial, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}
