import SwiftUI

/// A label, a control and its help, lined up with the ones above and below.
struct Setting<Content: View>: View {
    let name: String
    let hint: String
    var width: CGFloat = 104
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 8) {
            Text(name + ":").font(Aqua.font()).foregroundStyle(.black).etched()
                .lineLimit(1).frame(width: width, alignment: .trailing)
            content.frame(maxWidth: .infinity, alignment: .leading)
            HintButton(hint)
        }
        .frame(height: 26)
    }
}

/// A slider with a field for the exact number.
struct Dial: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: (Double) -> Double = { _ in 0.01 }
    var log = false
    let usual: Double
    var decimals = 0
    var scale = 1.0
    var unit = ""

    var body: some View {
        HStack(spacing: 7) {
            AquaSlider(label: label, value: $value, range: range, step: step, log: log, usual: usual)
            NumberField(label: label, value: $value, range: range, decimals: decimals, scale: scale, width: 46)
            Text(unit).font(Aqua.font()).foregroundStyle(.black).etched().frame(width: 12, alignment: .leading)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var studio: Studio
    @Local private var tab: Int

    init(tab: Int = 0) { _tab = Local(initialValue: tab) }

    var body: some View {
        VStack(spacing: 8) {
            AquaTabs(names: ["Main", "Advanced", "LoRA"], selection: $tab)
            VStack(spacing: 3) {
                switch tab {
                case 0: main
                case 1: advanced
                default: LoraView()
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 10)
            .background(Tray())
        }
    }

    @ViewBuilder private var main: some View {
        Setting(name: "Model", hint: "model") {
            AquaPopup(label: "Model", selection: Binding(get: { studio.recipe.model }, set: studio.choose(model:)),
                      options: ModelStore.names.map { ($0, ModelStore.title($0) + (studio.installed.contains($0) ? "" : " (not installed)")) })
        }
        Setting(name: "Length", hint: "length") {
            Dial(label: "Length", value: Binding(get: { studio.recipe.seconds }, set: studio.setLength), range: 0.5...studio.longest,
                 step: { $0 < 10 ? 0.1 : $0 < 60 ? 0.5 : $0 < 120 ? 1 : 5 }, log: true, usual: 12, decimals: 2, unit: "s")
        }
        HStack {
            Toggle("Fit to the sources", isOn: $studio.fits).toggleStyle(AquaCheckbox())
                .disabled(studio.recipe.sources.isEmpty)
            Spacer()
        }
        .padding(.leading, 112).frame(height: 20)
        Setting(name: "Steps", hint: "steps") {
            Dial(label: "Steps", value: Binding(get: { Double(studio.recipe.steps) }, set: { studio.recipe.steps = Int($0) }), range: 1...100,
                 step: { _ in 1 }, log: true, usual: studio.recipe.isBase ? 50 : 8)
        }
        Setting(name: "Guidance", hint: "guidance") {
            Dial(label: "Guidance", value: $studio.recipe.guidance, range: -2...10, step: { _ in 0.1 }, usual: studio.recipe.isBase ? 7 : 1, decimals: 2)
        }
        Setting(name: "Avoid", hint: "avoid") { AquaField(label: "Avoid", text: $studio.recipe.negative) }
        if studio.recipe.guidance == 1, !studio.recipe.negative.isEmpty {
            HStack(spacing: 8) {
                Text("Not used at Guidance 1.").font(Aqua.font(10)).foregroundStyle(Color(hex: 0x8A1010)).etched()
                Button("Use 3") { studio.recipe.guidance = 3 }.buttonStyle(AquaButton(size: 10))
                Spacer()
            }
            .padding(.leading, 112).frame(height: 22)
        }
        Setting(name: "Seed", hint: "seed") {
            HStack(spacing: 10) {
                NumberField(label: "Seed", value: Binding(get: { Double(studio.seed) }, set: { studio.seed = Int($0); studio.keepsSeed = true }),
                            range: 0...4_294_967_000, width: 84)
                Toggle("Keep", isOn: $studio.keepsSeed).toggleStyle(AquaCheckbox())
            }
        }
        Setting(name: "Variations", hint: "variations") {
            Dial(label: "Variations", value: Binding(get: { Double(studio.variations) }, set: { studio.variations = Int($0) }), range: 1...20, step: { _ in 1 }, usual: 1)
        }
    }

    @ViewBuilder private var advanced: some View {
        Setting(name: "Sampler", hint: "sampler") {
            AquaPopup(label: "Sampler", selection: $studio.recipe.sampler, options: [
                ("auto", studio.recipe.isBase ? "Automatic (Euler)" : "Automatic (Ping-pong)"),
                ("pingpong", "Ping-pong"), ("euler", "Euler"), ("rk4", "RK4"), ("dpmpp", "DPM++"),
            ])
        }
        Setting(name: "Softening", hint: "apg") {
            Dial(label: "Softening", value: $studio.recipe.apg, range: 0...1, usual: 1, scale: 100, unit: "%")
        }
        .disabled(studio.recipe.guidance <= 1)
        Setting(name: "Starting noise", hint: "start") {
            Dial(label: "Starting noise", value: $studio.recipe.start, range: 0.1...2, step: { _ in 0.05 }, usual: 1, decimals: 2)
        }
        .disabled(!studio.recipe.sources.isEmpty)
        Setting(name: "Tail room", hint: "room") {
            Dial(label: "Tail room", value: $studio.recipe.room, range: 0...30, step: { _ in 0.5 }, usual: 0, decimals: 1, unit: "s")
        }
        Setting(name: "Decoder", hint: "decoder") {
            AquaPopup(label: "Decoder", selection: $studio.recipe.decoder, options: [
                ("auto", studio.recipe.model.hasPrefix("medium") ? "Automatic (SAME-L)" : "Automatic (SAME-S)"), ("same-l", "SAME-L"), ("same-s", "SAME-S"),
            ])
        }
        Setting(name: "Precision", hint: "precision") {
            AquaPopup(label: "Precision", selection: $studio.recipe.precision, options: [("fp16", "fp16"), ("fp32", "fp32")])
        }
        HStack(spacing: 8) {
            Toggle("Decode in pieces", isOn: $studio.recipe.chunks).toggleStyle(AquaCheckbox()).padding(.leading, 112)
            Spacer()
            HintButton("chunks")
        }
        .frame(height: 22)
        HStack {
            Button("Use Default Settings") { studio.useDefaults() }.buttonStyle(AquaButton())
            Spacer()
        }
        .padding(.leading, 112).padding(.top, 6)
    }
}

/// Up to three add-ons, each with its strength and the steps it works in.
struct LoraView: View {
    @EnvironmentObject private var studio: Studio

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(studio.recipe.loras.indices, id: \.self) { i in
                VStack(spacing: 1) {
                    HStack(spacing: 8) {
                        Text(studio.recipe.loras[i].url.deletingPathExtension().lastPathComponent)
                            .font(Aqua.font(11, bold: true)).foregroundStyle(.black).etched().lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Remove") { studio.recipe.loras.remove(at: i) }.buttonStyle(AquaButton(size: 10))
                    }
                    Setting(name: "Strength", hint: "lorastrength", width: 60) {
                        Dial(label: "Strength", value: bind(i, \.strength, 1), range: 0...2, step: { _ in 0.05 }, usual: 1, decimals: 2)
                    }
                    Setting(name: "Steps", hint: "lorasteps", width: 60) {
                        HStack(spacing: 7) {
                            NumberField(label: "First step", value: Binding(get: { Double(bind(i, \.first, 1).wrappedValue) }, set: { bind(i, \.first, 1).wrappedValue = Int($0) }),
                                        range: 1...Double(studio.recipe.steps), width: 38)
                            Text("to").font(Aqua.font()).foregroundStyle(.black).etched()
                            NumberField(label: "Last step", value: Binding(get: { last(i) }, set: { bind(i, \.last, 0).wrappedValue = Int($0) >= studio.recipe.steps ? 0 : Int($0) }),
                                        range: 1...Double(studio.recipe.steps), width: 38)
                            Text("of \(studio.recipe.steps)").font(Aqua.font()).foregroundStyle(.black).etched()
                        }
                    }
                }
                .padding(.bottom, 4)
            }
            HStack(spacing: 8) {
                Button("Add LoRA…") { studio.chooseLoras() }.buttonStyle(AquaButton())
                    .disabled(studio.recipe.loras.count >= Studio.mostLoras)
                Spacer()
                HintButton("lora")
            }
            if studio.recipe.loras.isEmpty {
                Text("Add-ons trained on a sound or a style. Drop up to three .safetensors files here. They have to be made for the chosen model, or for its Base version.")
                    .font(Aqua.font()).foregroundStyle(Aqua.faint).etched().lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in studio.addLoras(urls); return true }
    }

    private func last(_ i: Int) -> Double {
        let last = bind(i, \.last, 0).wrappedValue
        return Double(last == 0 ? studio.recipe.steps : min(last, studio.recipe.steps))
    }

    /// Survives the moment in which a row is removed.
    private func bind<Value>(_ i: Int, _ key: WritableKeyPath<Lora, Value>, _ gone: Value) -> Binding<Value> {
        Binding(get: { studio.recipe.loras.indices.contains(i) ? studio.recipe.loras[i][keyPath: key] : gone },
                set: { if studio.recipe.loras.indices.contains(i) { studio.recipe.loras[i][keyPath: key] = $0 } })
    }
}
