import SwiftUI
import PhotosUI

struct CityField: View {
    struct Suggestion: Identifiable, Decodable {
        let id: Int
        let name, country: String
        let countryCode: String?
    }
    @EnvironmentObject var earth: Earth
    @Binding var city: String
    @State private var suggestions: [Suggestion] = []
    @FocusState private var focused: Bool
    var body: some View {
        TextField("City", text: $city).focused($focused).task(id: city) {
            suggestions = []
            guard city.count >= 2 && focused else { return }
            var parts = URLComponents()
            parts.queryItems = [URLQueryItem(name: "q", value: city)]
            do {
                try await Task.sleep(for: .milliseconds(300))
                suggestions = try await earth.request("location/cities?" + (parts.percentEncodedQuery ?? ""))
            } catch { if !Task.isCancelled { suggestions = [] } }
        }
        if focused {
            ForEach(suggestions.prefix(5)) { item in
                Button("\(item.name), \(item.country)") { city = item.name; focused = false }
            }
        }
    }
}

extension Earth {
    func uploadPhoto(_ item: PhotosPickerItem) async throws -> String {
        guard let data = try await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              let thumb = await image.byPreparingThumbnail(ofSize: CGSize(width: 1600, height: 1600)),
              let jpeg = thumb.jpegData(compressionQuality: 0.85), jpeg.count <= 5_000_000
        else { throw Problem("Choose a smaller photo.") }
        let uploaded: Uploaded = try await request("photos", photo: jpeg)
        return uploaded.url
    }
}

struct ProfilePhoto: View {
    @EnvironmentObject var earth: Earth
    let title: String
    @Binding var path: String?
    @State private var choice: PhotosPickerItem?
    @State private var error = ""
    var body: some View {
        PhotosPicker(title, selection: $choice, matching: .images)
            .disabled(choice != nil)
            .onChange(of: choice) {
                guard let choice else { return }
                Task {
                    defer { self.choice = nil }
                    do { path = try await earth.uploadPhoto(choice); error = "" }
                    catch { self.error = error.localizedDescription }
                }
            }
        if !error.isEmpty { Text(error) }
    }
}

struct Members: View {
    struct Group: Decodable { let members: [Person]; let unlinkedTravelers: Int }
    @EnvironmentObject var earth: Earth
    let path: String
    @State private var group: Group?
    @State private var error = ""
    var body: some View {
        List {
            if let group {
                ForEach(group.members) { person in
                    NavigationLink(person.name) { Profile(person: person) }
                }
                if group.unlinkedTravelers > 0 { Text("Other travelers · \(group.unlinkedTravelers)") }
            } else if error.isEmpty { ProgressView() } else { Text(error) }
        }.navigationTitle("Travelers").task {
            do { group = try await earth.request(path + "/members") }
            catch { self.error = error.localizedDescription }
        }
    }
}

struct ManagePlan: View {
    struct Audience: Decodable { let recipients, groupMembers: [String] }
    @EnvironmentObject var earth: Earth
    let plan: Plan
    let action: String
    var traveler: String?
    let update: (Plan) -> Void
    @State private var reason = ""
    @State private var confirm = false
    @State private var error = ""
    @State private var busy = false
    var title: String { action == "remove" ? "Remove traveler" : action.capitalized + " plan" }
    func submit() async throws {
        guard let me = earth.user else { return }
        let path = plan.path + "/manage/" + action + (traveler.map { "?traveler=" + $0 } ?? "")
        let audience: Audience = try await earth.request(path)
        guard let recipient = action == "cancel" ? me.id : audience.recipients.first else { throw Problem("Missing recipient.") }
        let notice = ["leave":"I left the plan.","cancel":"Plan cancelled.","remove":"You were removed from the plan."][action]!
        var body: [String:Any] = ["text":try await earth.transport(me.id, recipient, notice + " " + reason)]
        if !audience.groupMembers.isEmpty {
            body["group"] = try await earth.groupBody(plan.id, me.id, audience.groupMembers, "\(me.name) left the plan. \(reason)")
        }
        let changed: Plan = try await earth.request(path, body)
        earth.revision += 1
        update(changed)
    }
    var body: some View {
        DisclosureGroup(title) {
            TextField("Reason (at least 10 characters)", text: $reason, axis: .vertical)
            if !error.isEmpty { Text(error) }
            Button(title, role: .destructive) { confirm = true }
                .disabled(busy || reason.trimmingCharacters(in: .whitespacesAndNewlines).count < 10)
                .confirmationDialog(title + "?", isPresented: $confirm) {
                    Button(title, role: .destructive) {
                        busy = true
                        Task {
                            defer { busy = false }
                            do { try await submit() } catch { self.error = error.localizedDescription }
                        }
                    }
                }
        }
    }
}
