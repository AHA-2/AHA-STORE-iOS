import Foundation

/// إعدادات التطبيق: غلاف WKWebView يحمّل الموقع الحي مباشرة،
/// فأي تغيير بالموقع (خدمات، ثيم الأدمن، إعدادات، رقم حساب التعبئة)
/// ينعكس بالتطبيق فوراً دون تحديث التطبيق.
enum Config {
    /// الموقع الحي — نفس واجهة الموبايل بكل قوائمها وخياراتها وانتقالاتها.
    static let storeURL = URL(string: "https://ahastore.pages.dev")!

    /// نطاقات تبقى داخل التطبيق (الموقع وتسجيل الدخول).
    static let internalHosts: Set<String> = [
        "ahastore.pages.dev",
        "alhemdani-store.firebaseapp.com",
        "accounts.google.com"
    ]

    /// فحص تحديث التطبيق نفسه من إصدارات GitHub.
    static let latestReleaseAPI = URL(string: "https://api.github.com/repos/AHA-2/AHA-STORE-iOS/releases/latest")!

    /// امتدادات تُنزَّل داخل التطبيق بدل فتحها بالمتصفح.
    static let downloadableExtensions: Set<String> = [
        "zip", "rar", "7z", "exe", "ipa", "apk", "pdf",
        "bin", "img", "tar", "gz", "dmg", "msi", "txt"
    ]
}
