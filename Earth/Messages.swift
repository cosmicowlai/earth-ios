import SwiftUI

struct Inbox: View {
    @EnvironmentObject var earth: Earth
    @State private var threads: [ThreadSummary]?
    @State private var filter = "All"
    func matches(_ thread: ThreadSummary) -> Bool {
        if filter == "Unread" && thread.unread == 0 { return false }
        if filter == "Requests" && !thread.pending { return false }
        return query.isEmpty || (thread.otherName + " " + thread.tripTitle).localizedCaseInsensitiveContains(query)
    }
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
                Picker("Inbox", selection: $filter) {
                    ForEach(["All","Unread","Requests"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)
                if !earth.pending.isEmpty {
                    Text("Queued for encrypted delivery · \(earth.pending.count)")
                    if !earth.deliveryIssue.isEmpty { Text(earth.deliveryIssue) }
                    ActionButton("Retry delivery") {
                        if let me = earth.user?.id { await earth.deliverPending(me) }
                    }
                }
                ModeratorLinks()
                if earth.preferences?.magnetMode == true { NavigationLink("Pulls") { Pulls() }.badge(earth.pullUnread) }
                if let threads {
                    if threads.isEmpty { ContentUnavailableView("No messages yet", systemImage: "message") }
                    ForEach(threads.filter(matches)) { thread in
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
    @State private var safety = ""
    @State private var options = false
    @State private var reply: Conversation.Item?
    @State private var older = [Conversation.Item]()
    @State private var cursors: [HistoryCursor]?
    func more() async throws {
        guard let me = earth.user, let cursor = cursors?.first else { return }
        var page: Conversation = try await earth.request("messages/\(cursor.thread)?grouped=true&before=\(cursor.before)")
        try await earth.decode(&page, viewer: me.id)
        cursors = Array((cursors ?? []).dropFirst()) + (page.history ?? [])
        older += page.messages
    }
    func items(_ detail: Conversation) -> [Conversation.Item] {
        var merged = [Int:Conversation.Item]()
        for item in older + detail.messages { merged[item.id] = item }
        return merged.values.sorted {
            if $0.createdAt == $1.createdAt { return $0.id < $1.id }
            return ($0.createdAt ?? "") < ($1.createdAt ?? "")
        }
    }
    func resetHistory() async {
        cursors = nil
        older = []
        await load()
    }
    func load() async {
        guard let me = earth.user else { return }
        generation += 1
        let current = generation
        do {
            var detail: Conversation = try await earth.request("messages/\(id)?grouped=true")
            try await earth.decode(&detail, viewer: me.id)
            guard generation == current && earth.user?.id == me.id else { return }
            if cursors == nil { cursors = detail.history ?? [] }
            chat = detail
            error = ""
        } catch { if !Task.isCancelled && generation == current { self.error = error.localizedDescription } }
    }
    func send(_ conversation: Conversation) async throws {
        guard let me = earth.user else { return }
        let text = draft
        let token = clientID
        let quoted = reply
        var path = "messages/" + (quoted?.sourceThreadId ?? conversation.sendThreadId ?? conversation.id)
        var body: [String:Any]
        if let members = conversation.groupMembers {
            path += "/group"
            body = try await earth.groupBody(conversation.id, me.id, members, text)
        } else {
            body = ["text":try await earth.transport(me.id, conversation.otherUser.id, text)]
        }
        body["replyTo"] = quoted?.sourceId ?? quoted?.id
        body["clientMessageId"] = token
        try await earth.post(path, body)
        if clientID == token { reply = nil; draft = ""; clientID = UUID().uuidString }
        await load()
    }
    var body: some View {
        VStack {
            if !error.isEmpty { Text(error).padding() }
            if let chat {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if cursors?.isEmpty == false {
                                ActionButton("Load earlier messages") { try await more() }
                            }
                            ForEach(items(chat)) { item in
                                Bubble(chat: chat, item: item, reply: $reply, reload: resetHistory).id(item.id)
                            }
                        }.padding()
                    }.refreshable { await load() }
                        .onChange(of: chat.messages.last?.id, initial: true) {
                            if let last = chat.messages.last { reader.scrollTo(last.id, anchor: .bottom) }
                        }
                }
                if let pending = chat.messageRequest, pending.isRecipient && pending.status == "pending" && chat.readOnly != true {
                    RequestDecision(resource: "message-requests/" + pending.id, peer: chat.otherUser.id, done: load)
                }
                if chat.writable {
                    if let reply {
                        HStack {
                            Text("Reply to " + reply.text).lineLimit(2).font(.caption)
                            Button("Cancel") { self.reply = nil }
                        }.padding(.horizontal)
                    }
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
                            if chat.groupMembers == nil && chat.teamEarth != true {
                                NavigationLink("View profile") { Profile(person: chat.otherUser) }
                                if let me = earth.user {
                                    ActionButton("Encryption safety code") {
                                        safety = try await earth.safetyCode(me.id, chat.otherUser.id)
                                    }
                                    if !safety.isEmpty {
                                        Text(safety).monospaced().textSelection(.enabled)
                                        Text("Compare this code with your contact over another trusted channel.")
                                    }
                                }
                            }
                            if let shared = chat.sharedPlans {
                                ForEach(shared.trips + shared.quickies) { plan in
                                    NavigationLink(plan.title) { Detail(plan: plan) }
                                }
                            } else if let plan = chat.trip ?? chat.quickie {
                                NavigationLink(plan.title) { Detail(plan: plan) }
                            }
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
