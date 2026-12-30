import SwiftUI

struct ReviewQueue: Decodable {
    struct Applicant: Decodable, Identifiable { let id, name, userId, submittedAt: String }
    let isModerator: Bool
    let requests: [Applicant]
}
struct ReportQueue: Decodable {
    struct Evidence: Decodable {
        let title: String
        let text: String?
        let photos: [String]?
        let sharedByReporter: Bool?
    }
    struct Submission: Decodable {
        let reporterName, reason: String
        let evidence: Evidence
    }
    struct Case: Decodable, Identifiable {
        let id, kind, subjectId, subjectName, createdAt: String
        let childSafety: Bool?
        let reports: [Submission]
    }
    let isModerator: Bool
    let cases: [Case]
}

struct ModeratorLinks: View {
    @EnvironmentObject var earth: Earth
    @State private var reviews: ReviewQueue?
    @State private var reports: ReportQueue?
    func update() async {
        reviews = try? await earth.request("verification-requests")
        reports = try? await earth.request("moderation/reports")
    }
    var body: some View {
        Section {
            if let queue = reviews, queue.isModerator {
                NavigationLink("Verification · \(queue.requests.count)") {
                    List(queue.requests) { applicant in
                        NavigationLink(applicant.name) {
                            PrivateReview(applicant: applicant, done: update)
                        }
                    }.navigationTitle("Private verification").refreshable { await update() }
                }
            }
            if let queue = reports, queue.isModerator {
                NavigationLink("Reports · \(queue.cases.count)") {
                    List(queue.cases) { item in
                        NavigationLink {
                            CaseReview(item: item, done: update)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(item.subjectName).bold()
                                Text(item.kind.capitalized)
                                if item.childSafety == true { Text("Priority child safety report").foregroundStyle(.red) }
                            }
                        }
                    }.navigationTitle("Content reports").refreshable { await update() }
                }
            }
        }.task { await update() }
    }
}

struct PrivateReview: View {
    @EnvironmentObject var earth: Earth
    @Environment(\.dismiss) var dismiss
    let applicant: ReviewQueue.Applicant
    let done: () async -> Void
    @State private var image: UIImage?
    @State private var reason = ""
    @State private var error = ""
    var path: String { "verification-requests/" + applicant.id }
    func resolve(_ accept: Bool) async throws {
        try await earth.post(path + (accept ? "/accepted" : "/rejected"), accept ? [:] : ["reason":reason])
        image = nil
        await done()
        dismiss()
    }
    var body: some View {
        Form {
            NavigationLink("View profile") { TravelerDestination(id: applicant.userId) }
            Text(applicant.submittedAt)
            if let image {
                Image(uiImage: image).resizable().scaledToFit().privacySensitive()
                ActionButton("Accept verification") { try await resolve(true) }
                TextField("Reason for rejection", text: $reason, axis: .vertical)
                ActionButton("Reject verification") { try await resolve(false) }.disabled(reason.count < 10)
            } else if error.isEmpty { ProgressView() } else { Text(error) }
        }.navigationTitle(applicant.name).task {
            do {
                image = try await earth.image("/api/" + path + "/photo")
                if image == nil { error = "Photo unavailable." }
            } catch { self.error = error.localizedDescription }
        }.onDisappear { image = nil }
    }
}

struct CaseReview: View {
    @EnvironmentObject var earth: Earth
    @Environment(\.dismiss) var dismiss
    let item: ReportQueue.Case
    let done: () async -> Void
    @State private var action = ""
    @State private var remarks = ""
    @State private var confirm = false
    @State private var error = ""
    @State private var busy = false
    var body: some View {
        Form {
            NavigationLink("View profile") { TravelerDestination(id: item.subjectId) }
            ForEach(item.reports.indices, id: \.self) { index in
                let report = item.reports[index]
                Section(report.reporterName) {
                    Text(report.reason).bold()
                    Text(report.evidence.title)
                    if report.evidence.sharedByReporter == true { Text("Shared by reporter").font(.caption) }
                    if let text = report.evidence.text { Text(text) }
                    ForEach(report.evidence.photos ?? [], id: \.self) { Picture(path: $0).frame(height: 200) }
                }
            }
            Section("Decision") {
                Picker("Action", selection: $action) {
                    Text("Choose").tag("")
                    Text("Warn user").tag("warn")
                    Text("Ban user").tag("ban")
                    if ["reviews","trips","quickies"].contains(item.kind) { Text("Remove content").tag("remove") }
                    Text("No action needed").tag("none")
                }
                TextField("Remarks shared with participants", text: $remarks, axis: .vertical)
                Button("Resolve report") { confirm = true }.disabled(action.isEmpty || busy)
                if !error.isEmpty { Text(error) }
            }
        }.navigationTitle(item.subjectName).privacySensitive()
            .confirmationDialog("Apply this decision and notify participants?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Confirm decision", role: .destructive) {
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            try await earth.post("moderation/reports/" + item.id, ["action":action,"remarks":remarks])
                            await done()
                            dismiss()
                        } catch { self.error = error.localizedDescription }
                    }
                }
            }
    }
}
