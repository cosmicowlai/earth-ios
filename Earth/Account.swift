import SwiftUI

struct PolicyLink: View {
    let title: String
    let path: String
    static let pages: [String: String] = {
        guard let url = Bundle.main.url(forResource: "Policies", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String:String].self, from: data)) ?? [:]
    }()
    var body: some View {
        NavigationLink(title) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(Self.pages[path] ?? "Unable to load policy.").textSelection(.enabled)
                    Link("Contact Earth", destination: URL(string: "mailto:support@earth.com")!)
                    Link("Report a child safety concern", destination: URL(string: "mailto:grievances@cosmicowl.in")!)
                }.padding()
            }.navigationTitle(title)
        }
    }
}

struct Auth: View {
    static let rulesVersion = "2026-12-13"
    @State private var socialBusy = false
    struct Challenge: Decodable { let challengeId: String }
    struct Proof: Decodable { let signupToken: String }
    @EnvironmentObject var earth: Earth
    @Environment(\.dismiss) var dismiss
    @State private var mode = "Password"
    @State private var mobile = false
    @State private var contact = ""
    @State private var password = ""
    @State private var challenge = ""
    @State private var code = ""
    @State private var token = ""
    @State private var name = ""
    @State private var age = ""
    @State private var gender = "undisclosed"
    @State private var accepted = false
    var signup: Bool { mode == "Sign up" }
    var body: some View {
        NavigationStack {
            Form {
                if token.isEmpty && challenge.isEmpty && mode != "Reset" {
                    SocialLogin(register: signup, busy: $socialBusy)
                        .id(signup)
                }
                Group {
                if token.isEmpty {
                    if challenge.isEmpty {
                        Picker("Method", selection: $mode) {
                            ForEach(["Password","Code","Sign up","Reset"], id: \.self) { Text($0) }
                        }.pickerStyle(.segmented)
                        Picker("Contact", selection: $mobile) {
                            Text("Email").tag(false)
                            Text("Mobile").tag(true)
                        }.pickerStyle(.segmented).onChange(of: mobile) { contact = "" }
                        if mobile { MobileContact(address: $contact) }
                        else {
                            TextField("Email", text: $contact)
                                .keyboardType(.emailAddress).textContentType(.username)
                                .autocorrectionDisabled().textInputAutocapitalization(.never)
                        }
                    } else {
                        Text("Enter the code sent to \(contact).")
                        TextField("Verification code", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode)
                    }
                } else {
                    TextField("Name", text: $name).textContentType(.name)
                    TextField("Age", text: $age).keyboardType(.numberPad)
                    Picker("Gender", selection: $gender) {
                        Text("Prefer not to say").tag("undisclosed")
                        ForEach(["woman","man","other"], id: \.self) { Text($0.capitalized) }
                    }
                    PolicyLink(title: "Community Rules", path: "/community-rules")
                    PolicyLink(title: "Privacy", path: "/privacy")
                    Toggle("I’m 18 or older and agree to the Community Rules", isOn: $accepted)
                }
                if mode == "Password" || !token.isEmpty || (mode == "Reset" && !challenge.isEmpty) {
                    SecureField("Password", text: $password).textContentType(mode == "Password" ? .password : .newPassword)
                }
                ActionButton(buttonTitle) { try await submit() }
                    .disabled(!token.isEmpty && (!accepted || (Int(age) ?? 0) < 18))
                if !challenge.isEmpty {
                    Button("Start over") { challenge = ""; token = ""; code = ""; password = ""; accepted = false }
                }
                }.disabled(socialBusy)
            }.navigationTitle(signup ? "Create account" : "Sign in")
                .toolbar { Button("Cancel") { dismiss() }.disabled(socialBusy) }
                .interactiveDismissDisabled(socialBusy)
        }
    }
    var buttonTitle: String {
        if mode == "Password" { return "Sign in" }
        if !token.isEmpty { return "Create account" }
        return challenge.isEmpty ? "Send code" : "Verify code"
    }
    func submit() async throws {
        let address = contact.trimmingCharacters(in: .whitespacesAndNewlines)
        var fields: [String:Any] = [address.contains("@") ? "email" : "phone": address]
        if mode == "Password" {
            fields["password"] = password
            earth.user = try await earth.request("auth/login", fields)
        } else if challenge.isEmpty {
            fields["purpose"] = signup ? "signup" : mode == "Reset" ? "recovery" : "login"
            let result: Challenge = try await earth.request("auth/code", fields)
            challenge = result.challengeId
            return
        } else if !token.isEmpty {
            var registration: [String:Any] = ["name":name,"age":Int(age) ?? 0,"gender":gender,
                "signupToken":token,"rulesVersion":Self.rulesVersion]
            if !password.isEmpty { registration["password"] = password }
            earth.user = try await earth.request("auth/register", registration)
        } else {
            fields["challengeId"] = challenge
            fields["code"] = code
            if signup {
                let result: Proof = try await earth.request("auth/signup/verify", fields)
                token = result.signupToken
                return
            }
            if mode == "Reset" {
                fields["password"] = password
                try await earth.post("auth/recover", fields)
                challenge = ""
                code = ""
                mode = "Password"
                return
            }
            earth.user = try await earth.request("auth/login/code", fields)
        }
        earth.login = false
    }
}

struct SettingsView: View {
    @EnvironmentObject var earth: Earth
    @AppStorage("appearance") var appearance = "System"
    @AppStorage("guestNotifications") var guestNotifications = true
    @State private var blocked = [Person]()
    @State private var confirm = false
    @State private var error = ""
    @State private var busy = false
    func finish(_ deleting: Bool) async throws {
        try await earth.post(deleting ? "settings/delete-account" : "auth/logout")
        if let id = earth.user?.id {
            for key in ["publication." + id + ".quickie","publication." + id + ".trip"] {
                UserDefaults.standard.removeObject(forKey: key)
            }
            if deleting { earth.deleteIdentity(id); UserDefaults.standard.removeObject(forKey: earth.queueKey(id)) }
        }
        earth.pending = []
        earth.deliveryIssue = ""
        earth.registered = nil
        earth.user = nil
        earth.unread = 0
    }
    func setting(_ title: String, _ key: String, _ value: Bool) -> some View {
        Toggle(title, isOn: Binding(get: { value }, set: { next in
            busy = true
            Task {
                defer { busy = false }
                do { earth.preferences = try await earth.request("settings", [key: next]); error = "" }
                catch { self.error = error.localizedDescription }
            }
        })).disabled(busy)
    }
    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    ForEach(["System","Light","Dark"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)
                NavigationLink("Colors and fonts") { StyleOptions() }
                LabeledContent("Language", value: "English")
                if earth.user == nil {
                    Toggle("Notifications", isOn: $guestNotifications)
                    Button("Clear saved location") { earth.locationReset += 1 }
                    Button("Sign in") { earth.login = true }
                }
            }
            if !error.isEmpty { Text(error) }
            if let prefs = earth.preferences {
                MagnetSettings(prefs: prefs)
                Section("Payments") { NavigationLink("Purchases") { Purchases() } }
                Section("Privacy") {
                    setting("Profile picture", "profilePicture", prefs.profilePicture)
                    setting("Last seen", "lastSeen", prefs.lastSeen)
                    setting("Active status", "active", prefs.active)
                    setting("Read receipts", "readReceipts", prefs.readReceipts)
                    setting("Notifications", "notifications", prefs.notifications)
                    NavigationLink("Block list") {
                        List(blocked) { person in
                            ActionButton("Unblock \(person.name)") {
                                try await earth.post("settings/blocks/\(person.id)/unblock")
                                blocked.removeAll { $0.id == person.id }
                                earth.revision += 1
                            }
                        }.navigationTitle("Block list")
                    }
                }
            }
            Section("Help & feedback") {
                NavigationLink("Frequently asked questions") { Help() }
                PolicyLink(title: "About", path: "/about")
                PolicyLink(title: "Community Rules", path: "/community-rules")
                PolicyLink(title: "Privacy", path: "/privacy")
                PolicyLink(title: "Child Safety", path: "/child-safety")
                Link("Contact support", destination: URL(string: "mailto:support@earth.com")!)
            }
            if earth.user != nil {
                Section("Manage account") {
                    NavigationLink("Sign-in methods") { CredentialsView() }
                    ActionButton("Sign out") { try await finish(false) }
                    Button("Delete account", role: .destructive) { confirm = true }
                }
            }
        }.navigationTitle("Settings")
            .confirmationDialog("Delete your account and authored content permanently?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Delete account", role: .destructive) {
                    Task { do { try await finish(true) } catch { self.error = error.localizedDescription } }
                }
            } message: { Text("This cannot be undone. Some records may be retained for safety or legal reasons.") }
            .task {
                guard earth.user != nil else { return }
                do {
                    earth.preferences = try await earth.request("settings")
                    blocked = try await earth.request("settings/blocks")
                } catch { self.error = error.localizedDescription }
            }
    }
}

struct Report: View {
    @EnvironmentObject var earth: Earth
    let path: String
    var messageID: Int?
    var excerpt: String?
    @State private var category = "Other"
    @State private var reason = ""
    @State private var sent = false
    var body: some View {
        if sent { Text("Report sent") }
        else {
            DisclosureGroup("Report") {
                Picker("Reason", selection: $category) {
                    ForEach(["Harassment or bullying","Spam or scam","Impersonation","Inappropriate content","Unsafe behavior","Unwanted sexual contact","Child safety concern","Other"], id: \.self) { Text($0) }
                }
                if excerpt != nil { Text("Submitting shares the selected message with moderators.").font(.caption) }
                TextField("Tell Team Earth what happened", text: $reason, axis: .vertical)
                ActionButton("Submit report") {
                    var fields: [String:Any] = ["text":category + (reason.isEmpty ? "" : ": " + reason)]
                    fields["messageId"] = messageID
                    fields["excerpt"] = excerpt.map { String($0.prefix(2000)) }
                    try await earth.post(path, fields)
                    sent = true
                }.disabled(category == "Other" && reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }
}

struct Profile: View {
    @EnvironmentObject var earth: Earth
    @Environment(\.dismiss) var dismiss
    let person: Person
    @State private var data: Person?
    @State private var initialized = false
    @State private var bio = ""
    @State private var error = ""
    @State private var saved = false
    @State private var avatar: String?
    @State private var cover: String?
    @State private var languages = [String]()
    @State private var rating = 5
    @State private var reviewText = ""
    @State private var interests = [String]()
    @State private var moreReviews = [Review]()
    @State private var tripID = ""
    var path: String { "profiles/" + person.id }
    var body: some View {
        List {
            if !error.isEmpty { Text(error) }
            if let p = data {
                Section {
                    Picture(path: cover, fallback: "alpine-lake").frame(height: 150)
                    if let url = avatar { Picture(path: url).frame(width: 78, height: 78).clipShape(Circle()) }
                    Text(p.name).font(.title.bold())
                    Text(p.city ?? "")
                    ProfileSummary(person: p)
                    Text(((p.languages ?? []) + (p.interests ?? [])).joined(separator: " · "))
                    if p.id == earth.user?.id {
                        if p.privateVerificationStatus == "pending" { Text("Private verification pending") }
                        else if p.privateVerified != true { NavigationLink("Verify privately") { VerifyPhoto(userID: p.id, privately: true) } }
                        NavigationLink("Interests · \(interests.count)/5") { Interests(groups: p.interestGroups ?? [], selected: $interests) }
                        if p.avatarUrl != nil { NavigationLink("Verify profile photo") { VerifyPhoto(userID: p.id) } }
                        ProfilePhoto(title: "Profile picture", path: $avatar)
                        ProfilePhoto(title: "Cover photo", path: $cover)
                        NavigationLink("Languages · \(languages.count)/20") { LanguagePicker(selected: $languages) }
                        TextField("About me", text: $bio, axis: .vertical).onChange(of: bio) { saved = false }
                        ActionButton(saved ? "Saved" : "Save profile") {
                            var body: [String:Any] = ["bio":bio,"languages":languages,"interests":interests]
                            body["avatarUrl"] = avatar
                            body["coverUrl"] = cover
                            data = try await earth.request(path, body)
                            saved = true
                        }
                    } else {
                        Text(p.bio ?? "")
                        if let contact = p.messageContact { ContactTraveler(person: p, contact: contact) }
                        Report(path: path + "/report")
                        ActionButton("Block traveler") {
                            try await earth.post("settings/blocks/\(p.id)/block")
                            earth.revision += 1
                            dismiss()
                        }
                    }
                }
                if let trips = p.completedTrips, !trips.isEmpty {
                    Completed(person: p)
                }
                if let trips = p.eligibleReviewTrips, !trips.isEmpty {
                    Section("Write a review") {
                        Picker("Trip", selection: $tripID) {
                            Text("Choose a trip").tag("")
                            ForEach(trips) { Text($0.title).tag($0.id) }
                        }
                        Stepper("Rating · \(rating) / 5", value: $rating, in: 1...5)
                        TextField("Your experience", text: $reviewText, axis: .vertical)
                        ActionButton("Post review") {
                            data = try await earth.request(path + "/reviews", ["tripId":tripID,"rating":rating,"text":reviewText])
                            reviewText = ""
                            tripID = ""
                        }.disabled(tripID.isEmpty || !(20...1000).contains(reviewText.count))
                    }
                }
                Section("Reviews") {
                    let reviews = (p.reviews ?? []) + moreReviews
                    ForEach(reviews) { review in
                        VStack(alignment: .leading) {
                            Text("\(review.authorName) · ★ \(review.rating)").bold()
                            if let title = review.tripTitle { Text(title).font(.caption) }
                            Text(review.text)
                            if let author = review.authorId { NavigationLink("View reviewer") { TravelerDestination(id: author) } }
                            Report(path: "reports/reviews/" + review.id)
                        }
                    }
                    if reviews.count < (p.reviewCount ?? 0) {
                        ActionButton("More reviews") {
                            struct Page: Decodable { let reviews: [Review] }
                            let page: Page = try await earth.request(path + "/reviews?offset=\(reviews.count)")
                            moreReviews += page.reviews
                        }
                    }
                }
            } else if error.isEmpty { ProgressView() }
        }.navigationTitle(person.name)
            .task(id: data?.privateVerificationStatus) {
                guard data?.privateVerificationStatus == "pending" else { return }
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                    if let updated: Person = try? await earth.request(path) {
                        data = updated
                        if updated.privateVerificationStatus != "pending" { return }
                    }
                }
            }
            .onChange(of: interests) { saved = false }
            .onChange(of: languages) { saved = false }
            .onChange(of: avatar) { saved = false }
            .onChange(of: cover) { saved = false }
            .task {
            do {
                data = try await earth.request(path)
                guard !initialized else { return }
                initialized = true
                bio = data?.bio ?? ""
                interests = data?.interests ?? []
                avatar = data?.avatarUrl
                cover = data?.coverUrl
                languages = data?.languages ?? []
            }
            catch { self.error = error.localizedDescription }
        }
    }
}
