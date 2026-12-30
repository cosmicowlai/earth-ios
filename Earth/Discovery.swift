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
                Text(plan.dates).multilineTextAlignment(.trailing).monospacedDigit().frame(maxWidth: 110, alignment: .trailing)
                Text(plan.availability).foregroundStyle(.tint).bold()
            }
        }.font(.caption)
    }
}

struct Card: View {
    let plan: Plan
    var body: some View {
        VStack(spacing: 12) {
            NavigationLink { Detail(plan: plan) } label: {
                Picture(path: plan.photos?.first, fallback: plan.cover)
                    .aspectRatio(1.65, contentMode: .fit)
                    .overlay(alignment: .bottomLeading) {
                        Label(plan.locationBadge, systemImage: "mappin").font(.subheadline.bold())
                            .padding(9).background(.regularMaterial, in: Capsule()).padding(12)
                    }.clipShape(RoundedRectangle(cornerRadius: 20))
            }.accessibilityLabel("View " + plan.title)
            NavigationLink { Detail(plan: plan) } label: {
                Host(plan: plan).contentShape(Rectangle())
            }.overlay(alignment: .topLeading) {
                if let host = plan.publisher {
                    NavigationLink { Profile(person: host) } label: {
                        Color.clear.frame(width: 44,height: 44).contentShape(Rectangle())
                    }.accessibilityLabel("View profile for " + host.name)
                }
            }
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
    @AppStorage("headingFont") var headingFont = "DM Sans"
    @AppStorage("primary") var primary = 0xd52f2e
    @State private var plans: [Plan]?
    @State private var featured = [Plan]()
    @State private var nearby = [Plan]()
    @State private var error = ""
    @State private var query = ""
    @State private var choosingCity = false
    var city: String { earth.selectedCity }
    @State private var tag = ""
    @State private var filters = false
    @State private var compose = false
    @State private var dated = false
    @State private var date = Date()
    @State private var people = 1
    @State private var women = false
    @State private var radius = 50
    @State private var settings = SearchOptions()
    @State private var nextOffset = 0
    @State private var aroundOffset = 0
    @State private var generation = 0
    var searching: Bool { !query.isEmpty || !tag.isEmpty || dated || women || people > 1 || settings.active }
    func path(_ offset: Int, nearby: Bool) -> String {
        settings.path(resource, city: city, country: earth.country, radius: radius, from: dated ? date : nil,
                      people: people, offset: offset, nearby: nearby)
    }
    func more(_ around: Bool) async throws {
        let current = generation
        let offset = around ? aroundOffset : nextOffset
        let page: [Plan] = try await earth.request(path(offset, nearby: around))
        guard current == generation else { return }
        let existing = Set((around ? nearby : (plans ?? [])).map(\.id))
        let unique = page.filter { !existing.contains($0.id) }
        let next = page.count == 100 && !unique.isEmpty ? offset + 100 : 0
        if around { nearby += unique; aroundOffset = next }
        else { plans = (plans ?? []) + unique; nextOffset = next }
    }
    var filtered: [Plan] {
        (plans ?? []).filter { plan in
            let searchable = [plan.title, plan.place, plan.origin ?? "", plan.host].joined(separator: " ")
            if settings.open && (plan.cancelled == true || plan.availability == "Full") { return false }
            if !settings.selectedTags.isEmpty && settings.selectedTags.isDisjoint(with: plan.tags ?? [plan.type ?? plan.style ?? ""]) { return false }
            if dated && quick && (plan.day < date.earthDay || plan.day > (settings.dateRange ? max(settings.end,date).earthDay : date.earthDay)) { return false }
            return (query.isEmpty || searchable.localizedCaseInsensitiveContains(query))
                && (tag.isEmpty || plan.tags?.contains(tag) == true || plan.type == tag || plan.style == tag)
                && (plan.groupSize ?? people) >= people && (!women || plan.womenOnly == true)
        }
    }
    var resource: String { quick ? "quickies" : "trips" }
    func load() async {
        generation += 1
        let current = generation
        error = ""
        nextOffset = 0
        aroundOffset = 0
        do {
            let page: [Plan] = try await earth.request(path(0, nearby: false))
            guard generation == current else { return }
            plans = page
            nextOffset = page.count == 100 ? 100 : 0
            let ranked: [Plan] = try await earth.request(resource + "?featured=true")
            guard generation == current else { return }
            featured = ranked
            nearby = []
            if !city.isEmpty {
                let local: [Plan] = try await earth.request(path(0, nearby: true))
                guard generation == current else { return }
                nearby = local
                aroundOffset = local.count == 100 ? 100 : 0
            }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Button { choosingCity = true } label: {
                    Label(city.isEmpty ? "All cities" : city, systemImage: "mappin.and.ellipse")
                }
                HStack {
                    Image(systemName: "magnifyingglass")
                    TextField(quick ? "Search activities" : "Where to?", text: $query)
                    Button { filters = true } label: {
                        Label("Filters", systemImage: "slider.horizontal.3").labelStyle(.iconOnly).frame(width: 44, height: 44)
                    }
                }.padding(.horizontal, 16).background(.background, in: Capsule())
                    .overlay(Capsule().stroke(.quaternary)).shadow(color: .black.opacity(0.08), radius: 6, y: 3)
                Text(quick ? "Find your next little plan" : "Find your next adventure").font(StyleOptions.font(headingFont, heading: true).bold())
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach([""] + categories(quick), id: \.self) { value in
                            Button(value.isEmpty ? "All" : value) { tag = value }
                                .buttonStyle(.bordered).buttonBorderShape(.capsule)
                                .tint(tag == value ? StyleOptions.color(primary) : .secondary)
                        }
                    }
                }
                if !error.isEmpty {
                    Text(error)
                    ActionButton("Try again") { await load() }
                }
                if plans != nil {
                    results
                    if searching && nextOffset > 0 { ActionButton("Load more plans") { try await more(false) } }
                } else if error.isEmpty { ProgressView() }
                if !city.isEmpty {
                    Text("Around \(city)").font(.title2.bold())
                    if nearby.isEmpty { Text("No nearby plans found.") }
                    PlanGrid(plans: nearby)
                    if aroundOffset > 0 { ActionButton("More nearby plans") { try await more(true) } }
                } else {
                    Button("Choose a city for Around you") { choosingCity = true }
                }
            }.padding()
        }.refreshable { await load() }
            .sheet(isPresented: $choosingCity) {
                NavigationStack { CityPicker(quick: quick, city: $earth.selectedCity) }
            }
            .task(id: "\(earth.revision)-\(city)-\(earth.country ?? "")") { await load() }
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
                        if dated {
                            DatePicker("From", selection: $date, displayedComponents: .date)
                                .onChange(of: date) { settings.end = max(settings.end,date) }
                            Toggle("Date range", isOn: $settings.dateRange)
                            if settings.dateRange { DatePicker("To", selection: $settings.end, in: date..., displayedComponents: .date) }
                        }
                        AdvancedFilters(quick: quick, settings: $settings)
                        Stepper("Group size \(people)+", value: $people, in: 1...29)
                        Toggle("Women only", isOn: $women)
                        Section("Around you") {
                            NavigationLink(city.isEmpty ? "Choose city" : city) {
                                CityPicker(quick: quick, city: $earth.selectedCity)
                            }
                            Stepper("Within \(radius) km", value: $radius, in: 10...500, step: 10)
                        }
                        Button("Clear filters") {
                            settings = SearchOptions()
                            dated = false
                            women = false
                            people = 1
                            tag = ""
                            query = ""
                            earth.selectedCity = ""
                            earth.country = nil
                            radius = 50
                        }
                    }.navigationTitle("Filters").toolbar { Button("Done") { filters = false } }
                }
            }
    }
    @ViewBuilder var results: some View {
        if filtered.isEmpty {
            ContentUnavailableView("No plans found", systemImage: "map", description: Text("Try a different search or share a plan."))
        } else if !searching {
            HStack {
                Text("Featured").font(.title2.bold())
                Spacer()
                NavigationLink("See all →") {
                    AllPlans(quick: quick, plans: featured.isEmpty ? filtered : featured)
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
