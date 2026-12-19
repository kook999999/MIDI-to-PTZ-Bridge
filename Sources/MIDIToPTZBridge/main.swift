import AppKit
import SwiftUI
import CoreMIDI
import Network
import ServiceManagement
import Foundation
import Darwin

enum CameraTransport: String, Codable, CaseIterable, Identifiable {
    case udp = "UDP"
    case tcp = "TCP"
    var id: String { rawValue }
}

struct Camera: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var host: String
    var port: Int
    var channel: Int
    var presetMin: Int = 0
    var presetMax: Int = 15
    var transport: CameraTransport = .udp

    var tracking = TrackingSettings()
    var webAddress: String { "\(host):\(tracking.port)" }

    private enum CodingKeys: String, CodingKey {
        case id, name, host, port, channel, presetMin, presetMax, transport, tracking
    }

    init(
        id: UUID = UUID(), name: String, host: String, port: Int, channel: Int,
        presetMin: Int = 0, presetMax: Int = 15, transport: CameraTransport = .udp
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.channel = channel
        self.presetMin = presetMin
        self.presetMax = presetMax
        self.transport = transport
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try values.decode(String.self, forKey: .name)
        host = try values.decode(String.self, forKey: .host)
        port = try values.decode(Int.self, forKey: .port)
        channel = try values.decode(Int.self, forKey: .channel)
        presetMin = try values.decodeIfPresent(Int.self, forKey: .presetMin) ?? 0
        presetMax = try values.decodeIfPresent(Int.self, forKey: .presetMax) ?? 15
        tracking = try values.decodeIfPresent(TrackingSettings.self, forKey: .tracking) ?? TrackingSettings()
        transport = try values.decodeIfPresent(CameraTransport.self, forKey: .transport) ?? .udp
    }
}

struct Mapping: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var channel: Int
    var note: Int
    var cameraID: UUID
    var preset: Int
}

struct BridgeConfig: Codable {
    var cameras: [Camera]
    var mappings: [Mapping]
    var midiInputName: String
    var launchAtLogin: Bool

    static var initial: BridgeConfig {
        let first = Camera(name: "CAM 1", host: "192.168.1.92", port: 1259, channel: 1)
        let second = Camera(name: "CAM 2", host: "192.168.1.94", port: 1259, channel: 2)
        let rules = (0...15).map { n in
            Mapping(channel: 1, note: n, cameraID: first.id, preset: n)
        } + (0...15).map { n in
            Mapping(channel: 2, note: n, cameraID: second.id, preset: n)
        }
        return BridgeConfig(cameras: [first, second], mappings: rules, midiInputName: "All MIDI Inputs", launchAtLogin: false)
    }
}

@MainActor
final class BridgeModel: ObservableObject {
    @Published var config: BridgeConfig { didSet { save() } }
    @Published var logs: [String] = []
    @Published var midiDevices: [(id: MIDIUniqueID, name: String)] = []
    private var midiClient = MIDIClientRef()
    private var midiPort = MIDIPortRef()
    private var pending: [UUID: Task<Void, Never>] = [:]
    @Published var logins: [String: TrackingLogin] = [:]
    @Published var trackingStatus: [String: String] = [:]

    private func enqueue(_ camera: Camera, operation: @escaping @MainActor () async -> Void) {
        let previous = pending[camera.id]
        pending[camera.id] = Task {
            await previous?.value
            await operation()
        }
    }

    func trackingConflict(_ camera: Camera) -> String? {
        let settings = camera.tracking
        if settings.onNote == settings.offNote { return "Choose different On and Off notes." }
        for note in [settings.onNote, settings.offNote] {
            if config.mappings.contains(where: { $0.channel == camera.channel && $0.note == note }) {
                return "Note \(note) already recalls a preset. Choose another note."
            }
            if config.cameras.contains(where: {
                $0.id != camera.id && $0.channel == camera.channel && $0.tracking.midi &&
                [$0.tracking.onNote, $0.tracking.offNote].contains(note)
            }) { return "Note \(note) is assigned to another camera on this channel." }
        }
        return nil
    }

    func track(_ camera: Camera, _ target: Bool?) {
        let address = camera.webAddress
        let login = logins[address] ?? TrackingLogin()
        let action = target.map { $0 ? "On" : "Off" } ?? "Read"
        trackingStatus[address] = "Pending…"
        enqueue(camera) { [weak self] in
            guard let self, self.config.cameras.contains(where: { $0.id == camera.id && $0.webAddress == address }) else { return }
            let label = "\(camera.name) HTTP \(address) · Tracking"
            self.addLog("TX · \(label) · \(action)")
            self.trackingStatus[address] = "Checking…"
            do {
                let state = try await TrackingClient.perform(target, camera: camera, login: login)
                let value = state ? "On" : "Off"
                let mismatch = target != nil && target != state
                let detail = mismatch ? "Requested \(action), read \(value)" : value
                self.trackingStatus[address] = detail + " · " + Date().formatted(date: .omitted, time: .standard)
                self.addLog((mismatch ? "ERROR" : "RX") + " · \(label) · \(detail)")
            } catch {
                self.trackingStatus[address] = "Unknown · See Event Log"
                self.addLog("ERROR · \(label) · \(action) · \(error.localizedDescription)")
            }
        }
    }
    private let defaultsKey = "MIDIToPTZBridge.config"

    init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode(BridgeConfig.self, from: data) { config = decoded }
        else { config = .initial }
        refreshMIDIDevices()
        startMIDI()
        addLog("Bridge started · waiting for MIDI")
    }

    func save() {
        if let data = try? JSONEncoder().encode(config) { UserDefaults.standard.set(data, forKey: defaultsKey) }
    }

    func refreshMIDIDevices() {
        var found: [(id: MIDIUniqueID, name: String)] = []
        for index in 0..<MIDIGetNumberOfSources() {
            let endpoint = MIDIGetSource(index)
            var name: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(endpoint, kMIDIPropertyDisplayName, &name)
            var uid: Int32 = 0
            MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyUniqueID, &uid)
            found.append((MIDIUniqueID(uid), (name?.takeRetainedValue() as String?) ?? "MIDI Input"))
        }
        midiDevices = found
        reconnectMIDI()
    }

    private func startMIDI() {
        MIDIClientCreate("MIDI to PTZ Bridge" as CFString, nil, nil, &midiClient)
        MIDIInputPortCreate(midiClient, "MIDI Input" as CFString, { packetList, refCon, _ in
            guard let refCon else { return }
            let model = Unmanaged<BridgeModel>.fromOpaque(refCon).takeUnretainedValue()
            let packetOffset = MemoryLayout<MIDIPacketList>.offset(of: \.packet)!
            let packetBase = UnsafeMutableRawPointer(mutating: UnsafeRawPointer(packetList))
                .advanced(by: packetOffset)
                .assumingMemoryBound(to: MIDIPacket.self)
            var packet = UnsafeMutablePointer<MIDIPacket>(mutating: packetBase)
            for _ in 0..<packetList.pointee.numPackets {
                let p = packet.pointee
                withUnsafePointer(to: p.data) { raw in
                    raw.withMemoryRebound(to: UInt8.self, capacity: 256) { bytes in
                        let data = Array(UnsafeBufferPointer(start: bytes, count: Int(p.length)))
                        model.handleMIDIBytes(data)
                    }
                }
                packet = MIDIPacketNext(packet)
            }
        }, Unmanaged.passUnretained(self).toOpaque(), &midiPort)
        reconnectMIDI()
    }

    private func reconnectMIDI() {
        guard midiPort != 0 else { return }
        for index in 0..<MIDIGetNumberOfSources() {
            let endpoint = MIDIGetSource(index)
            var uid: Int32 = 0
            MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyUniqueID, &uid)
            let name = midiDevices.first(where: { $0.id == uid })?.name ?? ""
            if config.midiInputName == "All MIDI Inputs" || config.midiInputName == name {
                MIDIPortConnectSource(midiPort, endpoint, nil)
            }
        }
    }

    private func handleMIDIBytes(_ bytes: [UInt8]) {
        guard bytes.count >= 3 else { return }
        let status = bytes[0]
        guard status & 0xF0 == 0x90, bytes[2] > 0 else { return }
        let channel = Int(status & 0x0F) + 1
        let note = Int(bytes[1])
        Task { @MainActor in
            addLog(String(format: "MIDI · CH%d NOTE %d ON · intensity %d", channel, note, bytes[2]))
            if let camera = config.cameras.first(where: {
                $0.channel == channel && $0.tracking.midi &&
                [$0.tracking.onNote, $0.tracking.offNote].contains(note) && trackingConflict($0) == nil
            }) {
                track(camera, note == camera.tracking.onNote)
                return
            }
            guard let rule = config.mappings.first(where: { $0.channel == channel && $0.note == note }),
                  let camera = config.cameras.first(where: { $0.id == rule.cameraID }) else {
                addLog("No mapping for CH\(channel) NOTE \(note)")
                return
            }
            recall(camera: camera, preset: rule.preset)
        }
    }

    func recall(camera: Camera, preset: Int) {
        guard (camera.presetMin...camera.presetMax).contains(preset), (0...15).contains(preset) else {
            addLog("ERROR · Preset \(preset) outside configured legal range \(camera.presetMin)–\(camera.presetMax)")
            return
        }
        guard (1...65535).contains(camera.port) else {
            addLog("ERROR · \(camera.name) port must be between 1 and 65535")
            return
        }
        let command: [UInt8] = [0x81, 0x01, 0x04, 0x3F, 0x02, UInt8(preset), 0xFF]
        enqueue(camera) { [weak self] in
            self?.addLog("TX · \(camera.name) \(camera.transport.rawValue) \(camera.host):\(camera.port) · preset \(preset) · \(command.hex)")
            let entries = await Task.detached(priority: .userInitiated) {
                Self.exchange(camera: camera, command: command, preset: preset)
            }.value
            entries.forEach { self?.addLog($0) }
        }
    }

    nonisolated private static func exchange(camera: Camera, command: [UInt8], preset: Int) -> [String] {
        let socketType = camera.transport == .tcp ? SOCK_STREAM : SOCK_DGRAM
        let fd = socket(AF_INET, socketType, 0)
        guard fd >= 0 else { return ["ERROR · Could not open \(camera.transport.rawValue) socket · errno \(errno)"] }
        defer { close(fd) }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(camera.port).bigEndian
        let addressResult = camera.host.withCString { inet_pton(AF_INET, $0, &address.sin_addr) }
        guard addressResult == 1 else { return ["ERROR · Invalid IPv4 address: \(camera.host)"] }

        if camera.transport == .tcp {
            let originalFlags = fcntl(fd, F_GETFL, 0)
            guard originalFlags >= 0, fcntl(fd, F_SETFL, originalFlags | O_NONBLOCK) == 0 else {
                return ["ERROR · Could not configure TCP socket · errno \(errno)"]
            }
            let connectResult = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            if connectResult != 0 && errno != EINPROGRESS {
                let connectError = errno
                _ = fcntl(fd, F_SETFL, originalFlags)
                return ["ERROR · TCP connect failed · errno \(connectError)"]
            }
            if connectResult != 0 {
                var descriptor = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                let ready = poll(&descriptor, 1, 3000)
                if ready <= 0 {
                    let connectError = ready == 0 ? ETIMEDOUT : errno
                    _ = fcntl(fd, F_SETFL, originalFlags)
                    return ["ERROR · TCP connect timed out or failed · errno \(connectError)"]
                }
                var connectError: Int32 = 0
                var errorLength = socklen_t(MemoryLayout<Int32>.size)
                let optionResult = getsockopt(fd, SOL_SOCKET, SO_ERROR, &connectError, &errorLength)
                _ = fcntl(fd, F_SETFL, originalFlags)
                guard optionResult == 0, connectError == 0 else {
                    return ["ERROR · TCP connect failed · errno \(optionResult == 0 ? connectError : errno)"]
                }
            } else {
                _ = fcntl(fd, F_SETFL, originalFlags)
            }
        } else {
            let connectResult = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            guard connectResult == 0 else { return ["ERROR · UDP connect failed · errno \(errno)"] }
        }

        var timeout = timeval(tv_sec: 0, tv_usec: 350_000)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        if camera.transport == .tcp {
            timeout = timeval(tv_sec: 3, tv_usec: 0)
            setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        }

        if camera.transport == .udp {
            let sent = command.withUnsafeBytes { raw in send(fd, raw.baseAddress, command.count, 0) }
            guard sent == command.count else { return ["ERROR · UDP send failed · errno \(errno)"] }
        } else {
            var totalSent = 0
            while totalSent < command.count {
                let sent = command.withUnsafeBytes { raw in
                    send(fd, raw.baseAddress!.advanced(by: totalSent), command.count - totalSent, 0)
                }
                if sent < 0 && errno == EINTR { continue }
                guard sent > 0 else { return ["ERROR · TCP send failed · errno \(errno)"] }
                totalSent += sent
            }
        }

        let deadline = Date().addingTimeInterval(2.0)
        var entries: [String] = []
        var gotACK = false
        var gotCompletion = false
        var gotVISCAError = false
        var tcpFrame: [UInt8] = []

        func record(_ response: [UInt8]) {
            let type = Self.classify(response)
            entries.append("RX · \(camera.name) · \(type) · \(response.hex)")
            if type == "ACK" { gotACK = true }
            if type == "Completion" { gotCompletion = true }
            if type.hasPrefix("Error") { gotVISCAError = true }
        }

        while Date() < deadline && !gotCompletion && !gotVISCAError {
            var buffer = [UInt8](repeating: 0, count: 512)
            let count = recv(fd, &buffer, buffer.count, 0)
            if count > 0 {
                let received = Array(buffer.prefix(count))
                if camera.transport == .tcp {
                    for byte in received {
                        tcpFrame.append(byte)
                        if byte == 0xFF {
                            record(tcpFrame)
                            tcpFrame.removeAll(keepingCapacity: true)
                        }
                    }
                } else {
                    record(received)
                }
            } else if count == 0 && camera.transport == .tcp {
                break
            } else if errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR {
                entries.append("ERROR · \(camera.transport.rawValue) receive failed · errno \(errno)")
                break
            }
        }

        if entries.isEmpty { entries.append("TIMEOUT · No VISCA response from \(camera.name) over \(camera.transport.rawValue)") }
        else if gotACK && !gotCompletion && !gotVISCAError {
            entries.append("WARNING · \(camera.name) acknowledged preset \(preset), but no Completion reply arrived within 2 seconds")
        }
        return entries
    }

    nonisolated static func classify(_ bytes: [UInt8]) -> String {
        guard bytes.count >= 3 else { return "Unknown response" }
        if bytes.contains(where: { $0 & 0xF0 == 0x60 }) { return "Error (VISCA error reply)" }
        if bytes.contains(where: { $0 & 0xF0 == 0x40 }) { return "ACK" }
        if bytes.contains(where: { $0 & 0xF0 == 0x50 }) { return "Completion" }
        return "VISCA response"
    }

    func test(camera: Camera, preset: Int) { recall(camera: camera, preset: preset) }
    func addCamera() { config.cameras.append(Camera(name: "CAM \(config.cameras.count + 1)", host: "192.168.1.100", port: 1259, channel: min(16, config.cameras.count + 1))) }
    func addMapping() {
        guard let camera = config.cameras.first else { return }
        config.mappings.append(Mapping(channel: camera.channel, note: 0, cameraID: camera.id, preset: camera.presetMin))
    }
    func deleteMapping(_ id: UUID) { config.mappings.removeAll { $0.id == id } }
    func deleteCamera(_ id: UUID) {
        config.cameras.removeAll { $0.id == id }
        config.mappings.removeAll { $0.cameraID == id }
    }
    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            config.launchAtLogin = enabled
            addLog("Login startup \(enabled ? "enabled" : "disabled")")
        } catch {
            config.launchAtLogin = false
            addLog("ERROR · Login startup: \(error.localizedDescription)")
        }
    }
    func addLog(_ line: String) {
        let stamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        logs.insert("\(stamp)  \(line)", at: 0)
        if logs.count > 300 { logs.removeLast(logs.count - 300) }
    }
}

extension Array where Element == UInt8 {
    var hex: String { map { String(format: "%02X", $0) }.joined(separator: " ") }
}

@main
struct MIDIToPTZBridgeApp: App {
    // A monochrome camera and MIDI meters stay legible on both menu bar themes.
    private static let menuIcon: NSImage = {
        let icon = NSImage(size: NSSize(width: 25, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let lens = NSBezierPath(ovalIn: NSRect(x: 3, y: 6, width: 11, height: 11))
            lens.appendOval(in: NSRect(x: 5.5, y: 8.5, width: 6, height: 6))
            lens.windingRule = .evenOdd
            lens.fill()
            NSBezierPath(ovalIn: NSRect(x: 7, y: 10, width: 3, height: 3)).fill()
            let cradle = NSBezierPath()
            cradle.move(to: NSPoint(x: 1, y: 11))
            cradle.curve(to: NSPoint(x: 16, y: 11), controlPoint1: NSPoint(x: 1, y: 1),
                          controlPoint2: NSPoint(x: 16, y: 1))
            cradle.lineWidth = 1.8
            cradle.lineCapStyle = .round
            cradle.stroke()
            NSBezierPath(roundedRect: NSRect(x: 3, y: 1, width: 11, height: 2.5), xRadius: 1, yRadius: 1).fill()
            for (index, height) in [CGFloat(5), 11, 7].enumerated() {
                let bar = NSRect(x: CGFloat(18 + index * 3), y: 9 - height / 2, width: 1.8, height: height)
                NSBezierPath(roundedRect: bar, xRadius: 0.9, yRadius: 0.9).fill()
            }
            return true
        }
        icon.isTemplate = true
        return icon
    }()
    @StateObject private var model = BridgeModel()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    var body: some Scene {
        MenuBarExtra {
            MenuBarView().environmentObject(model)
        } label: {
            Image(nsImage: Self.menuIcon).accessibilityLabel("MIDI to PTZ Bridge")
        }
        .menuBarExtraStyle(.window)
        Settings { SettingsView().environmentObject(model).frame(minWidth: 760, minHeight: 600) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }
}

struct MenuBarView: View {
    @EnvironmentObject var model: BridgeModel
    @State private var preset = 1
    @State private var selectedCameraID: UUID?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text("MIDI to PTZ Bridge").font(.headline); Spacer(); Button("Settings…") { NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) } }
            Text("MIDI input: \(model.config.midiInputName)").font(.caption).foregroundStyle(.secondary)
            HStack {
                Picker("Camera", selection: $selectedCameraID) {
                    ForEach(model.config.cameras) { Text("\($0.name) · \($0.host)").tag(Optional($0.id)) }
                }.labelsHidden()
                Stepper("Preset \(preset)", value: $preset, in: selectedCamera.map { $0.presetMin...$0.presetMax } ?? 0...15)
                Button("Send Test") { if let cam = selectedCamera { model.test(camera: cam, preset: preset) } }
            }
            Divider()
            Text("Recent events").font(.subheadline)
            ScrollView { LazyVStack(alignment: .leading, spacing: 4) { ForEach(model.logs.prefix(12), id: \.self) { Text($0).font(.system(.caption2, design: .monospaced)).frame(maxWidth: .infinity, alignment: .leading) } } }
                .frame(height: 200)
            HStack { Button("Settings…") { NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) }; Spacer(); Button("Quit") { NSApp.terminate(nil) } }
        }.padding(14).frame(width: 560)
    }
    private var selectedCamera: Camera? {
        model.config.cameras.first(where: { $0.id == selectedCameraID }) ?? model.config.cameras.first
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: BridgeModel
    var body: some View {
        TabView {
            camerasTab.tabItem { Label("Cameras", systemImage: "video") }
            mappingsTab.tabItem { Label("MIDI Mapping", systemImage: "pianokeys") }
            TrackingTab().tabItem { Label("Tracking", systemImage: "viewfinder") }
            logsTab.tabItem { Label("Event Log", systemImage: "list.bullet.rectangle") }
            generalTab.tabItem { Label("General", systemImage: "gear") }
        }.padding(14)
    }
    private var camerasTab: some View {
        VStack(alignment: .leading) {
            HStack { Text("Cameras").font(.title2); Spacer(); Button("Add Camera") { model.addCamera() } }
            List {
                ForEach($model.config.cameras) { $camera in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Camera Name").font(.caption).foregroundStyle(.secondary)
                                TextField("Name", text: $camera.name)
                            }.frame(width: 125, alignment: .leading)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("IP Address").font(.caption).foregroundStyle(.secondary)
                                TextField("IPv4 address", text: $camera.host)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Port").font(.caption).foregroundStyle(.secondary)
                                TextField("Port", value: $camera.port, format: .number)
                            }.frame(width: 80, alignment: .leading)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Transport").font(.caption).foregroundStyle(.secondary)
                                Picker("Transport", selection: $camera.transport) {
                                    ForEach(CameraTransport.allCases) { Text($0.rawValue).tag($0) }
                                }.labelsHidden().pickerStyle(.segmented)
                            }.frame(width: 112, alignment: .leading)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("MIDI Channel").font(.caption).foregroundStyle(.secondary)
                                Stepper("CH \(camera.channel)", value: $camera.channel, in: 1...16)
                            }.frame(width: 125, alignment: .leading)
                        }
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Preset Minimum").font(.caption).foregroundStyle(.secondary)
                                Stepper("\(camera.presetMin)", value: $camera.presetMin, in: 0...15)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Preset Maximum").font(.caption).foregroundStyle(.secondary)
                                Stepper("\(camera.presetMax)", value: $camera.presetMax, in: camera.presetMin...15)
                            }
                            Spacer()
                            Button("Test Preset \(suggestedTestPreset(for: camera))") {
                                model.test(camera: camera, preset: suggestedTestPreset(for: camera))
                            }
                            Button(role: .destructive) { model.deleteCamera(camera.id) } label: { Image(systemName: "trash") }
                        }.font(.caption)
                    }.padding(.vertical, 5)
                }
            }
            Text("Raw VISCA over the selected UDP/TCP transport · Recall: 81 01 04 3F 02 pp FF · Legal presets: 0–15.").font(.caption).foregroundStyle(.secondary)
        }.padding(8)
    }
    private var mappingsTab: some View {
        VStack(alignment: .leading) {
            HStack { Text("MIDI Note On mappings").font(.title2); Spacer(); Button("Add Mapping") { model.addMapping() } }
            Text("Only Note On with intensity greater than zero triggers a preset. MIDI channel 1–16; note 0–127; preset 0–15.").font(.caption).foregroundStyle(.secondary)
            List {
                ForEach($model.config.mappings) { $rule in
                    HStack(spacing: 10) {
                        Stepper("CH \(rule.channel)", value: $rule.channel, in: 1...16).frame(width: 110)
                        Stepper("Note \(rule.note)", value: $rule.note, in: 0...127).frame(width: 115)
                        Picker("Camera", selection: $rule.cameraID) { ForEach(model.config.cameras) { Text($0.name).tag($0.id) } }.frame(width: 150)
                        Stepper("Preset \(rule.preset)", value: $rule.preset, in: presetRange(for: rule.cameraID)).frame(width: 130)
                        Spacer()
                        Button(role: .destructive) { model.deleteMapping(rule.id) } label: { Image(systemName: "trash") }
                    }.padding(.vertical, 3)
                }
            }
        }.padding(8)
    }
    private func presetRange(for id: UUID) -> ClosedRange<Int> {
        guard let cam = model.config.cameras.first(where: { $0.id == id }) else { return 0...15 }
        return cam.presetMin...max(cam.presetMin, cam.presetMax)
    }
    private func suggestedTestPreset(for camera: Camera) -> Int {
        min(max(1, camera.presetMin), camera.presetMax)
    }
    private var logsTab: some View {
        VStack(alignment: .leading) {
            HStack { Text("MIDI, VISCA and tracking events").font(.title2); Spacer(); Button("Clear") { model.logs.removeAll() } }
            List(model.logs, id: \.self) { Text($0).font(.system(.caption, design: .monospaced)).textSelection(.enabled) }
        }.padding(8)
    }
    private var generalTab: some View {
        Form {
            Picker("MIDI input device", selection: $model.config.midiInputName) {
                Text("All MIDI Inputs").tag("All MIDI Inputs")
                ForEach(model.midiDevices, id: \.id) { Text($0.name).tag($0.name) }
            }
            Button("Refresh MIDI devices") { model.refreshMIDIDevices() }
            Toggle("Launch at login", isOn: Binding(get: { model.config.launchAtLogin }, set: { model.setLogin($0) }))
            Text("IAC Driver: enable it in Audio MIDI Setup, then choose the PTZ Control port as ProPresenter's MIDI destination.").font(.caption).foregroundStyle(.secondary)
        }.padding(18)
    }
}
