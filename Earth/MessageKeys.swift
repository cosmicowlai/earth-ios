import Foundation
import CryptoKit
import Security

private struct MessagingMode: Decodable { let encryptionEnabled: Bool }
private struct PublicIdentity: Decodable { let publicKey: String }

private func stored(_ account: String, initial: @autoclosure () -> Data) throws -> Data {
    let query: [String:Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "earth.messaging.v1",
        kSecAttrAccount as String: account
    ]
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query.merging([kSecReturnData as String:true]) { $1 } as CFDictionary, &result)
    if status == errSecSuccess, let data = result as? Data { return data }
    guard status == errSecItemNotFound else { throw Problem("Cannot read the messaging key.") }
    var item = query
    let data = initial()
    item[kSecValueData as String] = data
    item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw Problem("Cannot save the messaging key.") }
    return data
}

extension Earth {
    func safetyCode(_ me: String, _ other: String) async throws -> String {
        guard try await encrypted() else { throw Problem("Encryption is disabled on this service.") }
        let identityKey = try await identity(me)
        let local = identityKey.publicKey.x963Representation.encoded
        let remote = try await verifiedPeer(me, other).x963Representation.encoded
        let keys = me < other ? [me,local,other,remote] : [other,remote,me,local]
        let bytes = Array(SHA256.hash(data: try JSONEncoder().encode(keys)))
        return stride(from: 0, to: bytes.count, by: 2).map {
            String(format:"%02x%02x",bytes[$0],bytes[$0+1])
        }.joined(separator:" ")
    }

    func deleteIdentity(_ id: String) {
        let base: [String:Any] = [kSecClass as String:kSecClassGenericPassword,
                                 kSecAttrService as String:"earth.messaging.v1"]
        var query = base
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        query[kSecReturnAttributes as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let entries = result as? [[String:Any]] else { return }
        for entry in entries {
            guard let name = entry[kSecAttrAccount as String] as? String,
                  name == "\(Self.origin):identity:\(id)" || name.hasPrefix("\(Self.origin):peer:\(id):") else { continue }
            var target = base
            target[kSecAttrAccount as String] = name
            SecItemDelete(target as CFDictionary)
        }
    }

    func encrypted() async throws -> Bool {
        let mode: MessagingMode = try await request("messaging-config")
        return mode.encryptionEnabled
    }
    func identity(_ me: String) async throws -> P256.KeyAgreement.PrivateKey {
        let bytes = try stored("\(Self.origin):identity:\(me)", initial: P256.KeyAgreement.PrivateKey().rawRepresentation)
        let key = try P256.KeyAgreement.PrivateKey(rawRepresentation: bytes)
        if registered != me {
            try await post("messaging-keys/" + me, ["publicKey":key.publicKey.x963Representation.encoded])
            registered = me
        }
        return key
    }
    private func verifiedPeer(_ me: String, _ peer: String) async throws -> P256.KeyAgreement.PublicKey {
        let result: PublicIdentity = try await request("messaging-keys/" + peer)
        let data = try Data(encoded: result.publicKey)
        let key = try P256.KeyAgreement.PublicKey(x963Representation: data)
        guard try stored("\(Self.origin):peer:\(me):\(peer)", initial: data) == data else {
            throw Problem("This traveler’s messaging key changed. Delivery blocked.")
        }
        return key
    }
    func secret(_ me: String, _ peer: String) async throws -> SharedSecret {
        let key = try await identity(me)
        var publicKey = key.publicKey
        if me != peer { publicKey = try await verifiedPeer(me,peer) }
        return try key.sharedSecretFromKeyAgreement(with: publicKey)
    }
    func transport(_ me: String, _ peer: String, _ text: String) async throws -> String {
        guard try await encrypted() else { return text }
        let shared = try await secret(me, peer)
        return try Cipher(secret: shared, from: me, to: peer).seal(text)
    }
    func groupBody(_ thread: String, _ me: String, _ members: [String], _ text: String) async throws -> [String:Any] {
        var keys = [String:String]()
        guard try await encrypted() else { return ["text":text,"keys":keys] }
        let key = SymmetricKey(size: .bits256)
        let encoded = key.withUnsafeBytes { Data($0).encoded }
        for member in members {
            let shared = try await secret(me, member)
            keys[member] = try Cipher(secret: shared, from: me, to: member).seal(encoded)
        }
        return ["text":try Cipher(group: key, thread: thread, from: me).seal(text),"keys":keys]
    }
    func decode(_ chat: inout Conversation, viewer: String) async throws {
        var cache = [String:SharedSecret]()
        let conversationID = chat.id
        let other = chat.otherUser.id
        func read(_ text: String, sender: String) async throws -> String {
            guard text.hasPrefix("e2ee:") else { return text }
            let prefix = "e2ee:group:v1:"
            let group = text.hasPrefix(prefix)
            let peer = group ? sender : other
            guard sender == viewer || sender == peer else { throw Problem("Unknown sender.") }
            if cache[peer] == nil { cache[peer] = try await secret(viewer, peer) }
            let cipher = try Cipher(secret: cache[peer]!, from: sender, to: sender == viewer ? peer : viewer)
            if group {
                let parts = try JSONDecoder().decode([String].self, from: Data(text.dropFirst(prefix.count).utf8))
                guard parts.count == 2 else { throw Problem("Invalid group message.") }
                let key = try SymmetricKey(data: Data(encoded: cipher.open(parts[1])))
                return try Cipher(group: key, thread: conversationID, from: sender).open(parts[0])
            } else { return try cipher.open(text) }
        }

        for index in chat.messages.indices {
            let item = chat.messages[index]
            chat.messages[index].text = try await read(item.text, sender: item.senderId)
            if let reference = item.reply, let text = reference.text {
                let decoded = try? await read(text, sender: reference.senderId ?? "")
                chat.messages[index].reply?.text = decoded
            }
        }
    }
}
