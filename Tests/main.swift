import Foundation
import CryptoKit

// Disposable WebCrypto fixtures generated with the frontend's wire format.
let sender = try P256.KeyAgreement.PrivateKey(rawRepresentation: Data(encoded: "SXidoGBA8e0UHi8Cn6qf-7VaQtdyHhoJHD87Blralis"))
let peer = try P256.KeyAgreement.PublicKey(x963Representation: Data(encoded: "BIIt3WblHLsfslS1mC5um-9hPzbTmpiglp4Vilwr6O63qsvTWlpRnjK0I0qToMglqxGVAkwtcF1-zQ6d1W4QOLU"))
let shared = try sender.sharedSecretFromKeyAgreement(with: peer)
let cipher = try Cipher(secret: shared, from: "a", to: "b")
let payload = "e2ee:v1:a1Lom-CAVKjYNHeY:FbKz2vIYSJH2Xfwgb8xqwrtF4n_V5lEn5SqJHcqDEYKI7KbL8w"
let message = try cipher.open(payload)
precondition(message == "Meet at the lake 🌏")
let reverse = try Cipher(secret: shared, from: "b", to: "a")
precondition((try? reverse.open(payload)) == nil)
let group = try Cipher(group: SymmetricKey(size: .bits256), thread: "trip", from: "a")
let roundTrip = try group.open(group.seal(message))
precondition(roundTrip == message)

let json = #"[{"id":"1","title":"Tokyo","location":"Japan","spotsLeft":2,"startDate":"2027-01-03"},{"id":"2","title":"Coffee","city":"Pune","type":"Cafe Hopping","groupSize":4,"participants":1}]"#
let plans = try JSONDecoder().decode([Plan].self, from: Data(json.utf8))
precondition(plans[0].path == "trips/1" && plans[0].availability == "2 left")
precondition(plans[1].path == "quickies/2" && plans[1].cover == "cafe")
precondition(plans[1].availability == "3 left")
print("Model and message checks passed")

let decoder = JSONDecoder()
let adult = try decoder.decode(Person.self, from: Data(#"{"id":"a","name":"A","participation":{"adult":true,"accepted":true}}"#.utf8))
let guest = try decoder.decode(Person.self, from: Data(#"{"id":"b","name":"B"}"#.utf8))
let prefs = try decoder.decode(Preferences.self, from: Data(#"{"vixenMode":false,"canUseVixen":false,"peersMode":false,"magnetMode":true,"location":true,"magnetAvailable":true,"magnetRadiusKm":15,"magnetRelease":"day","profilePicture":true,"lastSeen":true,"active":true,"readReceipts":true,"notifications":true}"#.utf8))
precondition(prefs.allowsMagnet(user:adult,active:true,authorized:true,paused:false))
precondition(!prefs.allowsMagnet(user:guest,active:true,authorized:true,paused:false))
precondition(!prefs.allowsMagnet(user:adult,active:false,authorized:true,paused:false))
precondition(!prefs.allowsMagnet(user:adult,active:true,authorized:false,paused:false))
precondition(!prefs.allowsMagnet(user:adult,active:true,authorized:true,paused:true))
let pull = try decoder.decode(Conversation.self, from: Data(#"{"id":"p","otherUser":{"id":"b","name":"B"},"messageRequest":{"id":"p","status":"pending","isRecipient":true},"messages":[],"canReply":false}"#.utf8))
precondition(!pull.writable && pull.messageRequest?.isRecipient == true)
let groupChat = try decoder.decode(Conversation.self, from: Data(#"{"id":"g","otherUser":{"id":"g","name":"Group"},"groupMembers":["a","b"],"messages":[],"canReply":true,"readOnly":true}"#.utf8))
precondition(!groupChat.writable)
var search = SearchOptions()
search.near = true
search.values["maxBudget"] = "300"
search.topics = ["Nature","Adventure"]
let route = search.path("trips", city:"A & B", country:"IN", radius:30, from:nil, people:2, offset:100)
let params = URLComponents(string:route)!.queryItems!
precondition(params.contains(URLQueryItem(name:"originCity",value:"A & B")))
precondition(params.contains(URLQueryItem(name:"categories",value:"Adventure,Nature")))
precondition(params.contains(URLQueryItem(name:"offset",value:"100")))
let activity = search.path("quickies",city:"Delhi",country:"IN",radius:30,from:nil,people:2)
precondition(!activity.contains("maxBudget") && activity.contains("originCountry=IN"))
print("Magnet, conversation and search checks passed")
