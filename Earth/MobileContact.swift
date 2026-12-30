import SwiftUI

struct MobileContact: View {
    struct Config: Decodable { let smsCountries: [String] }
    @EnvironmentObject var earth: Earth
    @Binding var address: String
    @State private var national = ""
    @State private var country = ""
    @State private var countries = [String]()
    @State private var failed = false
    static let codes: [String:String] = {
        guard let url = Bundle.main.url(forResource:"DialingCodes",withExtension:"json"),
              let data = try? Data(contentsOf:url) else { return [:] }
        return (try? JSONDecoder().decode([String:String].self,from:data)) ?? [:]
    }()
    func load() async {
        do {
            let config: Config = try await earth.request("auth/config")
            countries = config.smsCountries.filter { Self.codes[$0] != nil }
            if !countries.contains(country) { country = countries.first ?? "" }
            failed = countries.isEmpty
        } catch { failed = true }
    }
    func update() {
        let number = national.filter { $0.isNumber }
        address = number.isEmpty ? "" : "+" + (Self.codes[country] ?? "") + number
    }
    var body: some View {
        if failed { Button("Retry loading mobile regions") { Task { await load() } } }
        Picker("Country code",selection:$country) {
            ForEach(countries,id: \.self) { code in
                let name = Locale.current.localizedString(forRegionCode: code) ?? code
                Text(name + " +" + (Self.codes[code] ?? "")).tag(code)
            }
        }.task { await load() }.onChange(of: country) { update() }
        TextField("Mobile number",text:$national).keyboardType(.phonePad)
            .textContentType(.telephoneNumber).onChange(of: national) { update() }
    }
}
