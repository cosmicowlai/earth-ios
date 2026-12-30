import Foundation

struct ThreadSummary: Identifiable, Decodable {
    struct Preview: Decodable { let text: String }
    let id, otherName, tripTitle: String
    let otherAvatarUrl: String?
    let requestCount: Int?
    let request, activityRequest, messageRequest: RequestStatus?
    var pending: Bool { (requestCount ?? 0) > 0 || [request,activityRequest,messageRequest].contains { $0?.status == "pending" } }
    let unread: Int
    let last: Preview?
    var subtitle: String {
        guard let text = last?.text else { return tripTitle }
        return text.hasPrefix("e2ee:") ? "Encrypted message" : text
    }
}

struct Conversation: Decodable {
    struct Item: Identifiable, Decodable {
        let id: Int
        let senderId, senderName: String
        let sourceId: Int?
        let sourceThreadId, createdAt: String?
        let canReply, seen: Bool?
        let reactions: [Reaction]?
        var reply: Reference?
        let request: ChatRequest?
        var text: String
    }
    let id: String
    let messageRequest, activityRequest: ContactRequest?
    let request: RequestStatus?
    let approved: Bool?
    let history: [HistoryCursor]?
    let sharedPlans: SharedPlans?
    let trip, quickie: Plan?
    var writable: Bool {
        let status = request?.status ?? activityRequest?.status ?? messageRequest?.status ?? "accepted"
        return readOnly != true && teamEarth != true && (canReply ?? approved ?? (status == "accepted"))
    }
    let otherUser: Person
    let blockContact: Person?
    let groupMembers: [String]?
    let sendThreadId: String?
    let readOnly, canReply, teamEarth: Bool?
    var messages: [Item]
}

struct ChatRequest: Decodable {
    let id, kind, status, planId, planTitle: String
    let canDecide: Bool
}
struct HistoryCursor: Decodable { let thread: String; let before: Int }
struct Reaction: Decodable { let emoji: String; let mine: Int }
struct Reference: Decodable { let id: Int; let senderName, senderId: String?; var text: String? }
struct SharedPlans: Decodable { let trips, quickies: [Plan] }
struct RequestStatus: Decodable { let status: String }

struct ContactRequest: Decodable { let id, status: String; let isRecipient: Bool }
struct ThreadResult: Decodable { let threadId, id: String? }
struct PullFeed: Decodable { let enabled: Bool; let threads: [ThreadSummary] }

struct SearchOptions: Equatable {
    var values = [String:String]()
    var topics = Set<String>()
    var dateRange = false
    var end = Date()
    var selectedTags = Set<String>()
    var near = false
    var open = false
    var active: Bool {
        !topics.isEmpty || !selectedTags.isEmpty || near || open || values.values.contains { !$0.isEmpty }
    }
    func path(_ resource: String, city: String, country: String?, radius: Int, from: Date?, people: Int,
              offset: Int = 0, nearby: Bool = false) -> String {
        var params = [String:String]()
        if resource == "trips" && !nearby {
            params = values.filter { !$0.value.isEmpty }
            if let from {
                params["from"] = from.earthDay
                params["to"] = dateRange ? max(end,from).earthDay : from.earthDay
            }
            if people > 1 { params["members"] = String(people) }
            if open { params["openOnly"] = "true" }
            if !topics.isEmpty { params["categories"] = topics.sorted().joined(separator: ",") }
        }
        if nearby || (near && !city.isEmpty) {
            params["radiusKm"] = String(radius)
            params["originCity"] = city
            params["originCountry"] = country
            if nearby { params["aroundYou"] = "true" }
        }
        if offset > 0 { params["offset"] = String(offset) }
        var components = URLComponents()
        components.path = resource
        if !params.isEmpty { components.queryItems = params.keys.sorted().map { URLQueryItem(name: $0, value: params[$0]) } }
        return components.string ?? resource
    }
}

struct Preferences: Decodable, Equatable {
    let vixenMode, canUseVixen, peersMode, magnetMode, location: Bool
    let magnetAvailable: Bool?
    let magnetRadiusKm: Int
    let magnetRelease: String
    let gender: String?
    let profilePicture, lastSeen, active, readReceipts, notifications: Bool
}

extension Preferences {
    func allowsMagnet(user: Person, active: Bool, authorized: Bool, paused: Bool) -> Bool {
        active && !paused && authorized && user.eligible && location && magnetMode && magnetAvailable != false
    }
}
