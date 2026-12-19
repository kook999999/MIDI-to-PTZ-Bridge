import Foundation
import SwiftUI
import Darwin

struct TrackingSettings: Codable, Equatable {
    var midi = false
    var onNote = 100
    var offNote = 101
    var port = 80
}

struct TrackingLogin {
    var username = ""
    var password = ""
}

private final class CameraSession: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let login: TrackingLogin
    init(_ login: TrackingLogin) { self.login = login }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let method = challenge.protectionSpace.authenticationMethod
        guard !login.username.isEmpty, challenge.previousFailureCount == 0,
              !challenge.protectionSpace.isProxy(),
              [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest].contains(method) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(user: login.username, password: login.password, persistence: .none))
    }
}

struct TrackingError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum TrackingClient {
    static func perform(_ target: Bool?, camera: Camera, login: TrackingLogin) async throws -> Bool {
        var ip = in_addr()
        guard inet_pton(AF_INET, camera.host, &ip) == 1, (1...65535).contains(camera.tracking.port) else {
            throw TrackingError("Check the camera IPv4 address and HTTP port.")
        }
        let base = "http://\(camera.host):\(camera.tracking.port)/cgi-bin/param.cgi?"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 6
        let session = URLSession(configuration: configuration, delegate: CameraSession(login), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        func post(_ action: String, _ body: String) async throws -> String {
            guard let url = URL(string: base + action) else { throw TrackingError("Invalid camera address.") }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data(body.utf8)
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(for: request)
            } catch let error as URLError where [.userCancelledAuthentication, .userAuthenticationRequired, .cancelled].contains(error.code) {
                throw TrackingError("Check the camera web login.")
            }
            guard let http = response as? HTTPURLResponse else { throw TrackingError("Missing HTTP response.") }
            guard http.statusCode == 200 else { throw TrackingError("\(action) · HTTP \(http.statusCode)") }
            return String(decoding: data, as: UTF8.self)
        }

        func result(_ action: String, _ body: String) async throws -> String {
            let reply = try await post(action, body)
            let json = try? JSONDecoder().decode([String: [String: String]].self, from: Data(reply.utf8))
            guard let value = json?["Response"]?["Result"] else {
                throw TrackingError("\(action) · Unexpected reply. Check camera model and login.")
            }
            return value
        }

        if let target {
            let body = "cururl=http://&path=%2Fdata%2Ftrack.conf&common.track=\(target ? 1 : 0)"
            guard try await result("write_path", body) == "Success" else {
                throw TrackingError("Camera rejected the tracking setting.")
            }
            // Both switches on the F51.V web page send the same two follow-up packets.
            for bytes in [[0x81,0x0A,0x11,0x54,0xFF,0xFF], [0x81,0x0A,0x01,0x04,0x1D,0x17,0xFF]] {
                let hex = bytes.map { String(format: "0x%02X", $0) }.joined(separator: "%2C")
                let reply = try await result("post_visca", "cururl=http://&len=\(bytes.count)&visca=\(hex)")
                guard reply.lowercased().hasPrefix("0x81,") || reply == "Success" else {
                    throw TrackingError("Unexpected VISCA reply. Refresh tracking status.")
                }
            }
        }
        let state = try await post("get_path", "path=/data/track.conf")
        for line in state.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1)
            guard parts.count == 2, parts[0] == "common.track" else { continue }
            switch parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "\" \t")) {
            case "1": return true
            case "0": return false
            default: break
            }
        }
        throw TrackingError("Cannot read common.track. Check camera model and login.")
    }
}

struct TrackingTab: View {
    @EnvironmentObject var model: BridgeModel
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Auto Tracking").font(.title2)
            Text("F51.V cameras · Refresh reads the current setting. On and Off may move the camera.")
                .foregroundStyle(.secondary)
            if model.config.cameras.isEmpty { Text("Add a camera in Cameras to get started.") }
            ScrollView {
                VStack(spacing: 14) {
                    ForEach($model.config.cameras) { $camera in
                        TrackingCard(camera: $camera)
                    }
                }.padding(3)
            }
        }.padding(8)
    }
}

private struct TrackingCard: View {
    @EnvironmentObject var model: BridgeModel
    @Binding var camera: Camera
    @State private var showLogin = false
    var body: some View {
        let address = camera.webAddress
        let status = model.trackingStatus[address] ?? "Not checked"
        let login = Binding(get: { model.logins[address] ?? TrackingLogin() }, set: { model.logins[address] = $0 })
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(camera.name).font(.headline)
                    Text(camera.host).foregroundStyle(.secondary)
                    Spacer()
                    Text("HTTP Port")
                    TextField("80", value: $camera.tracking.port, format: .number.grouping(.never))
                        .frame(width: 68)
                }
                HStack {
                    Text("Last read").foregroundStyle(.secondary)
                    Text(status).monospacedDigit()
                    Spacer()
                    Button("Refresh") { model.track(camera, nil) }
                    Button("Track On") { model.track(camera, true) }
                    Button("Track Off") { model.track(camera, false) }
                }
                Divider()
                HStack(spacing: 16) {
                    Toggle("MIDI · CH \(camera.channel)", isOn: $camera.tracking.midi)
                        .toggleStyle(.switch)
                    Spacer()
                    Stepper("On Note  \(camera.tracking.onNote)", value: $camera.tracking.onNote, in: 0...127)
                        .frame(width: 150)
                    Stepper("Off Note  \(camera.tracking.offNote)", value: $camera.tracking.offNote, in: 0...127)
                        .frame(width: 150)
                }
                if camera.tracking.midi, let warning = model.trackingConflict(camera) {
                    Label("Tracking MIDI paused. " + warning, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
                DisclosureGroup("Camera web login (optional)", isExpanded: $showLogin) {
                    HStack {
                        TextField("Username", text: login.username)
                        SecureField("Password", text: login.password)
                        Text("Cleared on quit").font(.caption).foregroundStyle(.secondary)
                    }.padding(.top, 4)
                }
            }.padding(10)
        }
    }
}
