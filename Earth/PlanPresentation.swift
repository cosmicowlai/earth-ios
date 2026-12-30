import SwiftUI

struct Gallery: View {
    let plan: Plan
    @State private var selected = 0
    @State private var full = false
    var photos: [String] { plan.photos ?? [] }
    var body: some View {
        Group {
            if photos.isEmpty { Picture(path: nil, fallback: plan.cover) }
            else {
                TabView(selection: $selected) {
                    ForEach(photos.indices, id: \.self) { i in
                        Button { selected = i; full = true } label: { Picture(path: photos[i]) }
                            .accessibilityLabel("Expand photo \(i+1) of \(photos.count)").tag(i)
                    }
                }.tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
            }
        }.frame(height: 250).clipShape(RoundedRectangle(cornerRadius: 20))
            .fullScreenCover(isPresented: $full) {
                ZStack(alignment: .topTrailing) {
                    Color.black.ignoresSafeArea()
                    TabView(selection: $selected) {
                        ForEach(photos.indices, id: \.self) { i in
                            ZoomPhoto(path: photos[i]).tag(i)
                        }
                    }.tabViewStyle(.page)
                    Button { full = false } label: { Label("Close",systemImage: "xmark.circle.fill").labelStyle(.iconOnly) }
                        .font(.title).foregroundStyle(.white).padding()
                }
            }
    }
}

struct ZoomPhoto: View {
    @EnvironmentObject var earth: Earth
    let path: String
    @State private var image: UIImage?
    @State private var failed = false
    @State private var zoom: CGFloat = 1
    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFit().scaleEffect(zoom)
                    .gesture(MagnifyGesture().onChanged { zoom = min(4,max(1,$0.magnification)) })
                    .onTapGesture(count: 2) { zoom = zoom == 1 ? 2 : 1 }
            } else if failed { Text("Photo unavailable").foregroundStyle(.white) }
            else { ProgressView().tint(.white) }
        }.task {
            image = try? await earth.image(path)
            failed = image == nil
        }
    }
}

struct PlanSections: View {
    let plan: Plan
    @State private var tab = "Overview"
    var stops: [String] {
        (plan.itinerary ?? "").split(whereSeparator: { $0.isNewline }).map { String($0) }
    }
    var body: some View {
        if !plan.quick {
            Picker("Plan details",selection: $tab) {
                ForEach(["Overview","Itinerary","Group"],id: \.self) { Text($0) }
            }.pickerStyle(.segmented)
        }
        if tab == "Overview" {
            Text("The plan").font(.title2.bold())
            Text((plan.description ?? "").isEmpty ? "More details will be shared by the publisher." : plan.description ?? "")
            if !stops.isEmpty {
                Text("Itinerary highlights").font(.headline)
                timeline(2)
                if stops.count > 2 { Button("Full itinerary →") { tab = "Itinerary" } }
            }
        } else if tab == "Itinerary" {
            Text("Your itinerary").font(.title2.bold())
            if stops.isEmpty { Text("No itinerary shared yet.") }
            timeline(stops.count)
            DisclosureGroup("Good to know") {
                let values = [plan.origin,plan.meetingPoint,plan.accommodation,plan.transport,plan.languages,plan.included,plan.excluded,plan.requirements]
                let labels = ["From","Meeting point","Stay","Transport","Languages","Budget includes","Budget excludes","Other details"]
                ForEach(values.indices,id: \.self) { i in
                    if let value = values[i], !value.isEmpty { LabeledContent(labels[i],value: value).padding(.vertical,5) }
                }
            }
        } else {
            Text("Good company, going places.").font(.title2.bold())
            if let size = plan.groupSize { Text("\(plan.participants ?? 1) of \(size) travelers") }
            if let host = plan.publisher { NavigationLink("With " + host.name) { Profile(person: host) } }
        }
        if plan.costAccommodation != nil || plan.costTransport != nil || plan.costFood != nil {
            Text("Estimated costs per person").font(.headline)
            cost("Accommodation",plan.costAccommodation)
            cost("Transport",plan.costTransport)
            cost("Food",plan.costFood)
        }
        NavigationLink("Travelers") { Members(path: plan.path) }
    }
    func timeline(_ count: Int) -> some View {
        ForEach(stops.indices.prefix(count),id: \.self) { i in
            HStack(alignment: .top) {
                Text("\(i+1)").bold().foregroundStyle(.tint)
                Text(stops[i])
            }
        }
    }
    @ViewBuilder func cost(_ label: String,_ amount: Double?) -> some View {
        if let amount { LabeledContent(label) { Text(amount,format: .currency(code: plan.currency ?? "USD")) } }
    }
}

struct TravelerDestination: View {
    let id: String
    @EnvironmentObject var earth: Earth
    @State private var person: Person?
    @State private var error = ""
    var body: some View {
        Group {
            if let person { Profile(person: person) }
            else if !error.isEmpty { Text(error) }
            else { ProgressView() }
        }.task {
            do { person = try await earth.request("profiles/" + id) } catch { self.error = error.localizedDescription }
        }
    }
}
