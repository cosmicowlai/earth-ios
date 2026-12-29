import SwiftUI

struct ThreadSummary: Identifiable, Decodable {
    struct Preview: Decodable { let text: String }
    let id, otherName, tripTitle: String
    let otherAvatarUrl: String?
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
        var text: String
    }
    let id: String
    let otherUser: Person
    let blockContact: Person?
    let groupMembers: [String]?
    let sendThreadId: String?
    let readOnly, canReply, teamEarth: Bool?
    var messages: [Item]
}

struct Inbox: View {
    @EnvironmentObject var earth: Earth
    @State private var threads: [ThreadSummary]?
    @State private var query = ""
    @State private var error = ""
    func load() async {
        guard let me = earth.user else { return }
        do {
            let list: [ThreadSummary] = try await earth.request("messages?grouped=true")
            guard earth.user?.id == me.id else { return }
            threads = list
            earth.unread = list.reduce(0) { $0 + $1.unread }
            error = ""
            if try await earth.encrypted() { _ = try await earth.identity(me.id) }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    var body: some View {
        if earth.user == nil { SignInPrompt(title: "Messages") }
        else {
            List {
                if !error.isEmpty { Text(error) }
                if let threads {
                    if threads.isEmpty { ContentUnavailableView("No messages yet", systemImage: "message") }
                    ForEach(threads.filter { query.isEmpty || ($0.otherName + " " + $0.tripTitle).localizedCaseInsensitiveContains(query) }) { thread in
                        NavigationLink {
                            Chat(id: thread.id)
                        } label: {
                            HStack(spacing: 12) {
                                Picture(path: thread.otherAvatarUrl, fallback: "group")
                                    .frame(width: 48, height: 48).clipShape(Circle())
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(thread.otherName).font(.headline)
                                    Text(thread.subtitle).lineLimit(2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if thread.unread > 0 { Text("\(thread.unread)").bold().foregroundStyle(.tint) }
                            }.padding(.vertical, 6)
                        }
                    }
                } else if error.isEmpty { ProgressView() }
            }.listStyle(.plain).searchable(text: $query, prompt: "Search messages")
                .refreshable { await load() }
                .task {
                    while !Task.isCancelled {
                        await load()
                        do { try await Task.sleep(for: .seconds(25)) } catch { return }
                    }
                }
        }
    }
}

struct Chat: View {
    @EnvironmentObject var earth: Earth
    @Environment(\.dismiss) var dismiss
    let id: String
    @State private var chat: Conversation?
    @State private var draft = ""
    @State private var clientID = UUID().uuidString
    @State private var error = ""
    @State private var generation = 0
    @State private var options = false
    func load() async {
        guard let me = earth.user else { return }
        generation += 1
        let current = generation
        do {
            var detail: Conversation = try await earth.request("messages/\(id)?grouped=true")
            try await earth.decode(&detail, viewer: me.id)
            guard generation == current && earth.user?.id == me.id else { return }
            chat = detail
            error = ""
        } catch { if !Task.isCancelled && generation == current { self.error = error.localizedDescription } }
    }
    func send(_ conversation: Conversation) async throws {
        guard let me = earth.user else { return }
        let text = draft
        let token = clientID
        var path = "messages/" + (conversation.sendThreadId ?? conversation.id)
        var body: [String:Any]
        if let members = conversation.groupMembers {
            path += "/group"
            body = try await earth.groupBody(conversation.id, me.id, members, text)
        } else {
            body = ["text":try await earth.transport(me.id, conversation.otherUser.id, text)]
        }
        body["clientMessageId"] = token
        try await earth.post(path, body)
        if clientID == token { draft = ""; clientID = UUID().uuidString }
        await load()
    }
    var body: some View {
        VStack {
            if !error.isEmpty { Text(error).padding() }
            if let chat {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(chat.messages) { item in
                                let mine = item.senderId == earth.user?.id
                                VStack(alignment: .leading, spacing: 5) {
                                    if !mine { Text(item.senderName).font(.caption.bold()) }
                                    Text(item.text).textSelection(.enabled)
                                }.padding(12)
                                    .background(mine ? Color.red.opacity(0.14) : Color.secondary.opacity(0.12),
                                                in: RoundedRectangle(cornerRadius: 17))
                                    .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
                                    .id(item.id)
                            }
                        }.padding()
                    }.refreshable { await load() }
                        .onChange(of: chat.messages.last?.id, initial: true) {
                            if let last = chat.messages.last { reader.scrollTo(last.id, anchor: .bottom) }
                        }
                }
                if chat.readOnly != true && chat.canReply != false && chat.teamEarth != true {
                    HStack {
                        TextField("Message", text: $draft, axis: .vertical).lineLimit(1...5).textFieldStyle(.roundedBorder)
                            .onChange(of: draft) { clientID = UUID().uuidString }
                        ActionButton("Send") { try await send(chat) }
                            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.utf16.count > 2000)
                    }.padding()
                }
            } else if error.isEmpty { ProgressView() }
        }.navigationTitle(chat?.otherUser.name ?? "Messages")
            .toolbar {
                if chat?.teamEarth == false || (chat != nil && chat?.teamEarth == nil) {
                    Button("Options") { options = true }
                }
            }
            .sheet(isPresented: $options) {
                if let chat {
                    NavigationStack {
                        Form {
                            Report(path: "messages/\(id)/report")
                            if chat.groupMembers == nil || chat.blockContact != nil {
                                let contact = chat.blockContact ?? chat.otherUser
                                ActionButton("Block \(contact.name)") {
                                    try await earth.post("settings/blocks/\(contact.id)/block")
                                    options = false
                                    earth.revision += 1
                                    dismiss()
                                }
                            }
                            ActionButton("Hide conversation") {
                                try await earth.post("messages/\(id)/hide?grouped=true")
                                options = false
                                dismiss()
                            }
                        }.navigationTitle("Conversation").toolbar { Button("Done") { options = false } }
                    }
                }
            }.task {
                while !Task.isCancelled {
                    await load()
                    do { try await Task.sleep(for: .seconds(10)) } catch { return }
                }
            }
    }
}
