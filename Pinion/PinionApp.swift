import SwiftUI

@main
struct PinionApp: App {
    @State private var mouse = MouseController()

    var body: some Scene {
        MenuBarExtra {
            MousePanel(mouse: mouse)
        } label: {
            let battery = mouse.isConnected ? mouse.battery : nil
            let charging = battery?.charging == .charging || battery?.charging == .chargingSlowly
            Image(nsImage: MenuBarIcon.image(
                level: battery.map { Double($0.percent) / 100 },
                charging: charging,
                label: battery.flatMap { $0.percent <= 20 && !charging ? "\($0.percent)%" : nil }
            ))
            .accessibilityLabel(battery.map { "Mouse battery \($0.percent)%" } ?? "Pinion")
            .task {
                mouse.start()
                _ = PointerFinder.shared
            }
        }
        .menuBarExtraStyle(.window)
    }
}
