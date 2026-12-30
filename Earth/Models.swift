import Foundation

struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct TripSummary: Identifiable, Decodable {
    let id, title: String
}

struct Participation: Decodable { let adult, accepted: Bool }
struct InterestGroup: Decodable { let category: String; let interests: [String] }
struct Award: Decodable, Identifiable { let id, name, description: String; let completedTripsRequired: Int }
struct Contact: Decodable { let threadId, activityId, kind: String?; let privateChat: Bool? }

struct Person: Decodable, Identifiable {
    let id, name: String
    let participation: Participation?
    var eligible: Bool { participation?.adult == true && participation?.accepted == true }
    let messageContact: Contact?
    let badges: [Award]?
    let interestGroups: [InterestGroup]?
    let privateVerificationStatus, joinedAt, lastSeen: String?
    let privateVerified, avatarVerified, active, isBlocked: Bool?
    let gender: String?
    let age, completedCount, reviewCount: Int?
    let avatarUrl, city, bio, coverUrl: String?
    let averageRating: Double?
    let interests, languages: [String]?
    let eligibleReviewTrips, completedTrips: [TripSummary]?
    let reviews: [Review]?
}

struct Review: Decodable, Identifiable {
    let id, authorName, text: String
    let authorId, tripTitle, createdAt: String?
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
    var dates: String {
        if day.isEmpty { return "Date flexible" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        guard let begin = f.date(from: day) else { return day }
        if let endDate, let end = f.date(from: endDate), end >= begin {
            let interval = DateIntervalFormatter()
            interval.dateStyle = .medium
            interval.timeStyle = .none
            return interval.string(from: begin, to: end)
        }
        let label = begin.formatted(date: .abbreviated, time: .omitted)
        return quick ? label : label + " · End flexible"
    }
    var locationBadge: String {
        guard let distanceKm else { return place }
        let distance = distanceKm == 0 ? "<5" : distanceKm.formatted(.number.precision(.fractionLength(0...1)))
        return place + " · " + distance + " km"
    }
    var availability: String {
        if cancelled == true { return "Cancelled" }
        if requestStatus == "accepted" || joined == true { return "Joined" }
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
