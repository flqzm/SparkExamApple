import SwiftUI
#if canImport(SparkExamCore)
import SparkExamCore
#endif

@main
struct SparkExamAppleApp: App {
    var body: some Scene {
        WindowGroup("薪火备考") {
            MainRootView()
                #if os(macOS)
                .frame(minWidth: 960, minHeight: 660)
                #endif
        }
    }
}
