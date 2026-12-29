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
    func secret(_ me: String, _ peer: String) async throws -> SharedSecret {
        let key = try await identity(me)
        var publicKey = key.publicKey
        if me != peer {
            let result: PublicIdentity = try await request("messaging-keys/" + peer)
            let data = try Data(encoded: result.publicKey)
            publicKey = try P256.KeyAgreement.PublicKey(x963Representation: data)
            guard try stored("\(Self.origin):peer:\(me):\(peer)", initial: data) == data else {
                throw Problem("This traveler’s messaging key changed. Delivery blocked.")
            }
        }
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
        for index in chat.messages.indices {
            let item = chat.messages[index]
            guard item.text.hasPrefix("e2ee:") else { continue }
            let prefix = "e2ee:group:v1:"
            let group = item.text.hasPrefix(prefix)
            let peer = group ? item.senderId : chat.otherUser.id
            guard item.senderId == viewer || item.senderId == peer else { throw Problem("Unknown sender.") }
            if cache[peer] == nil { cache[peer] = try await secret(viewer, peer) }
            let cipher = try Cipher(secret: cache[peer]!, from: item.senderId, to: item.senderId == viewer ? peer : viewer)
            if group {
                let parts = try JSONDecoder().decode([String].self, from: Data(item.text.dropFirst(prefix.count).utf8))
                guard parts.count == 2 else { throw Problem("Invalid group message.") }
                let key = try SymmetricKey(data: Data(encoded: cipher.open(parts[1])))
                chat.messages[index].text = try Cipher(group: key, thread: chat.id, from: item.senderId).open(parts[0])
            } else { chat.messages[index].text = try cipher.open(item.text) }
        }
    }
}
