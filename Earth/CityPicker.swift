import SwiftUI

struct CityPicker: View {
    struct Lists: Decodable { let topCities, worldCities: [CityField.Suggestion] }
    struct Fallback: Decodable { let name, country: String }
    @EnvironmentObject var earth: Earth
    @Environment(\.dismiss) var dismiss
    let quick: Bool
    @Binding var city: String
    @State private var query = ""
    @State private var located = ""
    @State private var lists: Lists?
    @State private var matches = [CityField.Suggestion]()
    @State private var error = ""
    @State private var country = ""
    private static let offline: [Fallback] = {
        guard let url = Bundle.main.url(forResource: "city-catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Fallback].self,from: data)) ?? []
    }()
    func select(_ name: String, code: String? = nil) {
        city = name
        earth.selectedCity = name
        earth.country = code
        if earth.user != nil {
            var body = ["city":name.isEmpty ? "All" : name]
            body["countryCode"] = code
            Task { try? await earth.post("location/selected-city",body) }
        }
        dismiss()
    }
    func rows(_ choices: [CityField.Suggestion]) -> some View {
        ForEach(choices) { item in
            Button {
                select(item.name,code: item.countryCode)
            } label: {
                HStack {
                    Text(item.name)
                    Spacer()
                    Text(item.country).foregroundStyle(.secondary)
                    if city == item.name && earth.country == item.countryCode { Image(systemName: "checkmark") }
                }
            }
        }
    }
    var body: some View {
        List {
            LocateButton(city: $located).onChange(of: located) { if !located.isEmpty { select(located) } }
            Button("All cities") { select("") }
            if !error.isEmpty { Text(error) }
            if query.isEmpty {
                if let lists {
                    Section("Top cities") { rows(lists.topCities) }
                    Section("World cities") { rows(lists.worldCities) }
                }
            } else if query.count == 1 { Text("Enter at least two letters.") }
            else if !matches.isEmpty { rows(matches) }
            else {
                ForEach(Self.offline.filter { $0.name.localizedCaseInsensitiveContains(query) }, id: \.name) { item in
                    Button(item.name + ", " + item.country) { select(item.name) }
                }
                Button("Use “\(query)”") { select(query) }
            }
        }.searchable(text: $query, prompt: "Find a city").navigationTitle("Choose city")
            .task(id: query) {
                error = ""
                matches = []
                var url = URLComponents()
                do {
                    if query.isEmpty {
                        var values = ["mode":quick ? "quickies" : "discover"]
                        values["country"] = earth.country ?? Locale.current.region?.identifier
                        if !city.isEmpty { values["selected"] = city; values["selectedCountry"] = earth.country }
                        url.queryItems = values.map { URLQueryItem(name: $0.key,value: $0.value) }
                        lists = try await earth.request("location/city-lists?" + (url.percentEncodedQuery ?? ""))
                    } else if query.count > 1 {
                        try await Task.sleep(for: .milliseconds(300))
                        url.queryItems = [URLQueryItem(name:"q",value:query)]
                        matches = try await earth.request("location/cities?" + (url.percentEncodedQuery ?? ""))
                    }
                } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
            }
    }
}
