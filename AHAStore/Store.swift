import Foundation

struct Service: Identifiable {
    let id: String; var name: String; var category: String; var desc: String
    var price: Double; var salePrice: Double?; var icon: String; var pricingMode: String
    var effectivePrice: Double { salePrice ?? price }
    var isQuote: Bool { pricingMode == "quote" }
}
struct Order: Identifiable {
    let id: String; var serviceName: String; var price: Double; var status: String
    var targetData: String; var replyNote: String; var quotedPrice: Double?
}
struct ChatMsg: Identifiable { let id: String; var text: String; var fromAdmin: Bool }

@MainActor
final class Store: ObservableObject {
    @Published var userEmail = ""
    @Published var userName = ""
    @Published var balance: Double = 0
    @Published var services: [Service] = []
    @Published var orders: [Order] = []
    @Published var topups: [(amount: Double, status: String)] = []
    @Published var messages: [ChatMsg] = []
    @Published var error = ""
    @Published var busy = false
    private var idToken = ""
    private var uid = ""
    var signedIn: Bool { !uid.isEmpty }

    private func request(_ url: String, method: String = "GET", body: [String: Any]? = nil, auth: Bool = true) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: url)!)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if auth && !idToken.isEmpty { req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization") }
        if let body { req.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, _) = try await URLSession.shared.data(for: req)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }
    private var fsBase: String { "https://firestore.googleapis.com/v1/projects/\(Config.projectId)/databases/(default)/documents" }

    func signIn(email: String, password: String) async {
        busy = true; error = ""
        do {
            let r = try await request("https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=\(Config.apiKey)",
                method: "POST", body: ["email": email, "password": password, "returnSecureToken": true], auth: false)
            guard let token = r["idToken"] as? String, let localId = r["localId"] as? String else {
                error = "بيانات الدخول غير صحيحة"; busy = false; return
            }
            idToken = token; uid = localId; userEmail = email
            await loadAll()
        } catch { self.error = "تعذر الاتصال، تحقق من الإنترنت" }
        busy = false
    }
    func signOut() { uid = ""; idToken = ""; services = []; orders = [] }

    private func fields(_ doc: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (k, v) in (doc["fields"] as? [String: Any] ?? [:]) {
            let d = v as? [String: Any] ?? [:]
            out[k] = d["stringValue"] ?? d["integerValue"] ?? d["doubleValue"] ?? d["booleanValue"]
        }
        return out
    }
    private func num(_ v: Any?) -> Double { Double("\(v ?? 0)") ?? 0 }

    func loadAll() async {
        if let me = try? await request("\(fsBase)/users/\(uid)") {
            let f = fields(me); balance = num(f["balance"]); userName = f["name"] as? String ?? ""
        }
        if let r = try? await request("\(fsBase)/services?pageSize=200") {
            services = (r["documents"] as? [[String: Any]] ?? []).map { doc in
                let f = fields(doc)
                return Service(id: (doc["name"] as? String ?? "").components(separatedBy: "/").last ?? UUID().uuidString,
                    name: f["name"] as? String ?? "", category: f["category"] as? String ?? "",
                    desc: f["desc"] as? String ?? "", price: num(f["price"]),
                    salePrice: f["salePrice"] == nil ? nil : num(f["salePrice"]),
                    icon: f["icon"] as? String ?? "", pricingMode: f["pricingMode"] as? String ?? "fixed")
            }
        }
        await loadOrders(); await loadTopups(); await loadChat()
    }
    func loadOrders() async {
        let q: [String: Any] = ["structuredQuery": ["from": [["collectionId": "orders"]],
            "where": ["fieldFilter": ["field": ["fieldPath": "uid"], "op": "EQUAL", "value": ["stringValue": uid]]],
            "limit": 100]]
        if let r = try? await request("\(fsBase):runQuery", method: "POST", body: q),
           let rows = r["rows"] as? [[String: Any]] { _ = rows }
        // runQuery يرجع مصفوفة، نتعامل معها بطلب خام
        var req = URLRequest(url: URL(string: "\(fsBase):runQuery")!)
        req.httpMethod = "POST"; req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: q)
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            orders = arr.compactMap { row in
                guard let doc = row["document"] as? [String: Any] else { return nil }
                let f = fields(doc)
                return Order(id: (doc["name"] as? String ?? "").components(separatedBy: "/").last ?? "",
                    serviceName: f["serviceName"] as? String ?? "", price: num(f["price"]),
                    status: f["status"] as? String ?? "", targetData: f["targetData"] as? String ?? "",
                    replyNote: f["replyNote"] as? String ?? "",
                    quotedPrice: f["quotedPrice"] == nil ? nil : num(f["quotedPrice"]))
            }
        }
    }
    func loadTopups() async {
        let q: [String: Any] = ["structuredQuery": ["from": [["collectionId": "topups"]],
            "where": ["fieldFilter": ["field": ["fieldPath": "uid"], "op": "EQUAL", "value": ["stringValue": uid]]], "limit": 100]]
        var req = URLRequest(url: URL(string: "\(fsBase):runQuery")!)
        req.httpMethod = "POST"; req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: q)
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            topups = arr.compactMap { row in
                guard let doc = row["document"] as? [String: Any] else { return nil }
                let f = fields(doc); return (num(f["amount"]), f["status"] as? String ?? "")
            }
        }
    }
    /// طلب خدمة: ثابتة تُخصم فوراً، وتسعير بعد الطلب يُرسل دون خصم
    func order(_ s: Service, target: String) async -> String {
        if !s.isQuote && balance < s.effectivePrice { return "insufficient" }
        let orderId = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(20)).lowercased()
        var writes: [[String: Any]] = []
        if !s.isQuote {
            writes.append(["transform": ["document": "projects/\(Config.projectId)/databases/(default)/documents/users/\(uid)",
                "fieldTransforms": [["fieldPath": "balance", "increment": ["doubleValue": -s.effectivePrice]]]]])
        }
        writes.append(["update": ["name": "projects/\(Config.projectId)/databases/(default)/documents/orders/\(orderId)",
            "fields": ["uid": ["stringValue": uid], "userEmail": ["stringValue": userEmail],
                "userName": ["stringValue": userName], "serviceId": ["stringValue": s.id],
                "serviceName": ["stringValue": s.name], "unitPrice": ["doubleValue": s.isQuote ? 0 : s.effectivePrice],
                "quantity": ["integerValue": "1"], "price": ["doubleValue": s.isQuote ? 0 : s.effectivePrice],
                "targetData": ["stringValue": target], "status": ["stringValue": s.isQuote ? "بانتظار التسعير" : "قيد المعالجة"],
                "pricingMode": ["stringValue": s.pricingMode], "replyNote": ["stringValue": ""],
                "createdAt": ["timestampValue": ISO8601DateFormatter().string(from: Date())]]]])
        _ = try? await request("\(fsBase):commit", method: "POST", body: ["writes": writes])
        await loadAll(); return orderId
    }
    func decideQuote(_ o: Order, accept: Bool) async {
        // الموافقة تخصم السعر المحدد وتحوّل الطلب لقيد المعالجة، الرفض يلغيه دون خصم
        let price = o.quotedPrice ?? 0
        var writes: [[String: Any]] = []
        if accept {
            writes.append(["transform": ["document": "projects/\(Config.projectId)/databases/(default)/documents/users/\(uid)",
                "fieldTransforms": [["fieldPath": "balance", "increment": ["doubleValue": -price]]]]])
        }
        writes.append(["update": ["name": "projects/\(Config.projectId)/databases/(default)/documents/orders/\(o.id)",
            "fields": ["status": ["stringValue": accept ? "قيد المعالجة" : "ملغي"], "price": ["doubleValue": accept ? price : 0]]],
            "updateMask": ["fieldPaths": ["status", "price"]]])
        _ = try? await request("\(fsBase):commit", method: "POST", body: ["writes": writes])
        await loadAll()
    }
    func topup(amount: Double, ref: String) async {
        let id = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(20)).lowercased()
        _ = try? await request("\(fsBase)/topups?documentId=\(id)", method: "POST", body: ["fields": [
            "uid": ["stringValue": uid], "userEmail": ["stringValue": userEmail], "userName": ["stringValue": userName],
            "amount": ["doubleValue": amount], "refNumber": ["stringValue": ref],
            "status": ["stringValue": "قيد المراجعة"],
            "createdAt": ["timestampValue": ISO8601DateFormatter().string(from: Date())]]])
        await loadTopups()
    }
    func askAssistant(_ text: String) async -> String {
        var req = URLRequest(url: URL(string: Config.assistantURL)!)
        req.httpMethod = "POST"; req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !idToken.isEmpty { req.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization") }
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["message": text])
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let r = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return r["reply"] as? String ?? "عذراً، صار خلل"
        }
        return "عذراً، صار خلل بالاتصال"
    }
    func loadChat() async {
        if let r = try? await request("\(fsBase)/chats/\(uid)/msgs?pageSize=100") {
            messages = (r["documents"] as? [[String: Any]] ?? []).map { doc in
                let f = fields(doc)
                return ChatMsg(id: (doc["name"] as? String ?? "").components(separatedBy: "/").last ?? UUID().uuidString,
                    text: f["text"] as? String ?? "", fromAdmin: (f["from"] as? String) == "admin")
            }
        }
    }
    func sendChat(_ text: String) async {
        let id = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(20)).lowercased()
        _ = try? await request("\(fsBase)/chats/\(uid)/msgs?documentId=\(id)", method: "POST", body: ["fields": [
            "text": ["stringValue": text], "from": ["stringValue": "user"],
            "createdAt": ["timestampValue": ISO8601DateFormatter().string(from: Date())]]])
        await loadChat()
    }
}
