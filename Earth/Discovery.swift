import SwiftUI

func categories(_ quick: Bool) -> [String] {
    quick ? ["Cafe Hopping","Art","Music","Movies","Sports","Party","Others"]
          : ["Group trip","Road trip","Nature","Adventure","Culture","City break","Relaxed"]
}

struct Picture: View {
    @EnvironmentObject var earth: Earth
    let path: String?
    var fallback = "group"
    @State private var photo: UIImage?
    var body: some View {
        GeometryReader { proxy in
            Image(uiImage: photo ?? UIImage(named: fallback) ?? UIImage(named: "group")!)
                .resizable().scaledToFill().frame(width: proxy.size.width, height: proxy.size.height).clipped()
        }.task(id: path) {
            photo = nil
            if let path { photo = try? await earth.image(path) }
        }.accessibilityHidden(true)
    }
}

struct Host: View {
    let plan: Plan
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let avatar = plan.publisher?.avatarUrl {
                Picture(path: avatar).frame(width: 40, height: 40).clipShape(Circle())
            } else {
                Text(String(plan.host.prefix(1))).bold().frame(width: 40, height: 40)
                    .background(.tint.opacity(0.12), in: Circle())
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(plan.title).font(.headline).fixedSize(horizontal: false, vertical: true)
                Text("With \(plan.host)").foregroundStyle(.secondary)
                if let rating = plan.publisher?.averageRating {
                    Label(String(format: "%.1f", rating), systemImage: "star.fill")
                }
                if plan.womenOnly == true { Text("Women only").bold() }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing) {
                Text(plan.day.isEmpty ? "Flexible" : plan.day).monospacedDigit()
                Text(plan.availability).foregroundStyle(.tint).bold()
            }
        }.font(.caption)
    }
}

struct Card: View {
    let plan: Plan
    var body: some View {
        NavigationLink {
            Detail(plan: plan)
        } label: {
            VStack(spacing: 12) {
                Picture(path: plan.photos?.first, fallback: plan.cover)
                    .aspectRatio(1.65, contentMode: .fit)
                    .overlay(alignment: .bottomLeading) {
                        Label(plan.place, systemImage: "mappin").font(.subheadline.bold())
                            .padding(9).background(.regularMaterial, in: Capsule()).padding(12)
                    }.clipShape(RoundedRectangle(cornerRadius: 20))
                Host(plan: plan)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct PlanGrid: View {
    let plans: [Plan]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 290), spacing: 22, alignment: .top)], spacing: 26) {
            ForEach(plans) { Card(plan: $0) }
        }
    }
}

struct Feed: View {
    @EnvironmentObject var earth: Earth
    let quick: Bool
    @State private var plans: [Plan]?
    @State private var featured = [Plan]()
    @State private var nearby = [Plan]()
    @State private var error = ""
    @State private var query = ""
    @State private var city = ""
    @State private var tag = ""
    @State private var filters = false
    @State private var compose = false
    @State private var dated = false
    @State private var date = Date()
    @State private var people = 1
    @State private var women = false
    @State private var radius = 50
    var filtered: [Plan] {
        (plans ?? []).filter { plan in
            let searchable = [plan.title, plan.place, plan.origin ?? "", plan.host].joined(separator: " ")
            return (query.isEmpty || searchable.localizedCaseInsensitiveContains(query))
                && (tag.isEmpty || plan.tags?.contains(tag) == true || plan.type == tag || plan.style == tag)
                && (!dated || plan.day == date.earthDay)
                && (plan.groupSize ?? people) >= people && (!women || plan.womenOnly == true)
        }
    }
    var resource: String { quick ? "quickies" : "trips" }
    func load() async {
        error = ""
        do {
            plans = try await earth.request(resource)
            featured = try await earth.request(resource + "?featured=true")
            nearby = []
            if !city.isEmpty {
                var parts = URLComponents()
                parts.queryItems = [URLQueryItem(name: "originCity", value: city),
                                    URLQueryItem(name: "radiusKm", value: String(radius)),
                                    URLQueryItem(name: "aroundYou", value: "true")]
                nearby = try await earth.request(resource + "?" + (parts.percentEncodedQuery ?? ""))
            }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Image(systemName: "magnifyingglass")
                    TextField(quick ? "Search activities" : "Where to?", text: $query)
                    Button { filters = true } label: {
                        Label("Filters", systemImage: "slider.horizontal.3").labelStyle(.iconOnly).frame(width: 44, height: 44)
                    }
                }.padding(.horizontal, 16).background(.background, in: Capsule())
                    .overlay(Capsule().stroke(.quaternary)).shadow(color: .black.opacity(0.08), radius: 6, y: 3)
                Text(quick ? "Find your next little plan" : "Find your next adventure").font(.title2.bold())
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach([""] + categories(quick), id: \.self) { value in
                            Button(value.isEmpty ? "All" : value) { tag = value }
                                .buttonStyle(.bordered).buttonBorderShape(.capsule)
                                .tint(tag == value ? Color(red: 213/255, green: 47/255, blue: 46/255) : .secondary)
                        }
                    }
                }
                if !error.isEmpty {
                    Text(error)
                    ActionButton("Try again") { await load() }
                }
                if plans != nil {
                    results
                } else if error.isEmpty { ProgressView() }
                if !city.isEmpty {
                    Text("Around \(city)").font(.title2.bold())
                    if nearby.isEmpty { Text("No nearby plans found.") }
                    PlanGrid(plans: nearby)
                } else {
                    Button("Choose a city for Around you") { filters = true }
                }
            }.padding()
        }.refreshable { await load() }
            .task(id: earth.revision) { await load() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if earth.user == nil { earth.login = true } else { compose = true }
                    } label: { Label(quick ? "Publish Quickie" : "Publish trip", systemImage: "plus.circle.fill") }
                }
            }
            .sheet(isPresented: $compose) { Composer(quick: quick) }
            .sheet(isPresented: $filters, onDismiss: { Task { await load() } }) {
                NavigationStack {
                    Form {
                        Toggle("Choose date", isOn: $dated)
                        if dated { DatePicker("Date", selection: $date, displayedComponents: .date) }
                        Stepper("Group size \(people)+", value: $people, in: 1...50)
                        Toggle("Women only", isOn: $women)
                        Section("Around you") {
                            CityField(city: $city)
                            LocateButton(city: $city)
                            Stepper("Within \(radius) km", value: $radius, in: 10...500, step: 10)
                        }
                        Button("Clear filters") {
                            dated = false
                            women = false
                            people = 1
                            tag = ""
                            query = ""
                            city = ""
                            radius = 50
                        }
                    }.navigationTitle("Filters").toolbar { Button("Done") { filters = false } }
                }
            }
    }
    @ViewBuilder var results: some View {
        if filtered.isEmpty {
            ContentUnavailableView("No plans found", systemImage: "map", description: Text("Try a different search or share a plan."))
        } else if query.isEmpty && tag.isEmpty && !dated && !women && people == 1 {
            HStack {
                Text("Featured").font(.title2.bold())
                Spacer()
                NavigationLink("See all →") {
                    ScrollView { PlanGrid(plans: filtered).padding() }.navigationTitle(quick ? "Quickies" : "Travel together")
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach((featured.isEmpty ? filtered : featured).prefix(5)) { plan in
                        Card(plan: plan).containerRelativeFrame(.horizontal) { width, _ in min(420, width * 0.93) }
                    }
                }.scrollTargetLayout()
            }.scrollTargetBehavior(.viewAligned)
        } else { PlanGrid(plans: filtered) }
    }
}

struct SignInPrompt: View {
    @EnvironmentObject var earth: Earth
    let title: String
    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "person.crop.circle")
        } actions: {
            Button("Sign in") { earth.login = true }.buttonStyle(.borderedProminent)
        }
    }
}

struct PlanLists: Decodable { let published, joined, requested, requestedQuickies: [Plan] }

struct Plans: View {
    @EnvironmentObject var earth: Earth
    @State private var lists: PlanLists?
    @State private var tab = 0
    @State private var error = ""
    func load() async {
        do { lists = try await earth.request("plans"); error = "" }
        catch { self.error = error.localizedDescription }
    }
    var body: some View {
        if earth.user == nil { SignInPrompt(title: "Good things ahead.") }
        else {
            ScrollView {
                VStack(spacing: 20) {
                    Picker("Plans", selection: $tab) {
                        Text("Published").tag(0)
                        Text("Joined").tag(1)
                        Text("Requested").tag(2)
                    }.pickerStyle(.segmented)
                    if !error.isEmpty { Text(error) }
                    if let lists {
                        let items = [lists.published, lists.joined, lists.requested + lists.requestedQuickies][tab]
                        if items.isEmpty {
                            Text(["Your next trip starts with a plan.", "Good company is worth finding.", "No pending requests."][tab])
                        }
                        PlanGrid(plans: items)
                    } else if error.isEmpty { ProgressView() }
                }.padding()
            }.task(id: earth.revision) { await load() }.refreshable { await load() }
        }
    }
}
