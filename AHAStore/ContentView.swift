import SwiftUI

/// الشاشة الرئيسية: الموقع الحي بملء الشاشة، شاشة إقلاع بهوية المتجر،
/// شاشة خطأ عند انقطاع الاتصال، وفحص تحديث التطبيق عند التشغيل.
struct ContentView: View {
    @State private var isLoading = true
    @State private var loadFailed = false
    @State private var downloadedFile: URL?
    @State private var reloadToken = 0
    @State private var splashVisible = true
    @State private var updateInfo: (version: String, url: URL)?

    private let navy = Color(red: 0x02 / 255, green: 0x0A / 255, blue: 0x18 / 255)
    private let lime = Color(red: 0xB4 / 255, green: 0xE8 / 255, blue: 0x0B / 255)

    var body: some View {
        ZStack {
            navy.ignoresSafeArea()

            WebView(isLoading: $isLoading,
                    loadFailed: $loadFailed,
                    downloadedFile: $downloadedFile,
                    reloadToken: reloadToken)

            if loadFailed && !splashVisible {
                errorView
            }

            if splashVisible {
                splashView
                    .transition(.opacity)
            }
        }
        .sheet(isPresented: Binding(get: { downloadedFile != nil },
                                     set: { if !$0 { downloadedFile = nil } })) {
            if let file = downloadedFile {
                ShareSheet(fileURL: file)
            }
        }
        .alert("يوجد تحديث جديد",
               isPresented: Binding(get: { updateInfo != nil },
                                    set: { if !$0 { updateInfo = nil } })) {
            Button("تحميل التحديث") {
                if let url = updateInfo?.url { UIApplication.shared.open(url) }
                updateInfo = nil
            }
            Button("لاحقاً", role: .cancel) { updateInfo = nil }
        } message: {
            Text("إصدار جديد من تطبيق AHA STORE (\(updateInfo?.version ?? "")) متوفر. حمّله ووقّعه في ESign وثبّته فوق النسخة الحالية.")
        }
        .onChange(of: isLoading) { loading in
            if !loading {
                withAnimation(.easeOut(duration: 0.35)) { splashVisible = false }
            }
        }
        .task {
            // إخفاء الإقلاع حتى لو تأخر التحميل، وشاشة الخطأ تتكفل بالباقي
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if splashVisible {
                withAnimation(.easeOut(duration: 0.35)) { splashVisible = false }
            }
        }
        .task { await checkForUpdate() }
    }

    // MARK: - شاشة الإقلاع بهوية المتجر

    private var splashView: some View {
        ZStack {
            navy.ignoresSafeArea()
            VStack(spacing: 18) {
                Text("AHA")
                    .font(.system(size: 44, weight: .black))
                    .foregroundColor(.black)
                    .frame(width: 120, height: 120)
                    .background(lime)
                    .cornerRadius(28)
                    .shadow(color: lime.opacity(0.45), radius: 24)
                Text("متجر الحمداني")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(.white)
                HStack(spacing: 6) {
                    Circle().fill(Color.green).frame(width: 9, height: 9)
                    Text("فوري 24/7")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.green)
                }
                ProgressView()
                    .tint(lime)
                    .padding(.top, 10)
            }
        }
    }

    // MARK: - شاشة انقطاع الاتصال

    private var errorView: some View {
        ZStack {
            navy.ignoresSafeArea()
            VStack(spacing: 16) {
                Text("تعذّر الاتصال بالمتجر")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.white)
                Text("تحقق من الإنترنت وحاول مجدداً")
                    .foregroundColor(.gray)
                Button("إعادة المحاولة") {
                    loadFailed = false
                    splashVisible = true
                    reloadToken += 1
                }
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(.black)
                .padding(.horizontal, 32)
                .padding(.vertical, 14)
                .background(lime)
                .cornerRadius(14)
            }
            .padding(24)
        }
    }

    // MARK: - فحص تحديث التطبيق

    private func checkForUpdate() async {
        guard let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return }
        var request = URLRequest(url: Config.latestReleaseAPI)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else { return }

        let latest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        guard isNewer(latest, than: current) else { return }

        // رابط تحميل مباشر إن وُجد ملف بالإصدار، وإلا صفحة الإصدار
        var downloadURL: URL?
        if let assets = json["assets"] as? [[String: Any]],
           let first = assets.first,
           let urlString = first["browser_download_url"] as? String {
            downloadURL = URL(string: urlString)
        }
        if downloadURL == nil, let html = json["html_url"] as? String {
            downloadURL = URL(string: html)
        }
        if let url = downloadURL {
            await MainActor.run { updateInfo = (version: latest, url: url) }
        }
    }

    private func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
