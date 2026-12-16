import SwiftUI

public struct MainRootView: View {
    @State private var storage = SparkStorage.shared
    @State private var selectedTab: SparkRootTab = .home
    @State private var showSettings = false

    public init() {}

    public var body: some View {
        ZStack(alignment: .bottom) {
            backgroundLayer

            Group {
                switch selectedTab {
                case .home:
                    HomeTabView {
                        withAnimation(.spring(duration: 0.3)) {
                            selectedTab = .notes
                        }
                    }
                case .advice:
                    AdviceTabView()
                case .notes:
                    NotesTabView()
                case .analytics:
                    StreakAnalyticsTabView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SparkLiquidTabBar(
                selection: $selectedTab,
                accentColor: storage.accentColor,
                isGlassEnabled: storage.liquidGlassEnabled
            ) {
                showSettings = true
            }
            .padding(.bottom, 16)

            if let toast = storage.statusToast {
                VStack {
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(radius: 10)
                        .padding(.top, 16)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .preferredColorScheme(preferredScheme)
        .sheet(isPresented: $showSettings) {
            SettingsSheetView()
        }
    }

    private var preferredScheme: ColorScheme? {
        guard let dark = storage.preferDarkMode else { return nil }
        return dark ? .dark : .light
    }

    private var backgroundLayer: some View {
        LinearGradient(
            colors: [
                storage.accentColor.opacity(0.14),
                Color.blue.opacity(0.06),
                Color.clear
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}
