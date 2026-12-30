import SwiftUI
import AuthenticationServices
import CryptoKit

private struct SocialConfig: Decodable {
    struct Providers: Decodable { let apple, google: Bool }
    let ios: Providers
}

private struct LoginChallenge: Decodable { let nonce: String }

@MainActor private final class GoogleBrowser: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?
    private var anchor: UIWindow?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        // The window is retained for the duration of the system browser session.
        anchor ?? ASPresentationAnchor()
    }

    func token(clientID: String, scheme: String, nonce: String) async throws -> String {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?.keyWindow else {
            throw Problem("Open Earth to continue signing in.")
        }
        anchor = window
        defer { session = nil; anchor = nil }
        let verifier = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0).encoded }
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).encoded
        let state = UUID().uuidString
        let redirect = scheme + ":/oauth2redirect"
        var start = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        start.queryItems = [
            "client_id":clientID, "redirect_uri":redirect, "response_type":"code",
            "scope":"openid email profile", "state":state, "nonce":nonce,
            "code_challenge":challenge, "code_challenge_method":"S256", "prompt":"select_account"
        ].map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = start.url else { throw Problem("Check Google sign-in configuration.") }
        let callback: URL = try await withCheckedThrowingContinuation { continuation in
            let browser = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { result, error in
                if let result { continuation.resume(returning: result) }
                else { continuation.resume(throwing: error ?? CancellationError()) }
            }
            browser.presentationContextProvider = self
            session = browser
            if !browser.start() { continuation.resume(throwing: Problem("Unable to open Google sign-in.")) }
        }
        guard callback.scheme == scheme, callback.host == nil, callback.path == "/oauth2redirect",
              let params = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems,
              params.first(where: { $0.name == "state" })?.value == state,
              let code = params.first(where: { $0.name == "code" })?.value else {
            throw Problem("Google sign-in was not completed.")
        }

        var form = URLComponents()
        form.queryItems = [
            "code":code, "client_id":clientID, "code_verifier":verifier,
            "grant_type":"authorization_code", "redirect_uri":redirect
        ].map { URLQueryItem(name: $0.key,value: $0.value) }
        var request = URLRequest(url: URL(string:"https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B").data(using:.utf8)
        request.setValue("application/x-www-form-urlencoded",forHTTPHeaderField:"Content-Type")
        let network = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
        defer { network.finishTasksAndInvalidate() }
        let (data,response) = try await network.data(for:request)
        struct Tokens: Decodable { let id_token: String }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let tokens = try? JSONDecoder().decode(Tokens.self, from:data) else {
            throw Problem("Google could not complete sign-in. Please try again.")
        }
        return tokens.id_token
    }
}

struct SocialLogin: View {
    @EnvironmentObject var earth: Earth
    @Environment(\.colorScheme) private var scheme
    let register: Bool
    @Binding var busy: Bool
    @StateObject private var browser = GoogleBrowser()
    @State private var providers: SocialConfig.Providers?
    @State private var accepted = false
    @State private var appleNonce = ""
    @State private var error = ""
    @State private var attempt = 0

    private let clientID = Bundle.main.object(forInfoDictionaryKey:"GoogleIOSClientID") as? String ?? ""
    private var callbackScheme: String { clientID.split(separator: ".").reversed().joined(separator: ".") }
    private var google: Bool {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String:Any]]
        let schemes = types?.first?["CFBundleURLSchemes"] as? [String]
        return providers?.google == true && clientID.hasSuffix(".apps.googleusercontent.com") &&
            schemes?.contains(callbackScheme) == true
    }
    private var apple: Bool {
        providers?.apple == true && Bundle.main.object(forInfoDictionaryKey:"AppleLoginEnabled") as? String == "YES"
    }
    private var blocked: Bool { busy || (register && !accepted) }

    private func challenge(_ provider: String) async throws -> String {
        let value: LoginChallenge = try await earth.request("auth/social/challenge",["provider":provider])
        return value.nonce
    }
    private func finish(_ provider: String, nonce: String, token: String, name: String? = nil) async throws {
        var body: [String:Any] = ["provider":provider,"nonce":nonce,"token":token]
        if let name, !name.isEmpty { body["name"] = name }
        if register && accepted {
            body["adultConfirmed"] = true
            body["rulesVersion"] = Auth.rulesVersion
        }
        let user: Person = try await earth.request("auth/social/ios", body)
        earth.user = user
        earth.login = false
    }
    private func appleResult(_ result: Result<ASAuthorization,Error>) {
        let nonce = appleNonce
        appleNonce = ""
        Task {
            defer { busy = false; attempt += 1 }
            do {
                let authorization = try result.get()
                guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                      let data = credential.identityToken, let token = String(data:data,encoding:.utf8) else {
                    throw Problem("Apple did not return a sign-in token.")
                }
                let name = credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) }
                try await finish("apple",nonce:nonce,token:token,name:name)
            } catch let failure as ASAuthorizationError where failure.code == .canceled {
                return
            } catch { self.error = error.localizedDescription }
        }
    }
    private func googleLogin() {
        busy = true
        error = ""
        Task {
            defer { busy = false }
            do {
                let nonce = try await challenge("google")
                let token = try await browser.token(clientID:clientID, scheme:callbackScheme, nonce:nonce)
                try await finish("google",nonce:nonce,token:token)
            } catch let failure as ASWebAuthenticationSessionError where failure.code == .canceledLogin {
                return
            } catch { self.error = error.localizedDescription }
        }
    }
    var body: some View {
        Section {
            if apple || google {
                if register {
                    PolicyLink(title:"Community Rules",path:"/community-rules")
                    PolicyLink(title:"Privacy",path:"/privacy")
                    Toggle("I’m 18 or older and agree to the Community Rules",isOn:$accepted).disabled(busy)
                }
                if apple {
                    SignInWithAppleButton(register ? .signUp : .continue) { request in
                        busy = true
                        error = ""
                        request.requestedScopes = [.email,.fullName]
                        request.nonce = SHA256.hash(data:Data(appleNonce.utf8)).map { String(format:"%02x",$0) }.joined()
                    } onCompletion: { result in appleResult(result) }
                    .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
                    .frame(height:48).disabled(blocked || appleNonce.isEmpty)
                }
                if google {
                    Button(register ? "Sign up with Google" : "Continue with Google") { googleLogin() }
                        .buttonStyle(.borderedProminent).controlSize(.large).disabled(blocked)
                }
                if busy { ProgressView("Connecting…") }
            }
            if !error.isEmpty {
                Text(error).foregroundStyle(.red)
                Button("Try again") { error = ""; attempt += 1 }.disabled(busy)
            }
        }.task(id:attempt) {
            do {
                let config: SocialConfig = try await earth.request("auth/social/config")
                providers = config.ios
                while apple && !Task.isCancelled {
                    if !busy {
                        let fresh = try await challenge("apple")
                        if !busy { appleNonce = fresh }
                    }
                    try await Task.sleep(for:.seconds(240))
                }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
}
