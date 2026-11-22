import SwiftUI

struct MousePanel: View {
    let mouse: MouseController

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 6)
            if mouse.isConnected {
                Form {
                    pointer
                    scrolling
                    buttons
                }
                .formStyle(.grouped)
                .scrollDisabled(true)
            }
            footer
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { mouse.refresh() }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if let battery = mouse.battery, mouse.isConnected {
                Label("\(battery.percent)%", systemImage: batterySymbol(battery))
                    .labelStyle(.titleAndIcon)
                    .monospacedDigit()
                    .foregroundStyle(battery.percent <= 10 ? .red : .primary)
            }
        }
    }

    private var title: String {
        switch mouse.status {
        case .connected: mouse.device?.name ?? "Mouse"
        case .asleep(let name): name
        case .searching: "Looking for a Logitech receiver"
        case .failed: "Can't reach the receiver"
        }
    }

    private var subtitle: String {
        switch mouse.status {
        case .connected:
            switch mouse.battery?.charging {
            case .charging, .chargingSlowly: "Charging"
            case .full: "Charged"
            default: "Connected"
            }
        case .asleep: "Asleep. Move the mouse to wake it."
        case .searching: "Plug in the receiver."
        case .failed(let reason): reason
        }
    }

    private func batterySymbol(_ battery: Battery) -> String {
        if battery.charging == .charging || battery.charging == .chargingSlowly { return "battery.100percent.bolt" }
        return switch battery.percent {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }

    @ViewBuilder
    private var pointer: some View {
        if let range = mouse.dpiRange, let dpi = mouse.dpi, range.values.count > 1 {
            Section("Pointer") {
                DPISlider(range: range, dpi: dpi) { mouse.setDPI($0) }
            }
        }
    }

    @ViewBuilder
    private var scrolling: some View {
        Section("Scrolling") {
            if let shift = mouse.smartShift {
                Toggle("SmartShift", isOn: Binding(get: { shift.enabled }, set: { mouse.setSmartShift(enabled: $0) }))
                if shift.enabled {
                    ThresholdSlider(threshold: Int(shift.threshold)) { mouse.setSmartShift(threshold: $0) }
                }
            }
            if let smooth = mouse.smoothScrolling {
                Toggle("Smooth scrolling", isOn: Binding(get: { smooth }, set: { mouse.setSmoothScrolling($0) }))
                if smooth {
                    ScrollSpeedSlider(speed: mouse.scrollSpeed) { mouse.setScrollSpeed($0) }
                }
            }
            if let inverted = mouse.wheelInverted {
                Toggle("Reverse scroll wheel", isOn: Binding(get: { inverted }, set: { mouse.setWheelInverted($0) }))
            }
            if let inverted = mouse.thumbwheelInverted {
                Toggle("Reverse thumb wheel", isOn: Binding(get: { inverted }, set: { mouse.setThumbwheelInverted($0) }))
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        if !mouse.controls.isEmpty {
            Section("Buttons") {
                ForEach(mouse.controls) { control in
                    Picker(control.id == Control.gestureButton ? "Gesture button: tap" : control.name, selection: Binding(get: { mouse.action(for: control) }, set: { mouse.setAction($0, for: control) })) {
                        ForEach(ButtonAction.allCases) { Text($0.title).tag($0) }
                    }
                    if control.id == Control.gestureButton {
                        ForEach(SwipeDirection.allCases) { direction in
                            Picker("Hold and swipe \(direction.rawValue)", selection: Binding(get: { mouse.swipeAction(direction) }, set: { mouse.setSwipeAction($0, for: direction) })) {
                                Text("Nothing").tag(ButtonAction.system)
                                ForEach(ButtonAction.allCases.filter { $0 != .system }) { Text($0.title).tag($0) }
                            }
                        }
                    }
                }

            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if mouse.isConnected, mouse.needsEventAccess {
                Button("Allow Pinion to send scrolling and shortcuts…") { mouse.requestEventAccess() }
            }
            if let error = mouse.lastError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            Toggle(isOn: Binding(get: { PointerFinder.shared.showsOnClick }, set: { PointerFinder.shared.showsOnClick = $0 })) {
                Text("Show clicks")
                Text("Birds circle the pointer on every click. Handy when presenting.")
            }
            .toggleStyle(.switch)
            HStack {
                Toggle("Open at login", isOn: Binding(get: { mouse.launchesAtLogin }, set: { mouse.launchesAtLogin = $0 }))
                    .toggleStyle(.checkbox)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
    }
}

private struct DPISlider: View {
    let range: DPIRange
    let dpi: Int
    let commit: (Int) -> Void
    @State private var position: Double?

    var body: some View {
        let index = position ?? Double(range.values.firstIndex(of: range.nearest(to: dpi)) ?? 0)
        LabeledContent("Speed") {
            HStack {
                Slider(value: Binding(get: { index }, set: { position = $0.rounded() }), in: 0...Double(range.values.count - 1)) { editing in
                    if !editing, let position {
                        commit(range.values[Int(position.rounded())])
                        self.position = nil
                    }
                }
                Text("\(range.values[Int(index.rounded())]) DPI")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 76, alignment: .trailing)
            }
        }
    }
}

private struct ThresholdSlider: View {
    let threshold: Int
    let commit: (Int) -> Void
    @State private var value: Double?

    var body: some View {
        LabeledContent("Free-spin threshold") {
            HStack {
                Slider(value: Binding(get: { value ?? Double(threshold) }, set: { value = $0.rounded() }), in: 1...50) { editing in
                    if !editing, let value {
                        commit(Int(value))
                        self.value = nil
                    }
                }
                Text("\(Int(value ?? Double(threshold)))")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 28, alignment: .trailing)
            }
        }
    }
}

private struct ScrollSpeedSlider: View {
    let speed: Double
    let commit: (Double) -> Void
    @State private var value: Double?

    var body: some View {
        LabeledContent("Scroll distance") {
            HStack(spacing: 6) {
                Image(systemName: "tortoise").foregroundStyle(.secondary)
                Slider(value: Binding(get: { value ?? speed }, set: { value = $0 }), in: 16...160) { editing in
                    if !editing, let value {
                        commit(value.rounded())
                        self.value = nil
                    }
                }
                Image(systemName: "hare").foregroundStyle(.secondary)
            }
        }
    }
}
