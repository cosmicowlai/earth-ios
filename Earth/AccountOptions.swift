import SwiftUI

struct CredentialsView: View {
    struct Account: Decodable {
        let hasEmail, hasPhone, hasPassword: Bool
        let email, phone: String?
    }
    struct Authorization: Decodable { let accountToken: String }
    @EnvironmentObject var earth: Earth
    @State private var account: Account?
    @State private var current = ""
    @State private var method = "Password"
    @State private var target = ""
    @State private var password = ""
    @State private var challenge = ""
    @State private var code = ""
    @State private var token = ""
    @State private var notice = ""
    var destination: [String:String] { [method.lowercased():target] }
    var existing: [String:String] { [current.contains("@") ? "email" : "phone":current] }
    func reset() {
        token = ""
        code = ""
        challenge = ""
        password = ""
        target = ""
    }
    func step() async throws {
        let base = "settings/account/"
        if !token.isEmpty && method == "Password" {
            account = try await earth.request(base + "password", ["accountToken":token,"password":password])
        } else if challenge.isEmpty {
            var body: [String:Any] = token.isEmpty ? existing : destination
            body["purpose"] = token.isEmpty ? "account" : "link"
            if !token.isEmpty { body["accountToken"] = token }
            else if method != "Password" { body["target"] = destination }
            let result: Auth.Challenge = try await earth.request(base + "code", body)
            challenge = result.challengeId
            return
        } else {
            var proof = token.isEmpty ? existing : destination
            proof["challengeId"] = challenge
            proof["code"] = code
            if token.isEmpty {
                let result: Authorization = try await earth.request(base + "verify", proof)
                token = result.accountToken
                challenge = ""
                code = ""
                return
            }
            proof["accountToken"] = token
            account = try await earth.request(base + "contact", proof)
        }
        reset()
        method = "Password"
        notice = "Sign-in methods updated."
    }
    var body: some View {
        Form {
            if !notice.isEmpty { Text(notice) }
            if let account {
                Section("Sign-in methods") {
                    Text(account.email ?? (account.hasEmail ? "Email linked" : "No email linked"))
                    Text(account.phone ?? (account.hasPhone ? "Phone linked" : "No phone linked"))
                    Text(account.hasPassword ? "Password set" : "No password set")
                }
                if challenge.isEmpty && token.isEmpty {
                    Picker("Update", selection: $method) {
                        Text("Password").tag("Password")
                        if !account.hasEmail { Text("Email").tag("Email") }
                        if !account.hasPhone { Text("Phone").tag("Phone") }
                    }
                    TextField("Current email or phone", text: $current).textInputAutocapitalization(.never).autocorrectionDisabled()
                    if method != "Password" {
                        TextField(method == "Email" ? "New email" : "New mobile with country code", text: $target)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                } else if !challenge.isEmpty {
                    Text("Code sent to " + (token.isEmpty ? current : target))
                    TextField("Code", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                } else if method == "Password" {
                    SecureField("New password (15–128 characters)", text: $password).textContentType(.newPassword)
                }
                ActionButton(!challenge.isEmpty ? "Verify code" : !token.isEmpty && method == "Password" ? "Save password" : "Send code") {
                    try await step()
                }
                if !challenge.isEmpty || !token.isEmpty { Button("Start over") { reset() } }
            }
        }.navigationTitle("Sign-in methods").task {
            do {
                let result: Account = try await earth.request("settings/account")
                account = result
                current = result.email ?? result.phone ?? ""
            } catch { notice = error.localizedDescription }
        }
    }
}

struct Purchases: View {
    struct History: Decodable {
        let magnetAccessStatus: String
        let magnetValidUntil: Double?
        let purchases: [Purchase]
    }
    struct Purchase: Decodable, Identifiable {
        let id, product, currency: String
        let amount: Double
        let purchasedAt, validUntil, usedAt: Double?
    }
    @EnvironmentObject var earth: Earth
    @State private var history: History?
    @State private var error = ""
    func load() async {
        do { history = try await earth.request("billing/purchases"); error = "" }
        catch { self.error = error.localizedDescription }
    }
    var body: some View {
        List {
            if !error.isEmpty { Text(error) }
            if let history {
                Section("Magnet access") {
                    Text(history.magnetAccessStatus.capitalized)
                    if let until = history.magnetValidUntil { Text("Until \(Date(timeIntervalSince1970: until/1000).formatted())") }
                }
                if history.purchases.isEmpty { Text("No purchases yet.") }
                ForEach(history.purchases) { item in
                    VStack(alignment: .leading) {
                        Text(item.product.capitalized).bold()
                        Text(item.amount/100, format: .currency(code: item.currency))
                        if let date = item.purchasedAt { Text(Date(timeIntervalSince1970: date/1000).formatted()) }
                        if let until = item.validUntil { Text("Valid until \(Date(timeIntervalSince1970: until/1000).formatted())") }
                        if let used = item.usedAt { Text("Used \(Date(timeIntervalSince1970: used/1000).formatted())") }
                    }
                }
            }
        }.navigationTitle("Purchases").task { await load() }.refreshable { await load() }
    }
}

struct Boost: View {
    struct Status: Decodable { let boostedUntil: Double? }
    @EnvironmentObject var earth: Earth
    let path: String
    @State private var status: Status?
    @State private var error = ""
    @State private var confirm = false
    var body: some View {
        VStack(alignment: .leading) {
            if let until = status?.boostedUntil, until > Date().timeIntervalSince1970 * 1000 {
                Text("Boost active until \(Date(timeIntervalSince1970: until/1000).formatted())")
            } else if status != nil {
                DisclosureGroup("Boost") {
                    ActionButton("Apply an available boost") {
                        status = try await earth.request(path, [:])
                        earth.revision += 1
                    }
                }
            }
            if !error.isEmpty { Text(error) }
        }.task {
            do { status = try await earth.request(path) } catch { self.error = error.localizedDescription }
        }
    }
}

struct StyleOptions: View {
    @AppStorage("primary") var primary = 0xd52f2e
    @AppStorage("secondary") var secondary = 0xf7f8f8
    @AppStorage("tertiary") var tertiary = 0xd25656
    @AppStorage("bodyFont") var bodyFont = "DM Sans"
    @AppStorage("headingFont") var headingFont = "DM Sans"
    static func color(_ rgb: Int) -> Color {
        Color(red: Double(rgb >> 16)/255, green: Double((rgb >> 8) & 255)/255, blue: Double(rgb & 255)/255)
    }
    static func font(_ name: String, heading: Bool = false) -> Font {
        let style: Font.TextStyle = heading ? .title2 : .body
        if name == "DM Sans" { return .custom("DMSans-9ptRegular", size: heading ? 22 : 17, relativeTo: style) }
        return .system(style, design: name == "Serif" ? .serif : name == "Mono" ? .monospaced : .default)
    }
    func swatch(_ name: String, _ value: Binding<Int>) -> some View {
        ColorPicker(name, selection: Binding(get: { Self.color(value.wrappedValue) }, set: { color in
            let c = color.resolve(in: EnvironmentValues())
            func channel(_ v: Float) -> Int { Int((min(1,max(0,v))*255).rounded()) }
            value.wrappedValue = (channel(c.red) << 16) | (channel(c.green) << 8) | channel(c.blue)
        }), supportsOpacity: false)
    }
    var body: some View {
        Form {
            swatch("Primary", $primary)
            swatch("Secondary", $secondary)
            swatch("Tertiary", $tertiary)
            Picker("Body", selection: $bodyFont) { ForEach(["DM Sans","System","Serif","Mono"], id: \.self) { Text($0) } }
            Picker("Headings", selection: $headingFont) { ForEach(["DM Sans","System","Serif","Mono"], id: \.self) { Text($0) } }
            Button("Reset appearance") {
                primary = 0xd52f2e
                secondary = 0xf7f8f8
                tertiary = 0xd25656
                bodyFont = "DM Sans"
                headingFont = "DM Sans"
            }
        }.navigationTitle("Colors and fonts")
    }
}
