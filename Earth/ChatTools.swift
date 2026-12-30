import SwiftUI

struct RequestDecision: View {
    @EnvironmentObject var earth: Earth
    let resource: String
    let peer: String
    let done: () async -> Void
    @State private var reason = ""
    func respond(_ accepted: Bool) async throws {
        guard let user = earth.user else { return }
        var input = ["status":accepted ? "accepted" : "declined"]
        if !accepted { input["text"] = try await earth.transport(user.id, peer, reason) }
        try await earth.post(resource + "/respond", input)
        earth.revision += 1
        await done()
    }
    var body: some View {
        ActionButton("Accept request") { try await respond(true) }
        DisclosureGroup("Decline request") {
            TextField("Reason (at least 10 characters)", text: $reason, axis: .vertical)
            ActionButton("Decline") { try await respond(false) }.disabled(reason.count < 10)
        }
    }
}

struct Bubble: View {
    @EnvironmentObject var earth: Earth
    let chat: Conversation
    let item: Conversation.Item
    @Binding var reply: Conversation.Item?
    let reload: () async -> Void
    @State private var report = false
    @State private var problem = ""
    @State private var confirm = ""
    var mine: Bool { item.senderId == earth.user?.id }
    var path: String { "messages/" + (item.sourceThreadId ?? chat.id) }
    var messageID: Int { item.sourceId ?? item.id }
    func change(_ action: String, emoji: String? = nil) {
        Task {
            do {
                var fields: [String:Any] = ["action":action]
                if let emoji {
                    if item.reactions?.contains(where: { $0.emoji == emoji && $0.mine == 1 }) == true {
                        fields["reaction"] = NSNull()
                    } else { fields["reaction"] = emoji }
                }
                try await earth.post(path + "/items/\(messageID)",fields)
                if action != "react", reply?.id == item.id { reply = nil }
                await reload()
            } catch { problem = error.localizedDescription }
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !mine { Text(item.senderName).font(.caption.bold()) }
            if let ref = item.reply {
                Text((ref.senderName ?? "Reply") + " · " + (ref.text ?? "Unavailable")).lineLimit(3)
                    .font(.caption).padding(6).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 6))
            }
            if let request = item.request {
                let travel = request.kind == "travel"
                NavigationLink(request.planTitle) { PlanDestination(path: (travel ? "trips/" : "quickies/") + request.planId) }
                Text(request.status.capitalized).font(.caption)
                if request.canDecide && chat.readOnly != true {
                    RequestDecision(resource: (travel ? "requests/" : "activity-requests/") + request.id,
                                    peer: chat.otherUser.id, done: reload)
                }
            }
            Text(item.text).textSelection(.enabled)
            if let reactions = item.reactions, !reactions.isEmpty {
                Text(reactions.map(\.emoji).joined(separator: " "))
            }
            HStack {
                if let date = item.createdAt.flatMap({ ISO8601DateFormatter.earth.date(from: $0) }) {
                    Text(date, format: .dateTime.month().day().hour().minute())
                }
                if mine && item.seen == true { Text("Seen") }
            }.font(.caption2).foregroundStyle(.secondary)
            if !problem.isEmpty { Text(problem) }
        }.padding(12)
            .background(mine ? Color.red.opacity(0.14) : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 17))
            .contextMenu {
                if chat.readOnly != true && chat.teamEarth != true {
                    Menu("React") {
                        ForEach(["❤️","👍","😂","😮","😢","🙏"], id: \.self) { emoji in
                            Button(emoji) { change("react", emoji: emoji) }
                        }
                    }
                    if chat.writable && item.canReply != false { Button("Reply") { reply = item } }
                    if !mine { Button("Report") { report = true } }
                    if mine { Button("Unsend", role: .destructive) { confirm = "unsend" } }
                    Button("Delete for me", role: .destructive) { confirm = "delete-for-you" }
                }
            }
            .confirmationDialog("Remove message?", isPresented: Binding(get: { !confirm.isEmpty }, set: { _ in confirm = "" })) {
                Button(confirm == "unsend" ? "Unsend" : "Delete for me", role: .destructive) { change(confirm) }
            }
            .sheet(isPresented: $report) {
                NavigationStack {
                    Form { Report(path: path + "/report", messageID: messageID, excerpt: item.text) }
                        .navigationTitle("Report message").toolbar { Button("Done") { report = false } }
                }
            }
            .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }
}

extension ISO8601DateFormatter {
    static let earth: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        return formatter
    }()
}
