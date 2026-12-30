import SwiftUI
import Network

struct ContentView: View {
    @StateObject private var model = WebViewModel()
    @State private var isOnline = true
    private let monitor = NWPathMonitor()

    private let navy = Color(red: 0.03, green: 0.05, blue: 0.16)
    private let gold = Color(red: 1.0, green: 0.78, blue: 0.15)

    var body: some View {
        ZStack {
            navy.ignoresSafeArea()

            StoreWebView(model: model)
                .ignoresSafeArea(.container, edges: .bottom)

            if model.isLoading && !model.hasLoadedOnce {
                splash
                    .transition(.opacity)
            }

            if model.isLoading && model.hasLoadedOnce {
                VStack {
                    ProgressView(value: model.progress)
                        .progressViewStyle(.linear)
                        .tint(gold)
                    Spacer()
                }
            }

            if !isOnline || model.loadFailed {
                offlineView
            }
        }
        .animation(.easeInOut(duration: 0.35), value: model.isLoading)
        .onAppear {
            monitor.pathUpdateHandler = { path in
                DispatchQueue.main.async {
                    isOnline = path.status == .satisfied
                }
            }
            monitor.start(queue: DispatchQueue(label: "aha.network"))
            model.load()
        }
    }

    private var splash: some View {
        ZStack {
            navy.ignoresSafeArea()
            VStack(spacing: 18) {
                Text("AHA")
                    .font(.system(size: 72, weight: .black, design: .rounded))
                    .foregroundStyle(gold)
                    .shadow(color: gold.opacity(0.65), radius: 18)
                Text("STORE")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .tracking(10)
                    .foregroundStyle(gold)
                Text("متجر الحمداني")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                ProgressView()
                    .tint(gold)
                    .padding(.top, 10)
            }
        }
    }

    private var offlineView: some View {
        ZStack {
            navy.opacity(0.97).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "wifi.slash")
                    .font(.system(size: 52))
                    .foregroundStyle(gold)
                Text("انقطع الاتصال بالإنترنت")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text("تحقق من اتصالك ثم حاول مرة أخرى")
                    .foregroundStyle(.white.opacity(0.75))
                Button {
                    model.loadFailed = false
                    model.reload()
                } label: {
                    Text("إعادة المحاولة")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 32)
                        .padding(.vertical, 13)
                        .background(gold, in: Capsule())
                }
            }
            .padding(28)
        }
    }
}
