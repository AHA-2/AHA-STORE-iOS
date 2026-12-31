import SwiftUI

// هوية الموقع نفسها كما في index.html (طبقة AHA UI):
// --bg:#020a18 --accent:#b4e80b --on-accent:#0a1200 --muted:#9fb3d1
// بطاقات زجاجية بتدرّج كحلي، كحلي فقط دون ثيم نهاري.
let bg = Color(red: 0.008, green: 0.039, blue: 0.094)          // #020a18
let accent = Color(red: 0.706, green: 0.910, blue: 0.043)      // #b4e80b
let onAccent = Color(red: 0.039, green: 0.071, blue: 0)        // #0a1200
let muted = Color(red: 0.624, green: 0.702, blue: 0.820)       // #9fb3d1
let glass1 = Color(red: 0.063, green: 0.227, blue: 0.439).opacity(0.55)
let glass2 = Color(red: 0.020, green: 0.086, blue: 0.188).opacity(0.82)
let glassBorder = Color(red: 0.49, green: 0.686, blue: 1.0).opacity(0.16)
let fieldBg = Color(red: 0.012, green: 0.055, blue: 0.125).opacity(0.72)
let liveGreen = Color(red: 0.133, green: 0.773, blue: 0.369)   // #22c55e

func fmt(_ v: Double) -> String { "\(Int(v).formatted()) د.ع" }

struct GlassCard: ViewModifier {
    var radius: CGFloat = 22
    func body(content: Content) -> some View {
        content
            .background(LinearGradient(colors: [glass1, glass2],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).stroke(glassBorder))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
    }
}
extension View { func glass(_ r: CGFloat = 22) -> some View { modifier(GlassCard(radius: r)) } }

struct SiteBackground: View {
    var body: some View {
        ZStack {
            bg
            Circle().fill(Color(red: 0.094, green: 0.431, blue: 0.824).opacity(0.38))
                .frame(width: 420, height: 420).blur(radius: 90)
                .offset(x: -170, y: -320)
            Circle().fill(Color(red: 0.039, green: 0.588, blue: 0.667).opacity(0.28))
                .frame(width: 400, height: 400).blur(radius: 90)
                .offset(x: 180, y: 340)
        }.ignoresSafeArea()
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        ZStack {
            SiteBackground()
            if store.signedIn { StoreHome() } else { LoginView() }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }
}

struct LoginView: View {
    @EnvironmentObject var store: Store
    @State private var email = ""; @State private var password = ""
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Spacer(minLength: 60)
                Text("AHA").font(.system(size: 30, weight: .black)).foregroundColor(onAccent)
                    .frame(width: 84, height: 84).background(accent)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .shadow(color: accent.opacity(0.35), radius: 18, y: 8)
                Text("متجر الحمداني").font(.title2.bold()).foregroundColor(.white)
                HStack(spacing: 5) {
                    Circle().fill(liveGreen).frame(width: 7, height: 7)
                    Text("فوري 24/7").font(.caption.bold()).foregroundColor(liveGreen)
                }
                VStack(spacing: 12) {
                    TextField("البريد الإلكتروني", text: $email)
                        .autocapitalization(.none).keyboardType(.emailAddress)
                        .padding(13).background(fieldBg).cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(glassBorder))
                        .foregroundColor(.white)
                    SecureField("كلمة المرور", text: $password)
                        .padding(13).background(fieldBg).cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(glassBorder))
                        .foregroundColor(.white)
                    if !store.error.isEmpty {
                        Text(store.error).font(.caption).foregroundColor(.red)
                    }
                    Button(store.busy ? "جارٍ الدخول..." : "تسجيل الدخول") {
                        Task { await store.signIn(email: email, password: password) }
                    }
                    .font(.headline.bold()).foregroundColor(onAccent)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(accent).cornerRadius(14).disabled(store.busy)
                    Link("افتح الموقع ↗", destination: URL(string: Config.storeURL)!)
                        .font(.caption.bold()).foregroundColor(accent)
                }.padding(18).glass(24)
            }.padding(.horizontal, 22)
        }
    }
}

// الشاشة الرئيسية = واجهة الموقع بالموبايل بالضبط
struct StoreHome: View {
    @EnvironmentObject var store: Store
    @State private var search = ""; @State private var cat = "الكل"
    @State private var sheet: SheetKind?
    @State private var selected: Service?
    enum SheetKind: String, Identifiable { case topup, history, orders, settings, support
        var id: String { rawValue } }
    var cats: [String] { ["الكل"] + Array(Set(store.services.map(\.category))).sorted() }
    var shown: [Service] { store.services.filter {
        (cat == "الكل" || $0.category == cat) &&
        (search.isEmpty || $0.name.contains(search) || $0.desc.contains(search)) } }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(spacing: 12) {
                    balanceCard
                    searchField
                    categoryTabs
                    HStack {
                        Text("الخدمات").font(.headline.bold()).foregroundColor(.white)
                        Spacer()
                        Text("\(shown.count) أداة").font(.caption).foregroundColor(muted)
                    }.padding(.horizontal, 16)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                              spacing: 10) {
                        ForEach(shown) { s in
                            ServiceCard(s: s).onTapGesture { selected = s }
                        }
                    }.padding(.horizontal, 16)
                    Spacer(minLength: 12)
                }.padding(.top, 12)
            }
            .refreshable { await store.loadAll() }
            bottomNav
        }
        .overlay(alignment: .bottomLeading) {
            Button { sheet = .support } label: {
                Text("💬").font(.title3)
                    .frame(width: 54, height: 54).background(accent)
                    .clipShape(Circle()).shadow(color: accent.opacity(0.4), radius: 12, y: 5)
            }.padding(.leading, 16).padding(.bottom, 86)
        }
        .sheet(item: $sheet) { k in
            switch k {
            case .topup: TopupSheet()
            case .history: HistorySheet()
            case .orders: OrdersSheet()
            case .settings: SettingsSheet()
            case .support: SupportSheet()
            }
        }
        .sheet(item: $selected) { s in ServiceSheet(s: s) }
    }

    var topBar: some View {
        HStack(spacing: 10) {
            Text("AHA").font(.system(size: 12, weight: .black)).foregroundColor(onAccent)
                .frame(width: 38, height: 38).background(accent)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(color: accent.opacity(0.35), radius: 10, y: 4)
            VStack(alignment: .leading, spacing: 1) {
                Text("متجر الحمداني").font(.subheadline.bold()).foregroundColor(.white)
                HStack(spacing: 5) {
                    Circle().fill(liveGreen).frame(width: 7, height: 7)
                    Text("فوري 24/7").font(.caption2.bold()).foregroundColor(liveGreen)
                }
            }
            Spacer()
            chip("🔔") { sheet = .orders }
            chip("⚙️") { sheet = .settings }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(bg.opacity(0.72))
        .overlay(alignment: .bottom) { Rectangle().fill(glassBorder).frame(height: 1) }
    }
    func chip(_ t: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(t).font(.system(size: 16)).frame(width: 38, height: 38).glass(13)
        }
    }

    var balanceCard: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("أهلاً بك\(store.userName.isEmpty ? "" : "، \(store.userName)")")
                    .font(.caption).foregroundColor(muted)
                Text("رصيدك").font(.caption2).foregroundColor(muted).padding(.top, 6)
                Text(fmt(store.balance)).font(.system(size: 27, weight: .black))
                    .foregroundColor(.white)
            }
            Spacer()
            Button("اشحن +") { sheet = .topup }
                .font(.subheadline.bold()).foregroundColor(onAccent)
                .padding(.horizontal, 22).frame(height: 44)
                .background(accent).cornerRadius(14)
                .shadow(color: accent.opacity(0.38), radius: 12, y: 6)
        }
        .padding(16).glass(22).padding(.horizontal, 16)
    }

    var searchField: some View {
        HStack(spacing: 8) {
            Text("🔍").foregroundColor(muted)
            TextField("ابحث عن خدمة...", text: $search).foregroundColor(.white)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(fieldBg).cornerRadius(16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(glassBorder))
        .padding(.horizontal, 16)
    }

    var categoryTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(cats, id: \.self) { c in
                    Button(c) { cat = c }
                        .font(.caption.bold())
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .foregroundColor(cat == c ? onAccent : Color(white: 0.83))
                        .background(cat == c ? AnyView(accent) : AnyView(Color.clear.glass(14)))
                        .cornerRadius(14)
                }
            }.padding(.horizontal, 16)
        }
    }

    var bottomNav: some View {
        HStack(spacing: 4) {
            navItem("💰", "تعبئة") { sheet = .topup }
            navItem("🧾", "السجل") { sheet = .history }
            navItem("🛒", "طلباتي") { sheet = .orders }
        }
        .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 4)
        .background(Color(red: 0.063, green: 0.075, blue: 0.110).opacity(0.95))
        .overlay(alignment: .top) { Rectangle().fill(glassBorder).frame(height: 1) }
    }
    func navItem(_ icon: String, _ title: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            VStack(spacing: 2) {
                Text(icon).font(.system(size: 18))
                Text(title).font(.system(size: 10, weight: .bold))
            }.foregroundColor(Color(white: 0.89))
            .frame(maxWidth: .infinity).padding(.vertical, 4)
        }
    }
}

struct ServiceCard: View {
    let s: Service
    var body: some View {
        VStack(spacing: 7) {
            Group {
                if let u = URL(string: s.icon), s.icon.hasPrefix("http") {
                    AsyncImage(url: u) { $0.resizable().scaledToFit() }
                        placeholder: { Text("🛠️").font(.title2) }
                } else {
                    Text(s.icon.isEmpty ? "🛠️" : s.icon).font(.title2)
                }
            }
            .frame(width: 52, height: 52).padding(6)
            .background(Color(red: 0.043, green: 0.051, blue: 0.075))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.05)))
            Text(s.name).font(.caption.bold()).foregroundColor(.white)
                .multilineTextAlignment(.center).lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .top)
            Text(s.isQuote ? "يُحدَّد بعد الطلب" : fmt(s.effectivePrice))
                .font(.caption2.bold()).foregroundColor(accent)
        }
        .padding(10).frame(maxWidth: .infinity).glass(22)
    }
}

struct SheetShell<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @Environment(\.dismiss) var dismiss
    var body: some View {
        ZStack {
            SiteBackground()
            VStack(spacing: 14) {
                Capsule().fill(Color(red: 0.63, green: 0.75, blue: 0.94).opacity(0.4))
                    .frame(width: 42, height: 4).padding(.top, 8)
                HStack {
                    Text(title).font(.headline.bold()).foregroundColor(.white)
                    Spacer()
                    Button("✕") { dismiss() }
                        .foregroundColor(muted).frame(width: 36, height: 36).glass(12)
                }
                ScrollView { content }
            }.padding(.horizontal, 18)
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
    }
}

struct ServiceSheet: View {
    @EnvironmentObject var store: Store
    let s: Service
    @State private var target = ""; @State private var msg = ""
    var body: some View {
        SheetShell(title: s.name) {
            VStack(alignment: .leading, spacing: 14) {
                if !s.desc.isEmpty {
                    Text(s.desc).font(.subheadline).foregroundColor(muted)
                }
                Text(s.isQuote ? "يُحدَّد السعر بعد مراجعة الطلب، دون خصم الآن"
                               : fmt(s.effectivePrice))
                    .font(.title3.bold()).foregroundColor(accent)
                TextField("أدخل بيانات التفعيل المطلوبة", text: $target)
                    .padding(13).background(fieldBg).cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(glassBorder))
                    .foregroundColor(.white)
                if !msg.isEmpty { Text(msg).font(.caption).foregroundColor(liveGreen) }
                Button(s.isQuote ? "اطلب الخدمة" : "اطلب الآن") {
                    Task {
                        let r = await store.order(s, target: target)
                        msg = r == "insufficient"
                            ? "رصيدك لا يكفي، عبّئ محفظتك أولاً من زر اشحن +"
                            : "تم إرسال طلبك ✓"
                    }
                }
                .font(.headline.bold()).foregroundColor(onAccent)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(accent).cornerRadius(14)
            }.padding(16).glass(22)
        }
    }
}

struct TopupSheet: View {
    @EnvironmentObject var store: Store
    @State private var amount = ""; @State private var ref = ""; @State private var msg = ""
    var body: some View {
        SheetShell(title: "تعبئة رصيد المحفظة") {
            VStack(spacing: 12) {
                Text("رصيدك الحالي: \(fmt(store.balance))")
                    .font(.subheadline.bold()).foregroundColor(accent)
                TextField("المبلغ المحول (د.ع)", text: $amount).keyboardType(.numberPad)
                    .padding(13).background(fieldBg).cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(glassBorder))
                    .foregroundColor(.white)
                TextField("آخر 6 أرقام من التحويل", text: $ref).keyboardType(.numberPad)
                    .padding(13).background(fieldBg).cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(glassBorder))
                    .foregroundColor(.white)
                if !msg.isEmpty { Text(msg).font(.caption).foregroundColor(liveGreen) }
                Button("إرسال طلب التعبئة") {
                    Task {
                        await store.topup(amount: Double(amount) ?? 0, ref: ref)
                        msg = "تم إرسال طلب التعبئة ✓"
                    }
                }
                .font(.headline.bold()).foregroundColor(onAccent)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(accent).cornerRadius(14)
            }.padding(16).glass(22)
        }
    }
}

struct OrdersSheet: View {
    @EnvironmentObject var store: Store
    var body: some View {
        SheetShell(title: "سجل مشترياتي وطلباتي") {
            VStack(spacing: 10) {
                if store.orders.isEmpty {
                    Text("لا توجد طلبات بعد").foregroundColor(muted).padding()
                }
                ForEach(store.orders) { o in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(o.serviceName).bold().foregroundColor(.white)
                            Spacer()
                            Text(o.status).font(.caption.bold()).foregroundColor(accent)
                        }
                        if !o.targetData.isEmpty {
                            Text(o.targetData).font(.caption).foregroundColor(muted)
                        }
                        if !o.replyNote.isEmpty {
                            Text("الرد: \(o.replyNote)").font(.caption).foregroundColor(liveGreen)
                        }
                        if let q = o.quotedPrice, o.status.contains("موافقة") {
                            Text("السعر المحدد لطلبك: \(fmt(q)) — لم يُخصم بعد")
                                .font(.caption.bold()).foregroundColor(.white)
                            HStack(spacing: 10) {
                                Button("موافقة وخصم ✅") {
                                    Task { await store.decideQuote(o, accept: true) }
                                }.font(.caption.bold()).foregroundColor(onAccent)
                                    .padding(.horizontal, 14).padding(.vertical, 9)
                                    .background(accent).cornerRadius(12)
                                Button("رفض ✕") {
                                    Task { await store.decideQuote(o, accept: false) }
                                }.font(.caption.bold()).foregroundColor(.white)
                                    .padding(.horizontal, 14).padding(.vertical, 9).glass(12)
                            }
                        } else {
                            Text(fmt(o.price)).font(.caption.bold()).foregroundColor(accent)
                        }
                    }.padding(14).frame(maxWidth: .infinity, alignment: .leading).glass(18)
                }
            }
        }
        .task { await store.loadOrders() }
    }
}

struct HistorySheet: View {
    @EnvironmentObject var store: Store
    var body: some View {
        SheetShell(title: "سجل طلبات التعبئة") {
            VStack(spacing: 10) {
                if store.topups.isEmpty {
                    Text("لا توجد طلبات تعبئة").foregroundColor(muted).padding()
                }
                ForEach(Array(store.topups.enumerated()), id: \.offset) { _, t in
                    HStack {
                        Text("💰 تعبئة محفظة").foregroundColor(.white)
                        Spacer()
                        Text("+\(fmt(t.amount))").bold().foregroundColor(liveGreen)
                        Text(t.status).font(.caption).foregroundColor(muted)
                    }.padding(14).glass(18)
                }
                Text("الحركات المالية").font(.headline.bold()).foregroundColor(.white)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                ForEach(store.orders) { o in
                    HStack {
                        Text(o.serviceName).foregroundColor(.white)
                        Spacer()
                        Text("-\(fmt(o.price))").bold().foregroundColor(.red)
                    }.padding(14).glass(18)
                }
            }
        }
        .task { await store.loadTopups() }
    }
}

struct SettingsSheet: View {
    @EnvironmentObject var store: Store
    var body: some View {
        SheetShell(title: "إعدادات حسابي") {
            VStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.userName).bold().foregroundColor(.white)
                    Text(store.userEmail).font(.caption).foregroundColor(muted)
                    Text("الرصيد: \(fmt(store.balance))").bold().foregroundColor(accent)
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading).glass(18)
                Link(destination: URL(string: Config.storeURL)!) {
                    Text("افتح الموقع ↗").bold().foregroundColor(onAccent)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(accent).cornerRadius(14)
                }
                Button("تسجيل الخروج", role: .destructive) { store.signOut() }
                    .font(.headline.bold()).foregroundColor(.red)
                    .frame(maxWidth: .infinity).padding(.vertical, 14).glass(14)
            }
        }
    }
}

struct SupportSheet: View {
    @EnvironmentObject var store: Store
    @State private var tab = 0; @State private var text = ""
    @State private var chat: [(String, Bool)] =
        [("أهلاً بيك بمتجر الحمداني 👋 شلون أقدر أساعدك؟", false)]
    var body: some View {
        SheetShell(title: "الدعم") {
            VStack(spacing: 12) {
                Picker("", selection: $tab) {
                    Text("المساعد الذكي").tag(0); Text("الدعم البشري").tag(1)
                }.pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 10) {
                    if tab == 0 {
                        ForEach(Array(chat.enumerated()), id: \.offset) { _, m in
                            bubble(m.0, mine: m.1)
                        }
                    } else {
                        ForEach(store.messages) { m in bubble(m.text, mine: !m.fromAdmin) }
                    }
                }
                HStack(spacing: 8) {
                    TextField("اكتب رسالتك...", text: $text)
                        .padding(11).background(fieldBg).cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(glassBorder))
                        .foregroundColor(.white)
                    Button("إرسال") {
                        let t = text; text = ""
                        guard !t.isEmpty else { return }
                        Task {
                            if tab == 0 {
                                chat.append((t, true))
                                chat.append((await store.askAssistant(t), false))
                            } else { await store.sendChat(t) }
                        }
                    }.font(.subheadline.bold()).foregroundColor(onAccent)
                        .padding(.horizontal, 16).padding(.vertical, 11)
                        .background(accent).cornerRadius(12)
                }
            }
        }
        .task { await store.loadChat() }
    }
    func bubble(_ t: String, mine: Bool) -> some View {
        Text(t).font(.subheadline).foregroundColor(mine ? onAccent : .white)
            .padding(11)
            .background(mine ? AnyView(accent) : AnyView(Color.clear.glass(14)))
            .cornerRadius(14)
            .frame(maxWidth: .infinity, alignment: mine ? .leading : .trailing)
    }
}
