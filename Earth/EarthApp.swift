import SwiftUI

final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@MainActor final class Earth: ObservableObject {
    @Published var user: Person?
    @Published var login = false
    @Published var revision = 0
    @Published var unread = 0
    var registered: String?
    static let origin = URL(string: Bundle.main.object(forInfoDictionaryKey: "EarthOrigin") as! String)!
    private let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)

    func request<T: Decodable>(_ path: String, _ body: [String: Any]? = nil,
                               key: String? = nil, photo: Data? = nil) async throws -> T {
        let base = Self.origin
        var allowed = base.scheme == "https" && base.host != "earth.invalid"
        #if DEBUG
        allowed = allowed || base.host == "localhost"
        #endif
        guard allowed, let url = URL(string: "/api/" + path, relativeTo: base) else {
            throw Problem("Configure EARTH_ORIGIN in the Earth target.")
        }
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.setValue("web", forHTTPHeaderField: "X-Earth-Client")
        r.setValue(key, forHTTPHeaderField: "Idempotency-Key")
        if let photo {
            let boundary = UUID().uuidString
            r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            r.httpBody = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"photo\"; filename=\"photo.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8)
                + photo + Data("\r\n--\(boundary)--\r\n".utf8)
        } else if let body {
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        if r.httpBody != nil { r.httpMethod = "POST" }
        let (data, response) = try await session.data(for: r)
        try Task.checkCancellation()
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            if status == 401 && !path.hasPrefix("auth/") { user = nil; unread = 0; login = true }
            throw Problem((try? JSONDecoder().decode(Envelope.self, from: data))?.message ?? "Request failed (\(status)).")
        }
        if T.self == Receipt.self { return Receipt() as! T }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func post(_ path: String, _ body: [String: Any] = [:], key: String? = nil) async throws {
        let _: Receipt = try await request(path, body, key: key)
    }

    func image(_ path: String) async throws -> UIImage? {
        guard path.hasPrefix("/api/media/") || path.hasPrefix("/images/"),
              let url = URL(string: path, relativeTo: Self.origin) else { return nil }
        let (data, _) = try await session.data(from: url)
        return UIImage(data: data)
    }
}

@main struct EarthApp: App {
    @StateObject private var earth = Earth()
    @AppStorage("appearance") var appearance = "System"
    var body: some Scene {
        WindowGroup {
            Root().environmentObject(earth)
                .preferredColorScheme(appearance == "System" ? nil : appearance == "Dark" ? .dark : .light)
                .tint(Color(red: 213/255, green: 47/255, blue: 46/255))
        }
    }
}

struct Root: View {
    @EnvironmentObject var earth: Earth
    @Environment(\.scenePhase) var phase
    var body: some View {
        TabView {
            Shell { Feed(quick: false) }.tabItem { Label("Discover", systemImage: "magnifyingglass") }
            Shell { Feed(quick: true) }.tabItem { Label("Quickies", systemImage: "sparkles") }
            Shell { Plans() }.tabItem { Label("Plans", systemImage: "calendar") }
            Shell { Inbox() }.tabItem { Label("Messages", systemImage: "message") }.badge(earth.unread)
        }
        .overlay {
            if phase != .active {
                Rectangle().fill(.background).ignoresSafeArea().overlay(Text("earth.").font(.largeTitle.bold()))
            }
        }
        .id(earth.user?.id)
        .sheet(isPresented: $earth.login) { Auth() }
        .task {
            let session: Session? = try? await earth.request("auth/me")
            earth.user = session?.user
        }
    }
}

struct Shell<Content: View>: View {
    @EnvironmentObject var earth: Earth
    @ViewBuilder var content: () -> Content
    var body: some View {
        NavigationStack {
            content().navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        HStack(spacing: 0) {
                            Text("earth")
                            Text(".").foregroundStyle(.tint)
                        }.font(.system(.title, design: .rounded, weight: .black)).accessibilityElement(children: .combine)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if let user = earth.user {
                                NavigationLink("My profile") { Profile(person: user) }
                            } else { Button("Sign in") { earth.login = true } }
                            NavigationLink("Settings") { SettingsView() }
                        } label: { Label("Account", systemImage: "person.crop.circle") }
                    }
                }
        }
    }
}

struct ActionButton: View {
    let title: String
    let action: () async throws -> Void
    @State private var busy = false
    @State private var error: String?
    init(_ title: String, action: @escaping () async throws -> Void) {
        self.title = title
        self.action = action
    }
    var body: some View {
        Button(busy ? "Working…" : title) {
            busy = true
            Task {
                defer { busy = false }
                do { try await action() } catch { self.error = error.localizedDescription }
            }
        }.disabled(busy)
            .alert("Unable to finish", isPresented: Binding(get: { error != nil }, set: { _ in error = nil })) {
                Button("OK") {}
            } message: { Text(error ?? "") }
    }
}
