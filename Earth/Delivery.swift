import Foundation

struct MissingPeerKey: LocalizedError {
    var errorDescription: String? { "Waiting for the traveler to set up encrypted messaging." }
}

struct QueuedContact: Codable {
    let path, peer, ciphertext: String
    let seats: Int?
}

extension Earth {
    func queueKey(_ user: String) -> String { "earth.queue.\(Self.origin).\(user)" }

    func restoreContacts(_ user: String) {
        let data = UserDefaults.standard.data(forKey: queueKey(user)) ?? Data()
        pending = (try? JSONDecoder().decode([QueuedContact].self,from: data)) ?? []
    }

    private func storeContacts(_ user: String) throws {
        UserDefaults.standard.set(try JSONEncoder().encode(pending),forKey: queueKey(user))
    }

    func contact(_ path: String, peer: String, text: String, seats: Int? = nil) async throws -> String? {
        guard let me = user?.id else { throw Problem("Sign in to send this request.") }
        guard !pending.contains(where: { $0.path == path }) else { throw Problem("Already queued for delivery.") }
        let payload: String
        do { payload = try await transport(me, peer, text) }
        catch is MissingPeerKey {
            let shared = try await secret(me, me)
            let sealed = try Cipher(secret: shared, from: me, to: me).seal(text)
            guard user?.id == me else { throw CancellationError() }
            pending.append(QueuedContact(path: path,peer: peer,ciphertext: sealed,seats: seats))
            try storeContacts(me)
            return nil
        }
        guard user?.id == me else { throw CancellationError() }
        var fields: [String:Any] = ["text":payload]
        fields["seats"] = seats
        let receipt: ThreadResult = try await request(path, fields)
        return receipt.threadId ?? receipt.id
    }

    func deliverPending(_ me: String) async {
        guard !delivering else { return }
        delivering = true
        defer { delivering = false }
        for item in pending {
            guard !Task.isCancelled, user?.id == me else { return }
            do {
                let local = try await secret(me, me)
                let shared = try await secret(me, item.peer)
                let text = try Cipher(secret: local, from: me, to: me).open(item.ciphertext)
                let sealed = try Cipher(secret: shared, from: me, to: item.peer).seal(text)
                var fields: [String:Any] = ["text":sealed]
                fields["seats"] = item.seats
                guard !Task.isCancelled, user?.id == me else { return }
                try await post(item.path,fields)
                guard user?.id == me else { return }
                pending.removeAll { $0.path == item.path }
                try storeContacts(me)
                revision += 1
            } catch is MissingPeerKey { continue }
            catch { if !Task.isCancelled { deliveryIssue = error.localizedDescription } }
        }
        if pending.isEmpty { deliveryIssue = "" }
    }
}
