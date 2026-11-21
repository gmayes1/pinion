import SwiftUI

@main
struct PinionApp: App {
    @State private var mouse = MouseController()

    var body: some Scene {
        MenuBarExtra {
            MousePanel(mouse: mouse)
        } label: {
            Group {
                if let battery = mouse.battery, mouse.isConnected {
                    Text("\(Image(systemName: "computermouse.fill")) \(battery.percent)%")
                } else {
                    Image(systemName: "computermouse")
                }
            }
            .task { mouse.start() }
        }
        .menuBarExtraStyle(.window)
    }
}
