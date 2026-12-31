import SwiftUI

@main
struct AHAStoreApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark) // كحلي فقط، لا ثيم نهاري
        }
    }
}
