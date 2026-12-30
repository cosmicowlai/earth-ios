import SwiftUI

struct Help: View {
    let questions = [
        ("What’s the difference between Discover and Quickies?", "Discover is for trips, such as a weekend hike or a multi-day itinerary. Quickies are short local plans, such as coffee, a movie, or a meetup."),
        ("How do I find plans near me?", "Use the location selector to choose a city or share your location. Open Around you for nearby plans, or search by place, dates, and people. Use More filters to refine the results, including the search radius."),
        ("How do I publish a Trip or Quickie?", "Open Discover or Quickies and choose the publish action. Tap the plus in the navigation bar. Add the location, a description, and tags, then fill in any dates, group details, or costs you want to share."),
        ("How do I join a plan or contact the publisher?", "Open a plan to send an introduction or request to join. Trip requests can include the number of places you need. The publisher can accept or decline in Messages. Your spot is confirmed when the request is accepted."),
        ("Where can I manage my plans and requests?", "Plans shows the activities you published and the ones you’ve been accepted to join. Check Messages for pending requests and responses. To leave a plan you joined, open its details and choose Leave."),
        ("When can I review another traveler?", "After a shared trip with an end date is complete, open the traveler’s profile and look for How was traveling together? to leave a rating and review."),
        ("How do I verify my profile?", "Open your profile and choose Verify profile. Verify privately sends a selfie to a moderator and can earn a half-colored badge. Verify from profile photo compares a selfie with your current profile picture and can earn a fully colored badge."),
        ("What happens to a private verification selfie?", "Moderators can see it while the request is pending. Earth removes it from the review system when a moderator accepts or rejects the request. A private review badge reflects that a moderator approved the selfie."),
        ("How does Vixen mode work?", "Women with partial or full profile verification can enable Vixen mode in Settings. It shows only Trips and Quickies published by women and marked Women only. Turn it off to remove that filter."),
        ("How do I publish a women-only activity?", "If your account gender is Woman, choose Women only when publishing a Trip or Quickie."),
        ("What does Peers mode do?", "Peers mode filters Discover and Quickies to activities published by individuals. You can use it alongside Vixen mode."),
        ("How do I change my profile or control what others see?", "Choose Edit profile to change your bio, interests, profile photo, or cover photo. In Settings, use Privacy to control your location, profile photo, activity status, last seen, and read receipts."),
        ("How do I block or report someone?", "Open the menu on their profile or in your conversation and choose Block or Report. You can manage blocked accounts in Settings."),
    ]
    var body: some View {
        List(questions.indices, id: \.self) { i in
            DisclosureGroup(questions[i].0) { Text(questions[i].1) }
        }.navigationTitle("Frequently asked questions")
    }
}
