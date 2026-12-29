import Foundation
import CryptoKit

extension Data {
    var encoded: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    init(encoded string: String) throws {
        let input = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        guard let bytes = Data(base64Encoded: input + String(repeating: "=", count: (4 - input.count % 4) % 4))
        else { throw Problem("Invalid message encoding.") }
        self = bytes
    }
}

struct Cipher {
    let key: SymmetricKey
    let context: Data
    init(secret: SharedSecret, from: String, to: String) throws {
        let info = try JSONEncoder().encode(["earth-message-v1",from,to])
        context = info
        key = secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data("Earth encrypted messages v1".utf8),
                                             sharedInfo: info, outputByteCount: 32)
    }
    init(group: SymmetricKey, thread: String, from: String) throws {
        key = group
        context = try JSONEncoder().encode(["earth-group-message-v1",thread,from])
    }
    func seal(_ text: String) throws -> String {
        let box = try AES.GCM.seal(Data(text.utf8), using: key, authenticating: context)
        let nonce = box.nonce.withUnsafeBytes { Data($0) }
        return "e2ee:v1:" + nonce.encoded + ":" + (box.ciphertext + box.tag).encoded
    }
    func open(_ text: String) throws -> String {
        let parts = text.components(separatedBy: ":")
        guard parts.count == 4, text.hasPrefix("e2ee:v1:") else { throw Problem("Invalid message.") }
        let nonce = try AES.GCM.Nonce(data: Data(encoded: parts[2]))
        let bytes = try Data(encoded: parts[3])
        let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: bytes.dropLast(16), tag: bytes.suffix(16))
        let output = try AES.GCM.open(box, using: key, authenticating: context)
        return String(decoding: output, as: UTF8.self)
    }
}
