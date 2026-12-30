import SwiftUI
import CoreLocation
import AVFoundation

@MainActor final class CityLocator: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published var busy = false
    @Published var error = ""
    @Published var city = ""
    weak var earth: Earth?

    func locate(_ earth: Earth) {
        self.earth = earth
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        error = ""
        busy = true
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        else { request() }
    }
    private func request() {
        guard busy else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        case .notDetermined: break
        default:
            error = "Location unavailable. Enter a city or allow location in Settings."
            busy = false
        }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.request() }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.busy = false
            self.error = "Couldn’t find your location. Enter a city instead."
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let point = locations.last?.coordinate else { return }
        Task { @MainActor in
            struct Place: Decodable { let city: String? }
            guard self.busy, let earth = self.earth else { return }
            defer { self.busy = false }
            do {
                struct Saved: Decodable { let location: Place }
                let body = ["latitude":point.latitude,"longitude":point.longitude]
                let place: Place
                if earth.user != nil && earth.preferences?.location == true {
                    let saved: Saved = try await earth.request("auth/location", body)
                    place = saved.location
                } else { place = try await earth.request("location/resolve", body) }
                guard let city = place.city else { throw Problem("No city found. Choose a city manually.") }
                self.city = city
            } catch { self.error = error.localizedDescription }
        }
    }
}

struct LocateButton: View {
    @EnvironmentObject var earth: Earth
    @StateObject private var locator = CityLocator()
    @Binding var city: String
    var body: some View {
        Button("Use current location") { locator.locate(earth) }
            .disabled(locator.busy).onReceive(locator.$city) { if !$0.isEmpty { city = $0 } }
        if locator.busy { ProgressView() }
        if !locator.error.isEmpty { Text(locator.error) }
        Text(earth.preferences?.location == true ? "Earth will save your location to find nearby plans." : "Earth uses your coordinates once to find your city.").font(.footnote)
    }
}

struct SelfieCamera: UIViewControllerRepresentable {
    @Binding var capture: UIImage?
    @Environment(\.dismiss) var dismiss
    final class Delegate: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let camera: SelfieCamera
        init(_ camera: SelfieCamera) { self.camera = camera }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { camera.dismiss() }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey:Any]) {
            camera.capture = info[.originalImage] as? UIImage
            camera.dismiss()
        }
    }
    func makeCoordinator() -> Delegate { Delegate(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraDevice = .front
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
}

struct VerifyPhoto: View {
    @EnvironmentObject var earth: Earth
    struct Verification: Decodable { let avatarVerified: Bool }
    let userID: String
    var privately = false
    @State private var capture: UIImage?
    @State private var camera = false
    @State private var submitted = false
    var body: some View {
        Form {
            if submitted { Text(privately ? "Sent for private review." : "Profile photo verified.") }
            else {
                Text(privately ? "Send a selfie for private review. A moderator can view it while pending. Earth removes it from review after a decision." : "Take a selfie in good lighting. Earth compares it with your saved profile photo on the server and discards the selfie after the check.")
                if let capture {
                    Image(uiImage: capture).resizable().scaledToFit().frame(maxHeight: 280)
                    ActionButton("Verify photo") {
                        guard let image = await capture.byPreparingThumbnail(ofSize: CGSize(width: 960, height: 960)),
                              let data = image.jpegData(compressionQuality: 0.9) else { throw Problem("Take another photo.") }
                        if privately {
                            let _: Receipt = try await earth.request("verification-requests", photo: data)
                            self.capture = nil
                            submitted = true
                            return
                        }
                        let result: Verification = try await earth.request("profiles/\(userID)/verify-photo", photo: data)
                        guard result.avatarVerified else { throw Problem("Could not verify this selfie.") }
                        self.capture = nil
                        submitted = true
                    }
                }
                ActionButton(capture == nil ? "Open camera" : "Retake") {
                    guard UIImagePickerController.isCameraDeviceAvailable(.front),
                          await AVCaptureDevice.requestAccess(for: .video) else {
                        throw Problem("A front camera and camera access are required. Check Settings.")
                    }
                    camera = true
                }
            }
        }.navigationTitle(privately ? "Verify privately" : "Verify photo").fullScreenCover(isPresented: $camera) { SelfieCamera(capture: $capture) }
    }
}
