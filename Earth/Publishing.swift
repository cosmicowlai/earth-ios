import SwiftUI
import PhotosUI

struct Uploaded: Decodable { let url: String }

struct Composer: View {
    @EnvironmentObject var earth: Earth
    @Environment(\.dismiss) var dismiss
    let quick: Bool
    var editing: Plan?
    @State private var loaded = false
    @Environment(\.scenePhase) private var phase
    @State private var style = ""
    @State private var stay = ""
    @State private var initialMembers = 1
    @State private var extras = [String:String]()
    @State private var costs = [String:String]()
    private static let extraFields = ["meetingPoint","transport","languages","included","excluded","requirements"]
    private static let costFields = ["costAccommodation","costTransport","costFood"]

    func populate(_ plan: Plan) {
        style = plan.style ?? ""
        stay = plan.accommodation ?? ""
        title = plan.title
        place = plan.place
        origin = plan.origin ?? ""
        details = plan.description ?? ""
        itinerary = plan.itinerary ?? ""
        flexible = quick && plan.date == nil
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        start = f.date(from: plan.day + " " + (plan.time ?? "12:00")) ?? Date()
        hasEnd = plan.endDate != nil
        end = f.date(from: (plan.endDate ?? "") + " 12:00") ?? start
        tags = plan.tags ?? []
        photos = plan.photos ?? []
        size = plan.groupSize ?? 4
        initialMembers = plan.initialMembers ?? 1
        women = plan.womenOnly == true
        price = quick ? plan.price ?? "" : plan.budget.map { String($0) } ?? ""
        currency = plan.currency ?? "USD"
        extras = ["meetingPoint":plan.meetingPoint, "transport":plan.transport,"languages":plan.languages,
                  "included":plan.included,"excluded":plan.excluded,"requirements":plan.requirements].compactMapValues { $0 }
        costs = ["costAccommodation":plan.costAccommodation,"costTransport":plan.costTransport,
                 "costFood":plan.costFood].compactMapValues { $0.map { String($0) } }
    }
    @State private var title = ""
    @State private var place = ""
    @State private var origin = ""
    @State private var details = ""
    @State private var itinerary = ""
    @State private var price = ""
    @State private var currency = "USD"
    @State private var tags = [String]()
    @State private var photos = [String]()
    @State private var selection: PhotosPickerItem?
    @State private var uploading = false
    @State private var error = ""
    @State private var start = Date()
    @State private var end = Date()
    @State private var hasEnd = false
    @State private var flexible = false
    @State private var size = 4
    @State private var women = false
    @State private var eligible = false
    @State private var publicationKey = UUID().uuidString
    @State private var lastPayload: Data?

    private struct Draft: Codable {
        let saved: Date
        let title: String
        let place: String
        let origin: String
        let details: String
        let itinerary: String
        let price: String
        let currency: String
        let style: String
        let stay: String
        let tags: [String]
        let photos: [String]
        let start: Date
        let end: Date
        let hasEnd: Bool
        let flexible: Bool
        let size: Int
        let women: Bool
        let extras: [String:String]
        let costs: [String:String]
        let initialMembers: Int
        let publicationKey: String
        let lastPayload: Data?
    }
    private var draftKey: String {
        "publication." + (earth.user?.id ?? "") + (quick ? ".quickie" : ".trip")
    }
    private func clearDraft() {
        if editing == nil { UserDefaults.standard.removeObject(forKey: draftKey) }
    }
    private func saveDraft() {
        guard editing == nil, earth.user != nil else { return }
        let draft = Draft(saved: Date(),
            title: title,
            place: place,
            origin: origin,
            details: details,
            itinerary: itinerary,
            price: price,
            currency: currency,
            style: style,
            stay: stay,
            tags: tags,
            photos: photos,
            start: start,
            end: end,
            hasEnd: hasEnd,
            flexible: flexible,
            size: size,
            women: women,
            extras: extras,
            costs: costs,
            initialMembers: initialMembers,
            publicationKey: publicationKey,
            lastPayload: lastPayload)
        if let data = try? JSONEncoder().encode(draft) { UserDefaults.standard.set(data, forKey: draftKey) }
    }
    private func restoreDraft() {
        guard let data = UserDefaults.standard.data(forKey: draftKey),
              let draft = try? JSONDecoder().decode(Draft.self, from: data),
              Date().timeIntervalSince(draft.saved) < 86400 else { clearDraft(); return }
        title = draft.title
        place = draft.place
        origin = draft.origin
        details = draft.details
        itinerary = draft.itinerary
        price = draft.price
        currency = draft.currency
        style = draft.style
        stay = draft.stay
        tags = draft.tags
        photos = draft.photos
        start = draft.start
        end = draft.end
        hasEnd = draft.hasEnd
        flexible = draft.flexible
        size = draft.size
        women = draft.women
        extras = draft.extras
        costs = draft.costs
        initialMembers = draft.initialMembers
        publicationKey = draft.publicationKey
        lastPayload = draft.lastPayload
    }
    func upload(_ item: PhotosPickerItem) async {
        uploading = true
        defer { uploading = false; selection = nil }
        do {
            let path = try await earth.uploadPhoto(item)
            photos.append(path)
            error = ""
        } catch { self.error = error.localizedDescription }
    }
    func publish() async throws {
        guard let user = earth.user else { throw Problem("Sign in again.") }
        var body: [String:Any] = ["title":title,"tags":tags,"groupSize":size,"photos":photos,"womenOnly":women]
        if !details.isEmpty { body["description"] = details }
        if quick {
            body["city"] = place
            if !flexible {
                body["date"] = start.earthDay
                let clock = DateFormatter()
                clock.locale = Locale(identifier: "en_US_POSIX")
                clock.dateFormat = "HH:mm"
                body["time"] = clock.string(from: start)
            }
            if !price.isEmpty { body["price"] = price }
        } else {
            body["organizer"] = user.name
            body["location"] = place
            body["origin"] = origin
            body["startDate"] = start.earthDay
            body["initialMembers"] = initialMembers
            for (key,value) in extras where !value.isEmpty { body[key] = value }
            for (key,value) in costs where !value.isEmpty {
                guard let amount = Double(value), amount.isFinite, amount >= 0 else { throw Problem("Enter valid costs.") }
                body[key] = amount
            }
            if !style.isEmpty { body["style"] = style }
            if !stay.isEmpty { body["accommodation"] = stay }
            body["currency"] = currency
            if hasEnd { body["endDate"] = end.earthDay }
            if !itinerary.isEmpty { body["itinerary"] = itinerary }
            if !price.isEmpty {
                guard let amount = Double(price), amount.isFinite, amount >= 0 else { throw Problem("Enter a valid budget.") }
                body["budget"] = amount
            }
        }
        let payload = try JSONSerialization.data(withJSONObject: body, options: .sortedKeys)
        if lastPayload != payload { publicationKey = UUID().uuidString; lastPayload = payload }
        if let editing { try await earth.post(editing.path + "/change", body) }
        else { try await earth.post(quick ? "quickies" : "trips", body, key: publicationKey) }
        clearDraft()
        earth.revision += 1
        dismiss()
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Choose up to three tags") {
                    ForEach(categories(quick), id: \.self) { tag in
                        Button {
                            if tags.contains(tag) { tags.removeAll { $0 == tag } }
                            else if tags.count < 3 { tags.append(tag) }
                        } label: {
                            Label(tag, systemImage: tags.contains(tag) ? "checkmark.circle.fill" : "circle")
                        }.disabled(tags.count == 3 && !tags.contains(tag))
                    }
                }
                Section("The plan") {
                    TextField("Title", text: $title)
                    if quick { CityField(city: $place) } else { TextField("Traveling to", text: $place) }
                    if !quick { TextField("Traveling from", text: $origin) }
                    TextField("Description", text: $details, axis: .vertical).lineLimit(3...8)
                    if !quick { TextField("Itinerary", text: $itinerary, axis: .vertical) }
                    if eligible { Toggle("Women only", isOn: $women) }
                }
                Section("When") {
                    if quick { Toggle("Flexible date", isOn: $flexible) }
                    if !flexible {
                        DatePicker("Start", selection: $start, in: Calendar.current.startOfDay(for: Date())...,
                                   displayedComponents: quick ? [.date,.hourAndMinute] : [.date])
                            .onChange(of: start) { end = max(start,end) }
                    }
                    if !quick {
                        Toggle("Add end date", isOn: $hasEnd)
                        if hasEnd { DatePicker("End", selection: $end, in: start..., displayedComponents: .date) }
                    }
                }
                Section("Budget and group") {
                    Stepper("People · \(size)", value: $size, in: (quick ? 1...29 : 2...30)).onChange(of: size) { initialMembers = max(1,min(initialMembers, size-1)) }
                    TextField(quick ? "Price" : "Budget", text: $price).keyboardType(quick ? .default : .decimalPad)
                    if !quick {
                        Picker("Currency", selection: $currency) {
                            ForEach(["USD","EUR","GBP","INR","AUD","JPY"], id: \.self) { Text($0) }
                        }
                    }
                }
                if !quick {
                    Section("Trip details") {
                        Picker("Travel style", selection: $style) {
                            Text("Choose").tag("")
                            ForEach(["Adventure","Relaxed","Culture","Nature","City break","Nightlife","Spiritual","International"], id: \.self) { Text($0) }
                        }
                        Picker("Accommodation", selection: $stay) {
                            Text("Choose").tag("")
                            ForEach(["Hostel","Hotel","Apartment","Camping","Mixed"], id: \.self) { Text($0) }
                        }
                        Stepper("Already going · \(initialMembers)", value: $initialMembers, in: 1...max(1,size-1))
                        ForEach(Self.extraFields, id: \.self) { field in
                            TextField(field == "meetingPoint" ? "Meeting point" : field.capitalized, text: $extras[field, default: ""], axis: .vertical)
                        }
                    }
                    Section("Per head costs") {
                        ForEach(Self.costFields, id: \.self) { field in
                            TextField(String(field.dropFirst(4)), text: $costs[field, default: ""]).keyboardType(.decimalPad)
                        }
                    }
                }
                Section("Photos") {
                    ForEach(photos, id: \.self) { path in
                        Picture(path: path).frame(height: 140)
                            .swipeActions { Button("Remove", role: .destructive) { photos.removeAll { $0 == path } } }
                    }
                    PhotosPicker("Add photo", selection: $selection, matching: .images)
                        .disabled(uploading || photos.count >= 6)
                        .onChange(of: selection) { if let selection { Task { await upload(selection) } } }
                    if uploading { ProgressView() }
                    if !error.isEmpty { Text(error) }
                }
                ActionButton(editing == nil ? "Publish" : "Save changes") { try await publish() }
                    .disabled(uploading || tags.isEmpty || title.count < (quick ? 3 : 5) || place.count < 2 ||
                              (quick ? details.count < 10 : origin.count < 2))
            }.navigationTitle(editing != nil ? "Change plan" : quick ? "Publish Quickie" : "Publish trip")
                .toolbar { Button("Cancel") { clearDraft(); dismiss() } }
                .onChange(of: phase) { if phase == .background { saveDraft() } }
                .onAppear { if !loaded && editing == nil { restoreDraft(); loaded = true } }
                .task {
                    if !loaded, let editing { populate(editing); loaded = true }
                    let p: Preferences? = try? await earth.request("settings")
                    eligible = p?.gender == "woman"
                }
        }
    }
}

struct Detail: View {
    @EnvironmentObject var earth: Earth
    @State var plan: Plan
    @State private var edit = false
    @State private var hasAccepted = true
    @State private var message = ""
    @State private var seats = 1
    @State private var notice = ""
    @State private var thread: String?
    func refresh() async {
        do {
            plan = try await earth.request(plan.path)
            if let id = earth.user?.id, id == plan.publisher?.id {
                let entries: [Requests.Entry] = try await earth.request(plan.path + "/requests")
                hasAccepted = entries.contains { $0.status == "accepted" }
            }
        }
        catch { notice = error.localizedDescription }
    }
    func contact(_ request: Bool) async throws {
        guard let host = plan.publisher else { return }
        thread = try await earth.contact(plan.path + (request ? "/request" : "/message"),
                                         peer: host.id, text: message, seats: request ? seats : nil)
        message = ""
        notice = request ? "Request sent" : "Message sent"
        earth.revision += 1
        await refresh()
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Gallery(plan: plan)
                Host(plan: plan)
                if let host = plan.publisher { NavigationLink("View \(host.name)’s profile") { Profile(person: host) } }
                Label([plan.origin,plan.place].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " → "), systemImage: "mappin")
                if let end = plan.endDate { Text("Until \(end)") }
                if let time = plan.time { Text(time) }
                Text((plan.tags ?? []).joined(separator: " · ")).foregroundStyle(.secondary)
                if let budget = plan.budget { Text(budget, format: .currency(code: plan.currency ?? "USD")) }
                if let price = plan.price { Text(price) }
                PlanSections(plan: plan)
                if !notice.isEmpty { Text(notice) }
                actions
            }.padding()
        }.navigationTitle(plan.place).task(id: earth.revision) { await refresh() }
            .sheet(isPresented: $edit) { Composer(quick: plan.quick, editing: plan) }
    }
    @ViewBuilder var actions: some View {
        if earth.user == nil { Button("Sign in to connect") { earth.login = true }.buttonStyle(.borderedProminent) }
        else if earth.user?.id == plan.publisher?.id {
            if plan.cancelled != true { Boost(path: plan.path + "/boost") }
            NavigationLink("Manage requests") { Requests(plan: plan) }
            if plan.cancelled != true && !hasAccepted {
                Button("Change plan") { edit = true }
                ManagePlan(plan: plan, action: "cancel") { plan = $0 }
            }
        } else {
            if !plan.quick {
                ActionButton(plan.liked == true ? "Unlike" : "Like") {
                    try await earth.post(plan.path + "/like")
                    await refresh()
                }
            }
            if let status = plan.requestStatus { Text("Request · \(status)") }
            if let id = thread ?? plan.threadId { NavigationLink("Open conversation") { Chat(id: id) } }
            if earth.pending.contains(where: { $0.path.hasPrefix(plan.path + "/") }) {
                Text("Message queued for encrypted delivery.")
            } else if plan.cancelled != true && plan.publisher != nil {
                TextField("Write to \(plan.host)", text: $message, axis: .vertical).textFieldStyle(.roundedBorder)
                ActionButton("Send message") { try await contact(false) }.disabled(message.isEmpty)
                if plan.joined != true && plan.requestStatus == nil && plan.availability != "Full" {
                    if plan.quick {
                        ActionButton("Join Quickie") {
                            plan = try await earth.request(plan.path + "/join", [:])
                            earth.revision += 1
                        }.buttonStyle(.borderedProminent)
                    } else {
                        Stepper("Seats · \(seats)", value: $seats, in: 1...max(1, plan.spotsLeft ?? 1))
                        ActionButton("Request to join") { try await contact(true) }
                            .buttonStyle(.borderedProminent).disabled(message.isEmpty)
                    }
                }
            }
            if plan.joined == true && plan.cancelled != true {
                ManagePlan(plan: plan, action: "leave") { plan = $0 }
            }
            Report(path: "reports/" + plan.path)
        }
    }
}

struct Requests: View {
    struct Entry: Identifiable, Decodable {
        let id, userId, name, status: String
        let seats: Int
    }
    @EnvironmentObject var earth: Earth
    let plan: Plan
    @State private var entries = [Entry]()
    @State private var reasons = [String:String]()
    @State private var error = ""
    func load() async {
        do { entries = try await earth.request(plan.path + "/requests"); error = "" }
        catch { self.error = error.localizedDescription }
    }
    func decide(_ entry: Entry, decline: Bool) async throws {
        guard let user = earth.user else { return }
        var fields = ["status": decline ? "declined" : "accepted"]
        if decline {
            let reason = reasons[entry.id] ?? ""
            guard reason.count >= 10 else { throw Problem("Give a reason of at least 10 characters.") }
            fields["text"] = try await earth.transport(user.id, entry.userId, reason)
        }
        let path = plan.quick ? "activity-requests" : "requests"
        try await earth.post("\(path)/\(entry.id)/respond", fields)
        earth.revision += 1
        await load()
    }
    var body: some View {
        List {
            if !error.isEmpty { Text(error) }
            ForEach(entries) { entry in
                Section("\(entry.name) · \(entry.seats) seats") {
                    NavigationLink("View profile") { TravelerDestination(id: entry.userId) }
                    Text(entry.status.capitalized)
                    if entry.status == "accepted" {
                        ManagePlan(plan: plan, action: "remove", traveler: entry.userId) { _ in Task { await load() } }
                    }
                    if entry.status == "pending" {
                        ActionButton("Accept") { try await decide(entry, decline: false) }
                        TextField("Reason for declining", text: $reasons[entry.id, default: ""])
                        ActionButton("Decline") { try await decide(entry, decline: true) }
                    }
                }
            }
        }.navigationTitle("Requests").task { await load() }.refreshable { await load() }
    }
}
