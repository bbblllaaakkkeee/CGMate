import SwiftUI

// Options > Customize > Desk Display
// Talks to the CGMate Display (ESP32 touchscreen) on your Wi-Fi.
// The display polls Nightscout by itself; this screen only changes its settings.

struct DisplayConfig: Codable {
    var nsUrl = ""
    var unit = "mgdl"
    var urgentLow = 54, low = 70, high = 180, urgentHigh = 250, staleMin = 15
    var rotation = 1
    var showGraph = true, showDelta = true, showTir = true, showClock = true, hour24 = false
    var graphHours = 6
    var graphStyle = "line"
    var dayBright = 80
    var nightOn = false
    var nightStart = 22 * 60, nightEnd = 6 * 60, nightBright = 5, nightDim = 40, wakeSec = 60
    var nightGraph = false
    var cBg = "#121424", cIn = "#34C759", cHigh = "#FF9F0A", cLow = "#FF453A"
    var cUrgent = "#FF2D55", cAccent = "#6673FA", cText = "#F2F3F8"
    var tz = "EST5EDT,M3.2.0,M11.1.0"
    var pollSec = 60
}

@MainActor
@Observable
final class DeskDisplayModel {
    var host: String { didSet { UserDefaults.standard.set(host, forKey: "deskDisplayHost") } }
    var config = DisplayConfig()
    var status = ""
    var busy = false
    var loaded = false

    init() { host = UserDefaults.standard.string(forKey: "deskDisplayHost") ?? "cgmate-display.local" }

    private func url(_ path: String) -> URL? {
        var h = host.trimmingCharacters(in: .whitespaces)
        if !h.hasPrefix("http") { h = "http://" + h }
        return URL(string: h + path)
    }

    private func request(_ path: String, method: String = "GET", body: Data? = nil) async throws -> Data {
        guard let u = url(path) else { throw URLError(.badURL) }
        var r = URLRequest(url: u, timeoutInterval: 6)
        r.httpMethod = method
        r.httpBody = body
        let (data, resp) = try await URLSession.shared.data(for: r)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    func load() async {
        busy = true; defer { busy = false }
        do {
            config = try JSONDecoder().decode(DisplayConfig.self, from: try await request("/api/config"))
            loaded = true; status = "Connected to the display."
        } catch { status = "Can't reach the display at \(host). Is it on the same Wi-Fi?" }
    }

    func save() async {
        busy = true; defer { busy = false }
        do {
            _ = try await request("/api/config", method: "POST", body: try JSONEncoder().encode(config))
            status = "Saved. The display updates now."
        } catch { status = "Could not save: \(error.localizedDescription)" }
    }

    func send(extra: [String: Any]) async {
        busy = true; defer { busy = false }
        do {
            _ = try await request("/api/config", method: "POST", body: try JSONSerialization.data(withJSONObject: extra))
            status = "Sent."
        } catch { status = "Could not send: \(error.localizedDescription)" }
    }

    func previewBrightness(_ v: Int) async { _ = try? await request("/api/brightness?value=\(v)", method: "POST") }

    func refreshNow() async {
        _ = try? await request("/api/refresh", method: "POST")
        status = "Asked the display to fetch now."
    }
}

extension Color {
    init(deskHex: String) {
        let v = UInt32(deskHex.replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0
        self.init(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
    var deskHexString: String {
        let u = UIColor(self); var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        u.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

struct DeskDisplayView: View {
    @Environment(AppModel.self) private var appModel
    @State private var model = DeskDisplayModel()

    private func colorBinding(_ kp: WritableKeyPath<DisplayConfig, String>) -> Binding<Color> {
        Binding(get: { Color(deskHex: model.config[keyPath: kp]) },
                set: { model.config[keyPath: kp] = $0.deskHexString })
    }
    private func timeBinding(_ kp: WritableKeyPath<DisplayConfig, Int>) -> Binding<Date> {
        Binding(get: {
            let m = model.config[keyPath: kp]
            return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        }, set: {
            let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
            model.config[keyPath: kp] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        })
    }
    private func intBinding(_ kp: WritableKeyPath<DisplayConfig, Int>) -> Binding<Double> {
        Binding(get: { Double(model.config[keyPath: kp]) }, set: { model.config[keyPath: kp] = Int($0) })
    }

    var body: some View {
        Form {
            Section {
                TextField("Display address", text: $model.host)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Connect") { Task { await model.load() } }
                if !model.status.isEmpty { Text(model.status).font(.footnote).foregroundStyle(.secondary) }
            } header: { Text("Display") } footer: {
                Text("Use cgmate-display.local, or the IP address shown on the display's screen. Your phone and the display must be on the same Wi-Fi.")
            }

            if model.loaded {
                Section("Nightscout") {
                    Button("Send my Nightscout address and secret") {
                        Task { await model.send(extra: ["nsUrl": appModel.nightscoutURL, "nsSecret": appModel.nightscoutSecret]) }
                    }
                    Button("Fetch readings now") { Task { await model.refreshNow() } }
                    Stepper("Check every \(model.config.pollSec) sec", value: $model.config.pollSec, in: 30...600, step: 30)
                }
                Section("Glucose") {
                    Picker("Units", selection: $model.config.unit) { Text("mg/dL").tag("mgdl"); Text("mmol/L").tag("mmol") }
                    Stepper("Low \(model.config.low)", value: $model.config.low, in: 50...120, step: 5)
                    Stepper("High \(model.config.high)", value: $model.config.high, in: 120...300, step: 5)
                    Stepper("Urgent low \(model.config.urgentLow)", value: $model.config.urgentLow, in: 30...100, step: 1)
                    Stepper("Urgent high \(model.config.urgentHigh)", value: $model.config.urgentHigh, in: 160...400, step: 5)
                    Stepper("No Data after \(model.config.staleMin) min", value: $model.config.staleMin, in: 5...60, step: 5)
                }
                Section("Screen") {
                    Picker("Orientation", selection: $model.config.rotation) {
                        Text("Landscape").tag(1); Text("Landscape flipped").tag(3)
                        Text("Portrait").tag(0); Text("Portrait flipped").tag(2)
                    }
                    Toggle("Show graph", isOn: $model.config.showGraph)
                    Picker("Graph window", selection: $model.config.graphHours) {
                        ForEach([3, 6, 12, 24], id: \.self) { Text("\($0) hours").tag($0) }
                    }
                    Picker("Graph style", selection: $model.config.graphStyle) {
                        Text("Line").tag("line"); Text("Dots").tag("dots"); Text("Both").tag("both")
                    }
                    Toggle("Show change", isOn: $model.config.showDelta)
                    Toggle("Show time in range today", isOn: $model.config.showTir)
                    Toggle("Show clock", isOn: $model.config.showClock)
                    Toggle("24-hour clock", isOn: $model.config.hour24)
                    VStack(alignment: .leading) {
                        Text("Brightness (day) \(model.config.dayBright)%")
                        Slider(value: intBinding(\.dayBright), in: 1...100, step: 1) { editing in
                            if !editing { Task { await model.previewBrightness(model.config.dayBright) } }
                        }
                    }
                }
                Section("Night mode") {
                    Toggle("Use night mode", isOn: $model.config.nightOn)
                    if model.config.nightOn {
                        DatePicker("Starts", selection: timeBinding(\.nightStart), displayedComponents: .hourAndMinute)
                        DatePicker("Ends", selection: timeBinding(\.nightEnd), displayedComponents: .hourAndMinute)
                        VStack(alignment: .leading) {
                            Text("Brightness (night) \(model.config.nightBright)%")
                            Slider(value: intBinding(\.nightBright), in: 0...100, step: 1)
                        }
                        VStack(alignment: .leading) {
                            Text("Dim colors \(model.config.nightDim)%")
                            Slider(value: intBinding(\.nightDim), in: 5...100, step: 5)
                        }
                        Toggle("Show graph at night", isOn: $model.config.nightGraph)
                        Stepper("Tap wakes screen \(model.config.wakeSec) sec", value: $model.config.wakeSec, in: 0...600, step: 15)
                    }
                }
                Section("Colors") {
                    ColorPicker("Background", selection: colorBinding(\.cBg), supportsOpacity: false)
                    ColorPicker("In range", selection: colorBinding(\.cIn), supportsOpacity: false)
                    ColorPicker("High", selection: colorBinding(\.cHigh), supportsOpacity: false)
                    ColorPicker("Low", selection: colorBinding(\.cLow), supportsOpacity: false)
                    ColorPicker("Urgent", selection: colorBinding(\.cUrgent), supportsOpacity: false)
                    ColorPicker("Accent", selection: colorBinding(\.cAccent), supportsOpacity: false)
                    ColorPicker("Text", selection: colorBinding(\.cText), supportsOpacity: false)
                    Button("Reset to CGMate colors") {
                        let d = DisplayConfig()
                        model.config.cBg = d.cBg; model.config.cIn = d.cIn; model.config.cHigh = d.cHigh
                        model.config.cLow = d.cLow; model.config.cUrgent = d.cUrgent
                        model.config.cAccent = d.cAccent; model.config.cText = d.cText
                    }
                }
                Section {
                    Button { Task { await model.save() } } label: { Label("Save to display", systemImage: "square.and.arrow.down") }
                        .disabled(model.busy)
                } footer: { Text("The display shows readings from Nightscout and never alerts. Keep your CGM and phone alerts on.") }
            }
        }
        .navigationTitle("Desk Display")
        .task { await model.load() }
    }
}
