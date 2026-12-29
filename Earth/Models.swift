import Foundation

struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct TripSummary: Identifiable, Decodable {
    let id, title: String
}

struct Person: Decodable, Identifiable {
    let id, name: String
    let avatarUrl, city, bio, coverUrl: String?
    let averageRating: Double?
    let interests, languages: [String]?
    let eligibleReviewTrips, completedTrips: [TripSummary]?
    let reviews: [Review]?
}

struct Review: Decodable, Identifiable {
    let id, authorName, text: String
    let rating: Int
}

struct Plan: Decodable, Identifiable {
    let id, title: String
    let city, location, origin, description, itinerary, date, time, startDate, endDate: String?
    let price, currency, type, style, organizer, requestStatus, threadId: String?
    let tags, photos: [String]?
    let meetingPoint, included, excluded, requirements, accommodation, languages, transport: String?
    let participants, groupSize, spotsLeft: Int?
    let initialMembers: Int?
    let costAccommodation, costTransport, costFood: Double?
    let budget, distanceKm: Double?
    let joined, liked, womenOnly, cancelled, isFull: Bool?
    let publisher: Person?
    var quick: Bool { city != nil && location == nil }
    var resource: String { quick ? "quickies" : "trips" }
    var path: String { "\(resource)/\(id)" }
    var place: String { location ?? city ?? "" }
    var host: String { publisher?.name ?? organizer ?? "Earth" }
    var day: String { startDate ?? date ?? "" }
    var availability: String {
        if cancelled == true { return "Cancelled" }
        if isFull == true { return "Full" }
        if let n = spotsLeft ?? groupSize.map({ $0 - (participants ?? 1) }) {
            return n > 0 ? "\(n) left" : "Full"
        }
        return "Open"
    }
    var cover: String {
        let tag = tags?.first ?? type ?? style ?? ""
        return ["Group trip":"group","Road trip":"road","City break":"city","Cafe Hopping":"cafe"][tag]
            ?? (tag.isEmpty ? "group" : tag.lowercased())
    }
}

extension Date {
    var earthDay: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: self)
    }
}

struct Session: Decodable { let user: Person? }
struct Receipt: Decodable {}
struct Envelope: Decodable { let message: String }
