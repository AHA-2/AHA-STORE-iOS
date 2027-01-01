import SwiftUI
import WebKit
import UIKit

/// غلاف WKWebView للموقع الحي: نفس قوائم الموقع وخياراته وانتقالاته وثيمه،
/// مع تنزيل ملفات داخل التطبيق، روابط خارجية بمتصفح النظام،
/// حفظ تسجيل الدخول، وسحب للتحديث.
struct WebView: UIViewRepresentable {
    @Binding var isLoading: Bool
    @Binding var loadFailed: Bool
    @Binding var downloadedFile: URL?
    var reloadToken: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    /// يخفي بطاقات وفئات الريموت والتسعير بعد الطلب الخاصة به داخل التطبيق فقط،
    /// ويراقب تغيّرات DOM فيبقى مخفياً عند التنقل وتحديث الخدمات والبحث،
    /// دون مساس بالكاتالوج عند «الكل» أو ثيم الموقع.
    static let hideRemoteScript = """
    (function () {
      if (window.__ahaHideRemote) return;
      window.__ahaHideRemote = true;
      var REMOTE = /ريموت|remote/i;
      var QUOTE = /تسعير بعد الطلب|السعر بعد الطلب|يُسعَّر بعد الطلب|يسعر بعد الطلب|يُحدَّد السعر بعد الطلب|يحدد السعر بعد الطلب/;
      var SEL = [
        '#categoryTabs button',
        '#servicesGrid > *',
        '#deals > *',
        '.service-card',
        '#groupRing .c3d',
        '[onclick*="openGroup"]',
        '[onclick*="openBuy"]',
        '[onclick*="setCategory"]'
      ].join(',');
      function isRemote(el) {
        var t = (el.textContent || '') + ' ' + (el.getAttribute('onclick') || '');
        return REMOTE.test(t) || QUOTE.test(t);
      }
      function hide(el) {
        el.style.setProperty('display', 'none', 'important');
        el.setAttribute('data-aha-remote-hidden', '1');
      }
      function scan() {
        var activeRemoteTab = false;
        document.querySelectorAll(SEL).forEach(function (el) {
          if (!isRemote(el)) return;
          if (el.closest('#categoryTabs') &&
              /amber|accent|active/.test(el.className || '')) activeRemoteTab = true;
          hide(el);
        });
        // إن كانت فئة الريموت مفعّلة، ارجع لعرض «الكل» حتى لا يفرغ الكاتالوج
        if (activeRemoteTab) {
          var all = Array.prototype.find.call(
            document.querySelectorAll('#categoryTabs button'),
            function (b) { return (b.textContent || '').trim() === 'الكل'; });
          if (all) all.click();
        }
        // عدّاد الأدوات يعكس الظاهر فقط
        var count = document.getElementById('servicesCount');
        var grid = document.getElementById('servicesGrid');
        if (count && grid) {
          var visible = Array.prototype.filter.call(grid.children, function (c) {
            return c.style.display !== 'none';
          }).length;
          if (grid.children.length) count.textContent = visible + ' أداة';
        }
      }
      var timer = null;
      function schedule() {
        if (timer) return;
        timer = setTimeout(function () { timer = null; scan(); }, 60);
      }
      function start() {
        scan();
        new MutationObserver(schedule).observe(document.documentElement, {
          childList: true, subtree: true
        });
      }
      if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', start);
      } else { start(); }
    })();
    """

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // مخزن دائم: الكوكيز وlocalStorage تبقى، فيبقى تسجيل الدخول محفوظاً
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        // إخفاء خدمات الريموت داخل تطبيق الموبايل فقط (تحتاج ويندوز ومشاركة USB)،
        // وتبقى ظاهرة بالموقع وتطبيق ويندوز. حقن مبكر + مراقبة DOM.
        config.userContentController.addUserScript(
            WKUserScript(source: Self.hideRemoteScript,
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: true))

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0x02 / 255, green: 0x0A / 255, blue: 0x18 / 255, alpha: 1)
        webView.scrollView.backgroundColor = webView.backgroundColor
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1 AHAStoreApp/8.0"

        // سحب للتحديث
        let refresh = UIRefreshControl()
        refresh.tintColor = UIColor(red: 0xB4 / 255, green: 0xE8 / 255, blue: 0x0B / 255, alpha: 1)
        refresh.addTarget(context.coordinator, action: #selector(Coordinator.pullToRefresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = refresh
        context.coordinator.webView = webView

        webView.load(URLRequest(url: Config.storeURL))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastReloadToken != reloadToken {
            context.coordinator.lastReloadToken = reloadToken
            loadFailed = false
            webView.load(URLRequest(url: Config.storeURL))
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
        var parent: WebView
        weak var webView: WKWebView?
        var lastReloadToken = 0
        private var downloadDestination: URL?

        init(_ parent: WebView) { self.parent = parent }

        @objc func pullToRefresh(_ sender: UIRefreshControl) {
            webView?.reload()
        }

        private func endRefresh() {
            webView?.scrollView.refreshControl?.endRefreshing()
        }

        // MARK: - قرارات التنقّل

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow); return
            }

            // مخططات خارجية: واتساب، تيليغرام، اتصال، بريد…
            if let scheme = url.scheme, !["http", "https", "about", "blob", "data"].contains(scheme) {
                UIApplication.shared.open(url)
                decisionHandler(.cancel); return
            }

            // تنزيل صريح من الموقع (زر تحميل أداة/رابط خدمة)
            if navigationAction.shouldPerformDownload {
                decisionHandler(.download); return
            }

            let host = url.host ?? ""
            let isInternal = Config.internalHosts.contains(host)
            let isDownloadable = Config.downloadableExtensions.contains(url.pathExtension.lowercased())
            let opensNewWindow = navigationAction.targetFrame == nil

            if isInternal {
                // روابط target=_blank داخل الموقع تُفتح بنفس العرض
                if opensNewWindow { webView.load(URLRequest(url: url)); decisionHandler(.cancel) }
                else { decisionHandler(.allow) }
                return
            }

            // ملفات خارجية (أدوات/روابط خدمات): تُنزَّل داخل التطبيق
            if isDownloadable {
                webView.load(URLRequest(url: url))
                decisionHandler(.cancel); return
            }

            // بقية الروابط الخارجية بمتصفح النظام
            if navigationAction.navigationType == .linkActivated || opensNewWindow {
                UIApplication.shared.open(url)
                decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationResponse: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            // أي محتوى لا يعرضه المتصفح يتحول لتنزيل داخل التطبيق
            decisionHandler(navigationResponse.canShowMIMEType ? .allow : .download)
        }

        // MARK: - التنزيلات

        func webView(_ webView: WKWebView,
                     navigationAction: WKNavigationAction,
                     didBecome download: WKDownload) {
            download.delegate = self
        }

        func webView(_ webView: WKWebView,
                     navigationResponse: WKNavigationResponse,
                     didBecome download: WKDownload) {
            download.delegate = self
        }

        func download(_ download: WKDownload,
                      decideDestinationUsing response: URLResponse,
                      suggestedFilename: String,
                      completionHandler: @escaping (URL?) -> Void) {
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("AHA-Downloads", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let dest = dir.appendingPathComponent(suggestedFilename)
            try? FileManager.default.removeItem(at: dest)
            downloadDestination = dest
            completionHandler(dest)
        }

        func downloadDidFinish(_ download: WKDownload) {
            // عرض ورقة المشاركة/الحفظ: حفظ بالملفات أو فتح بتطبيق آخر
            if let dest = downloadDestination {
                DispatchQueue.main.async { self.parent.downloadedFile = dest }
            }
            downloadDestination = nil
        }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            downloadDestination = nil
        }

        // MARK: - حالة التحميل

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            if webView.url?.host == Config.storeURL.host {
                DispatchQueue.main.async { self.parent.isLoading = true }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            endRefresh()
            DispatchQueue.main.async {
                self.parent.isLoading = false
                self.parent.loadFailed = false
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            endRefresh()
            DispatchQueue.main.async { self.parent.isLoading = false }
        }

        func webView(_ webView: WKWebView,
                     didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            endRefresh()
            let nsError = error as NSError
            // إلغاءات التنقّل العادية ليست فشلاً
            guard nsError.code != NSURLErrorCancelled else { return }
            DispatchQueue.main.async {
                self.parent.isLoading = false
                if webView.url == nil { self.parent.loadFailed = true }
            }
        }

        // MARK: - نوافذ JavaScript (تنبيه/تأكيد/إدخال) كما بالموقع

        func webView(_ webView: WKWebView,
                     runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping () -> Void) {
            presentAlert(title: nil, message: message, actions: [
                UIAlertAction(title: "حسناً", style: .default) { _ in completionHandler() }
            ])
        }

        func webView(_ webView: WKWebView,
                     runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (Bool) -> Void) {
            presentAlert(title: nil, message: message, actions: [
                UIAlertAction(title: "إلغاء", style: .cancel) { _ in completionHandler(false) },
                UIAlertAction(title: "موافق", style: .default) { _ in completionHandler(true) }
            ])
        }

        func webView(_ webView: WKWebView,
                     runJavaScriptTextInputPanelWithPrompt prompt: String,
                     defaultText: String?,
                     initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (String?) -> Void) {
            let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            alert.addTextField { $0.text = defaultText }
            alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel) { _ in completionHandler(nil) })
            alert.addAction(UIAlertAction(title: "موافق", style: .default) { _ in
                completionHandler(alert.textFields?.first?.text)
            })
            topViewController()?.present(alert, animated: true)
        }

        private func presentAlert(title: String?, message: String, actions: [UIAlertAction]) {
            let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
            actions.forEach(alert.addAction)
            topViewController()?.present(alert, animated: true)
        }

        private func topViewController() -> UIViewController? {
            let scene = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }.first
            var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
            while let presented = top?.presentedViewController { top = presented }
            return top
        }
    }
}

/// ورقة مشاركة/حفظ للملف المنزَّل.
struct ShareSheet: UIViewControllerRepresentable {
    let fileURL: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
