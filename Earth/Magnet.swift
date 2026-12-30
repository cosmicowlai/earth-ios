import SwiftUI
import CoreLocation

@MainActor final class Magnet: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let gps = CLLocationManager()
    private weak var earth: Earth?
    private var owner: String?
    private var last = Date.distantPast
    private var send: Task<Void,Never>?
    private var refresh: Task<Void,Never>?
    @Published var permitted = false
    @Published var paused = false
    @Published var issue = ""
    @Published var revision = 0

    override init() {
        super.init()
        gps.desiredAccuracy = kCLLocationAccuracyHundredMeters
        gps.delegate = self
        check()
    }
    func authorize() {
        if gps.authorizationStatus == .notDetermined { gps.requestWhenInUseAuthorization() }
        else if !permitted, let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
    private func check() {
        permitted = [.authorizedAlways,.authorizedWhenInUse].contains(gps.authorizationStatus)
        if !permitted { stop() }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.check() }
    }
    func stop() {
        gps.stopUpdatingLocation()
        owner = nil
        send?.cancel()
        send = nil
        refresh?.cancel()
        refresh = nil
        last = .distantPast
        issue = ""
    }
    func sync(_ earth: Earth, active: Bool) {
        guard let me = earth.user, let prefs = earth.preferences,
              prefs.allowsMagnet(user: me, active: active, authorized: permitted, paused: paused)
        else { stop(); return }
        guard owner != me.id else { return }
        stop()
        owner = me.id
        self.earth = earth
        gps.startUpdatingLocation()
        refresh = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                guard let self, self.owner == me.id else { return }
                if Date().timeIntervalSince(self.last) >= 59 {
                    self.gps.stopUpdatingLocation()
                    self.gps.startUpdatingLocation()
                }
            }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            if self.owner != nil { self.issue = "Unable to update Magnet. Retrying automatically." }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let point = locations.last, point.horizontalAccuracy >= 0,
              abs(point.timestamp.timeIntervalSinceNow) < 30 else { return }
        Task { @MainActor in self.publish(point.coordinate) }
    }
    private func publish(_ point: CLLocationCoordinate2D) {
        guard let earth, let owner, owner == earth.user?.id, permitted, !paused,
              earth.preferences?.magnetMode == true, earth.preferences?.location == true,
              UIApplication.shared.applicationState == .active,
              send == nil, Date().timeIntervalSince(last) >= 10 else { return }
        send = Task {
            defer { if !Task.isCancelled { send = nil } }
            do {
                try Task.checkCancellation()
                try await earth.post("magnet/location", ["latitude":(point.latitude * 1000).rounded()/1000,
                                                         "longitude":(point.longitude * 1000).rounded()/1000])
                try Task.checkCancellation()
                last = Date()
                issue = ""
                revision += 1
            } catch { if !Task.isCancelled { issue = error.localizedDescription } }
        }
    }
}

struct MagnetSettings: View {
    @EnvironmentObject var earth: Earth
    @EnvironmentObject var magnet: Magnet
    let prefs: Preferences
    @State private var radius: Double?
    @State private var error = ""
    @State private var busy = false
    func save(_ fields: [String:Any]) {
        guard !busy else { return }
        busy = true
        if fields["magnetMode"] as? Bool == false { magnet.stop() }
        Task {
            defer { busy = false; radius = nil }
            do {
                earth.preferences = try await earth.request("settings", fields)
                earth.revision += 1
                error = ""
            } catch { self.error = error.localizedDescription }
        }
    }
    func toggle(_ title: String, _ key: String, _ value: Bool) -> some View {
        Toggle(title, isOn: Binding(get: { value }, set: { save([key:$0]) }))
    }
    var body: some View {
        Section("Preferences") {
            toggle("Vixen mode", "vixenMode", prefs.vixenMode).disabled(!prefs.canUseVixen)
            Text(prefs.canUseVixen ? "Only show women-only plans published by women." : "Available to women after profile verification.").font(.caption)
            toggle("Peers mode", "peersMode", prefs.peersMode)
            Text("Only show plans published by individuals.").font(.caption)
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
        }.disabled(busy)
        Section("Location") {
            Toggle("Share city", isOn: Binding(get: { prefs.location }, set: { enabled in
                if enabled { magnet.authorize() }
                save(enabled ? ["location":true] : ["location":false,"magnetMode":false])
            }))
            if prefs.location && !magnet.permitted {
                Button("Allow location while using Earth") { magnet.authorize() }
            }
            ActionButton("Clear saved location") {
                magnet.stop()
                try await earth.post("settings/forget-location")
                earth.preferences = try await earth.request("settings")
                earth.locationReset += 1
                earth.revision += 1
            }
        }.disabled(busy)
        if prefs.magnetAvailable != false {
            Section("Magnet") {
                Text("Meet nearby adults who opt in for travel or social plans. Earth sends your location while open.").font(.footnote)
                toggle("Magnet mode", "magnetMode", prefs.magnetMode)
                    .disabled(!prefs.magnetMode && (!prefs.location || !magnet.permitted || earth.user?.eligible != true))
                if earth.user?.eligible != true { Text("Adults who accept the Community Rules can participate.") }
                else if !prefs.location || !magnet.permitted { Text("Enable location sharing and allow device location for Pulls.") }
                if prefs.magnetMode {
                    Toggle("Pause on this device", isOn: $magnet.paused)
                    if !magnet.issue.isEmpty { Text(magnet.issue) }
                    let value = radius ?? Double(prefs.magnetRadiusKm)
                    Text("Pull radius · \(Int(value)) km")
                    Slider(value: Binding(get: { value }, set: { radius = $0 }), in: 1...500, step: 1, onEditingChanged: { editing in
                        if !editing, let radius { save(["magnetRadiusKm":Int(radius)]) }
                    }).accessibilityLabel("Pull radius in kilometers")
                    Picker("Release", selection: Binding(get: { prefs.magnetRelease }, set: { save(["magnetRelease":$0]) })) {
                        Text("When out of range").tag("out-of-range")
                        Text("After a day").tag("day")
                        Text("After a week").tag("week")
                        Text("Never").tag("never")
                    }
                    Text("Release removes pending Pulls for both travelers.").font(.caption)
                    NavigationLink("View Pulls") { Pulls() }
                }
            }.disabled(busy)
        }
    }
}

struct Pulls: View {
    @EnvironmentObject var earth: Earth
    @EnvironmentObject var magnet: Magnet
    @State private var feed: PullFeed?
    @State private var error = ""
    func load() async {
        do { feed = try await earth.request("magnet/pulls"); error = "" }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    var body: some View {
        List {
            if !magnet.issue.isEmpty { Text(magnet.issue) }
            if magnet.paused || !magnet.permitted { Text("Location updates are paused.") }
            if !error.isEmpty { Text(error) }
            if let feed {
                if !feed.enabled { Text("Enable Magnet in Settings.") }
                else if feed.threads.isEmpty { ContentUnavailableView("No Pulls yet", systemImage: "person.2") }
                else {
                    ForEach(feed.threads) { thread in
                        NavigationLink {
                            Introduction(id: thread.id)
                        } label: {
                            HStack {
                                if let avatar = thread.otherAvatarUrl {
                                    Picture(path: avatar).frame(width: 46,height: 46).clipShape(Circle())
                                }
                                VStack(alignment: .leading) {
                                    Text(thread.otherName).bold()
                                    Text(thread.last == nil ? "Travel & social introduction" : thread.subtitle).lineLimit(2)
                                }
                                if thread.unread > 0 { Image(systemName: "circle.fill").foregroundStyle(.tint) }
                            }
                        }
                    }
                }
            } else if error.isEmpty { ProgressView() }
        }.navigationTitle("Pulls").refreshable { await load() }
            .task(id: magnet.revision) {
                while !Task.isCancelled {
                    await load()
                    do { try await Task.sleep(for: .seconds(20)) } catch { return }
                }
            }
    }
}

struct Introduction: View {
    let id: String
    @EnvironmentObject var earth: Earth
    @Environment(\.dismiss) var dismiss
    @State private var profile: Person?
    @State private var detail: Conversation?
    @State private var text = ""
    @State private var error = ""
    @State private var promoted: String?
    var path: String { "magnet/pulls/" + id }
    func load() async {
        guard let user = earth.user else { return }
        do {
            var result: Conversation = try await earth.request(path)
            profile = try await earth.request(path + "/profile")
            try await earth.decode(&result, viewer: user.id)
            detail = result
            error = ""
        } catch { profile = nil; detail = nil; self.error = error.localizedDescription }
    }
    func decide(_ status: String) async throws {
        let result: ThreadResult = try await earth.request(path + "/respond", ["status":status])
        if let thread = result.threadId { promoted = thread } else { dismiss() }
    }
    var body: some View {
        if let promoted { Chat(id: promoted) }
        else {
            List {
                if !error.isEmpty { Text(error) }
                if let person = profile, let detail, let me = earth.user {
                    if let cover = person.coverUrl { Picture(path: cover).frame(height: 160) }
                    if let avatar = person.avatarUrl { Picture(path: avatar).frame(width: 88,height: 88).clipShape(Circle()) }
                    Text(person.name).font(.title.bold())
                    Text(person.bio ?? "")
                    Text(((person.languages ?? []) + (person.interests ?? [])).joined(separator: " · "))
                    ProfileSummary(person: person)
                    if let request = detail.messageRequest {
                        ForEach(detail.messages) { Text($0.text) }
                        if request.isRecipient {
                            ActionButton("Accept") { try await decide("accepted") }
                            ActionButton("Decline") { try await decide("declined") }
                        } else { Text("Request pending") }
                    } else {
                        TextField("Introduce yourself", text: $text, axis: .vertical)
                        ActionButton("Send request") {
                            let message = try await earth.transport(me.id, person.id, text)
                            try await earth.post(path + "/request", ["text":message])
                            await load()
                        }.disabled(text.isEmpty || text.utf16.count > 2000)
                    }
                    Report(path: "profiles/\(person.id)/report")
                    ActionButton("Block traveler") {
                        try await earth.post("settings/blocks/\(person.id)/block")
                        earth.revision += 1
                        dismiss()
                    }
                } else if error.isEmpty { ProgressView() }
            }.navigationTitle("Travel & social introduction").task { await load() }.refreshable { await load() }
        }
    }
}
