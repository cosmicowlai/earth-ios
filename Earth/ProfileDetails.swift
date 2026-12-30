import SwiftUI

struct ProfileSummary: View {
    let person: Person
    var body: some View {
        if person.avatarVerified == true { Label("Photo verified", systemImage: "checkmark.seal.fill") }
        else if person.privateVerified == true { Label("Privately verified", systemImage: "checkmark.seal") }
        if let gender = person.gender { Text(gender.capitalized) }
        if let date = person.joinedAt { Text("Joined " + String(date.prefix(10))).font(.caption) }
        if person.active == true { Label("Active now",systemImage:"circle.fill").foregroundStyle(.green) }
        else if let seen = person.lastSeen { Text("Last seen " + String(seen.prefix(10))).font(.caption) }
        if let age = person.age { Text("Age \(age)") }
        if let rating = person.averageRating { Text(String(format: "★ %.1f · %d reviews",rating,person.reviewCount ?? 0)) }
        if let badges = person.badges, !badges.isEmpty {
            NavigationLink("Collected badges · \(badges.count)") {
                List(badges) { badge in
                    HStack {
                        Image("badge-" + badge.id).resizable().scaledToFit().frame(width: 78,height: 78)
                        VStack(alignment: .leading) {
                            Text(badge.name).bold()
                            Text(badge.description).font(.subheadline)
                            Text("Trips required · \(badge.completedTripsRequired)").font(.caption)
                        }
                    }
                }.navigationTitle("Collected badges")
            }
        }
    }
}

struct Interests: View {
    let groups: [InterestGroup]
    @Binding var selected: [String]
    var body: some View {
        List {
            ForEach(groups, id: \.category) { group in
                Section(group.category) {
                    ForEach(group.interests, id: \.self) { item in
                        let active = selected.contains(item)
                        Button {
                            if active { selected.removeAll { $0 == item } }
                            else if selected.count < 5 { selected.append(item) }
                        } label: { Label(item, systemImage: active ? "checkmark.circle.fill" : "circle") }
                            .disabled(!active && selected.count >= 5)
                    }
                }
            }
        }.navigationTitle("Interests · \(selected.count)/5")
    }
}

struct PlanDestination: View {
    @EnvironmentObject var earth: Earth
    let path: String
    @State private var plan: Plan?
    @State private var error = ""
    var body: some View {
        Group {
            if let plan { Detail(plan: plan) }
            else if !error.isEmpty { Text(error) }
            else { ProgressView() }
        }.task {
            do { plan = try await earth.request(path) } catch { self.error = error.localizedDescription }
        }
    }
}

struct ContactTraveler: View {
    @EnvironmentObject var earth: Earth
    let person: Person
    let contact: Contact
    @State private var thread: String?
    @State private var text = ""
    var body: some View {
        if let id = thread ?? contact.threadId { NavigationLink("Open conversation") { Chat(id: id) } }
        else if earth.pending.contains(where: { $0.peer == person.id }) { Text("Queued for encrypted delivery") }
        else if earth.user != nil {
            if contact.privateChat != true { TextField("Message", text: $text, axis: .vertical) }
            ActionButton("Message traveler") {
                if contact.privateChat != true, let activity = contact.activityId {
                    let type = contact.kind == "trip" ? "trips" : "quickies"
                    thread = try await earth.contact(type + "/" + activity + "/message", peer: person.id, text: text)
                } else {
                    let result: ThreadResult = try await earth.request("profiles/\(person.id)/message-request", [:])
                    thread = result.threadId ?? result.id
                }
            }.disabled(contact.privateChat != true && text.isEmpty)
        }
    }
}

struct Completed: View {
    struct Page: Decodable { let trips: [TripSummary]; let nextOffset: Int? }
    @EnvironmentObject var earth: Earth
    let person: Person
    @State private var more = [TripSummary]()
    @State private var done = false
    var body: some View {
        let trips = (person.completedTrips ?? []) + more
        Section("Completed trips") {
            ForEach(trips) { trip in
                NavigationLink(trip.title) { PlanDestination(path: "trips/" + trip.id) }
            }
            if !done && trips.count < (person.completedCount ?? 0) {
                ActionButton("More trips") {
                    let page: Page = try await earth.request("profiles/\(person.id)/completed-trips?offset=\(trips.count)")
                    more += page.trips
                    done = page.nextOffset == nil
                }
            }
        }
    }
}

struct LanguagePicker: View {
    @Binding var selected: [String]
    @State private var query = ""
    static let choices: [String] = {
        let locale = Locale(identifier:"en")
        let names = ["cmn":"Mandarin","yue":"Cantonese"]
        let codes = "aa ab ae af ak am an ar as ase av ay az ba be bfi bg bh bi bm bn bo br bs ca ce ch cmn co cr cs cu cv cy da de dv dz ee el en eo es et eu fa ff fi fil fj fo fr fy ga gd gl gn gsw gu gv ha he hi ho hr ht hu hy hz ia id ie ig ii ik io is it iu ja jv ka kg ki kj kk kl km kn ko kr ks ku kv kw ky la lb lg li ln lo lt lu lv mg mh mi mk ml mn mr ms mt my na nb nd ne ng nl nn no nr nv ny oc oj om or os pa pi pl ps pt qu rm rn ro ru rw sa sc sd se sg si sk sl sm sn so sq sr ss st su sv sw ta te tg th ti tk tl tn to tr ts tt tw ty ug uk ur uz ve vi vo wa wo xh yi yo yue za zh zu".components(separatedBy:" ")
        return Array(Set(codes.map { names[$0] ?? locale.localizedString(forLanguageCode:$0) ?? $0 })).sorted()
    }()
    var body: some View {
        List(Self.choices.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) },id: \.self) { name in
            let active = selected.contains(name)
            Button {
                if active { selected.removeAll { $0 == name } }
                else if selected.count < 20 { selected.append(name) }
            } label: { Label(name,systemImage: active ? "checkmark.circle.fill" : "circle") }
            .disabled(!active && selected.count >= 20)
        }.navigationTitle("Languages").searchable(text: $query)
    }
}
