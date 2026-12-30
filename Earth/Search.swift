import SwiftUI

struct AdvancedFilters: View {
    let quick: Bool
    @Binding var settings: SearchOptions
    func choose(_ title: String, _ key: String, _ choices: [String]) -> some View {
        Picker(title, selection: $settings.values[key, default: ""]) {
            Text("Any").tag("")
            ForEach(choices,id: \.self) { Text($0) }
        }
    }
    func choices(_ options: [String], _ selected: Binding<Set<String>>) -> some View {
        ForEach(options, id: \.self) { name in
            Toggle(name,isOn: Binding(get: { selected.wrappedValue.contains(name) }, set: { checked in
                if checked { selected.wrappedValue.insert(name) } else { selected.wrappedValue.remove(name) }
            }))
        }
    }
    var body: some View {
        Section("More filters") {
            Toggle("Open places only", isOn: $settings.open)
            Toggle("Limit results to selected city radius", isOn: $settings.near)
            DisclosureGroup(quick ? "Activity tags" : "Travel tags") {
                choices(categories(quick),$settings.selectedTags)
            }
        }
        if !quick {
            Section("Route and group") {
                TextField("Traveling from", text: $settings.values["origin",default:""])
                TextField("Traveling to", text: $settings.values["destination",default:""])
                choose("Transport","mode",["Car","Flight","Bike","Bus","Train"])
                TextField("Maximum days", text: $settings.values["maxDays",default:""]).keyboardType(.numberPad)
                TextField("Maximum group size", text: $settings.values["maxPeople",default:""]).keyboardType(.numberPad)
                choose("Minimum rating","minRating",["1","2","3","4","4.5","5"])
                DisclosureGroup("Categories") {
                    choices(["Nature","Adventure","Nightlife","Spiritual","International"],$settings.topics)
                }
            }
            Section("Budget") {
                choose("Currency","currency",["USD","EUR","GBP","INR","AUD","JPY"])
                TextField("Minimum", text: $settings.values["minBudget",default:""]).keyboardType(.decimalPad)
                TextField("Maximum", text: $settings.values["maxBudget",default:""]).keyboardType(.decimalPad)
                choose("Stay","accommodation",["Hostel","Hotel","Apartment","Camping","Mixed"])
            }
        }
    }
}

struct AllPlans: View {
    @EnvironmentObject var earth: Earth
    let quick: Bool
    @State var plans: [Plan]
    @State private var done = false
    var body: some View {
        ScrollView {
            PlanGrid(plans: plans).padding()
            if plans.count >= 100 && !done {
                ActionButton("Load more plans") {
                    let resource = quick ? "quickies" : "trips"
                    let page: [Plan] = try await earth.request(resource + "?featured=true&offset=\(plans.count)")
                    let known = Set(plans.map(\.id))
                    let unique = page.filter { !known.contains($0.id) }
                    done = page.count < 100 || unique.isEmpty
                    plans += unique
                }
            }
        }.navigationTitle(quick ? "Quickies" : "Travel together")
    }
}
