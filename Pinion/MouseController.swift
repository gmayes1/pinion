import AppKit
import CoreHID
import Observation
import ServiceManagement
import os

@Observable
final class MouseController {
    enum Status: Equatable {
        case searching
        case asleep(String)
        case connected
        case failed(String)
    }

    private(set) var status: Status = .searching
    private(set) var device: Device?
    private(set) var battery: Battery?
    private(set) var dpiRange: DPIRange?
    private(set) var dpi: Int?
    private(set) var smartShift: SmartShift?
    private(set) var wheelInverted: Bool?
    private(set) var thumbwheelInverted: Bool?
    private(set) var smoothScrolling: Bool?
    var scrollSpeed: Double { settings.scrollSpeed ?? SmoothScroller.Tuning.standard.pointsPerDetent }
    private(set) var controls: [Control] = []
    private(set) var settings = MouseSettings()
    private(set) var lastError: String?
    private(set) var canPostEvents = CGPreflightPostEventAccess()
    private var loginItemEnabled = SMAppService.mainApp.status == .enabled
    var launchesAtLogin: Bool {
        get { loginItemEnabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                lastError = error.localizedDescription
            }
            loginItemEnabled = SMAppService.mainApp.status == .enabled
        }
    }

    @ObservationIgnored private let log = Logger(subsystem: "com.maderastudios.pinion", category: "mouse")
    @ObservationIgnored private var receivers: Task<Void, Never>?
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var link: Link?
    @ObservationIgnored private var pressed: Set<UInt16> = []
    @ObservationIgnored private var travel: (dx: Int, dy: Int)?
    @ObservationIgnored private let scroller = SmoothScroller()
    @ObservationIgnored private var wheelMultiplier = 1
    @ObservationIgnored private var wheelDiverted = false
    @ObservationIgnored private var naturalScrolling = true
    @ObservationIgnored private var wakeObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var reconnectTask: Task<Void, Never>?
    @ObservationIgnored private var connecting: (link: Link, task: Task<Void, Never>)?
    @ObservationIgnored private var applying: Task<Void, Never>?

    func start() {
        guard receivers == nil else { return }
        naturalScrolling = Self.systemNaturalScrolling
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reconnectSoon() }
        }
        log.notice("starting")
        receivers = Task { await watchReceivers() }
    }

    var isConnected: Bool { status == .connected }

    private static var systemNaturalScrolling: Bool {
        UserDefaults(suiteName: UserDefaults.globalDomain)?.object(forKey: "com.apple.swipescrolldirection") as? Bool
            ?? true
    }

    var needsEventAccess: Bool {
        !canPostEvents
            && (settings.smoothScrolling == true
                || (Array(settings.buttons.values) + Array((settings.swipes ?? [:]).values)).contains(
                    where: \.needsEventAccess))
    }

    func requestEventAccess() {
        canPostEvents = CGRequestPostEventAccess() || CGPreflightPostEventAccess()
        if !canPostEvents,
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        {
            NSWorkspace.shared.open(url)
        }
    }

    private func run(_ action: ButtonAction?) {
        guard let action else { return }
        do {
            try action.perform()
        } catch {
            fail(action)
        }
    }

    private func fail(_ action: ButtonAction) {
        canPostEvents = false
        lastError =
            "\(action.title) needs permission to send keystrokes. Turn on Pinion in System Settings › Privacy & Security › Accessibility."
        log.error("\(action.rawValue, privacy: .public) skipped: no permission to post events")
    }

    func refresh() {
        canPostEvents = CGPreflightPostEventAccess()
        naturalScrolling = Self.systemNaturalScrolling
        loginItemEnabled = SMAppService.mainApp.status == .enabled
        guard let device, isConnected else { return }
        enqueue { await self.readState(from: device) }
    }

    func setDPI(_ value: Int) {
        let value = dpiRange?.nearest(to: value) ?? value
        dpi = value
        update { $0.dpi = value }
    }

    func setSmartShift(enabled: Bool? = nil, threshold: Int? = nil) {
        let current =
            settings.smartShift
            ?? .init(enabled: smartShift?.enabled ?? true, threshold: Int(smartShift?.threshold ?? 10))
        let wanted = MouseSettings.SmartShiftSetting(
            enabled: enabled ?? current.enabled, threshold: threshold ?? current.threshold)
        if smartShift != nil { smartShift = SmartShift(wanted) }
        update { $0.smartShift = wanted }
    }

    func setWheelInverted(_ value: Bool) {
        if wheelInverted != nil { wheelInverted = value }
        update { $0.wheelInverted = value }
    }

    func setThumbwheelInverted(_ value: Bool) {
        if thumbwheelInverted != nil { thumbwheelInverted = value }
        update { $0.thumbwheelInverted = value }
    }

    func setSmoothScrolling(_ value: Bool) {
        if smoothScrolling != nil { smoothScrolling = value }
        update { $0.smoothScrolling = value }
        if value, !canPostEvents { requestEventAccess() }
    }

    func setScrollSpeed(_ value: Double) { update { $0.scrollSpeed = value } }

    var isSmartShiftOn: Bool {
        get { smartShift?.enabled ?? false }
        set { setSmartShift(enabled: newValue) }
    }

    var isSmoothScrollingOn: Bool {
        get { smoothScrolling ?? false }
        set { setSmoothScrolling(newValue) }
    }

    var isWheelInverted: Bool {
        get { wheelInverted ?? false }
        set { setWheelInverted(newValue) }
    }

    var isThumbwheelInverted: Bool {
        get { thumbwheelInverted ?? false }
        set { setThumbwheelInverted(newValue) }
    }

    subscript(actionFor control: Control) -> ButtonAction {
        get { action(for: control) }
        set { setAction(newValue, for: control) }
    }

    subscript(swipeActionFor direction: SwipeDirection) -> ButtonAction {
        get { swipeAction(direction) }
        set { setSwipeAction(newValue, for: direction) }
    }

    func action(for control: Control) -> ButtonAction { settings.buttons[control.id] ?? .system }

    func setAction(_ action: ButtonAction, for control: Control) {
        update { $0.buttons[control.id] = action == .system ? nil : action }
        if action.needsEventAccess, !canPostEvents { requestEventAccess() }
    }

    func swipeAction(_ direction: SwipeDirection) -> ButtonAction { settings.swipes?[direction] ?? .system }

    func setSwipeAction(_ action: ButtonAction, for direction: SwipeDirection) {
        update {
            var swipes = $0.swipes ?? [:]
            swipes[direction] = action == .system ? nil : action
            $0.swipes = swipes.isEmpty ? nil : swipes
        }
        if action.needsEventAccess, !canPostEvents { requestEventAccess() }
    }

    private func update(_ change: (inout MouseSettings) -> Void) {
        let previous = settings
        change(&settings)
        guard let device else { return }
        settings.save(for: device.name)
        let settings = settings
        enqueue { await self.apply(settings, to: device, previous: previous) }
    }

    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let prior = applying
        applying = Task {
            await prior?.value
            await work()
        }
    }

    private func connectIfIdle(over link: Link, after delay: Duration = .zero) {
        if let connecting, connecting.link === link { return }
        connecting?.task.cancel()
        let task = Task {
            if delay > .zero { try? await Task.sleep(for: delay) }
            if !Task.isCancelled, device == nil, self.link === link { await connect(over: link) }
            if connecting?.link === link { connecting = nil }
        }
        connecting = (link, task)
    }

    private func watchReceivers() async {
        let manager = HIDDeviceManager()
        let criteria = HIDDeviceManager.DeviceMatchingCriteria(
            primaryUsage: HIDUsage(page: 0xFF00, usage: nil), vendorID: 0x046D)
        do {
            for try await note in await manager.monitorNotifications(matchingCriteria: [criteria]) {
                switch note {
                case .deviceMatched(let reference):
                    log.notice("receiver matched")
                    guard link == nil else {
                        log.notice("receiver matched while another is open, ignoring it")
                        continue
                    }
                    guard let client = HIDDeviceClient(deviceReference: reference) else {
                        log.error("receiver matched but could not be opened")
                        continue
                    }
                    let link = Link(client: client)
                    self.link = link
                    await link.open()
                    listen(to: link)
                    await link.enableConnectionNotifications()
                    connectIfIdle(over: link)
                case .deviceRemoved(let reference):
                    guard let link, link.client.deviceReference == reference else { continue }
                    log.notice("receiver removed")
                    await link.close()
                    disconnect()
                @unknown default:
                    break
                }
            }
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    private func disconnect() {
        link = nil
        device = nil
        status = .searching
        connecting?.task.cancel()
        connecting = nil
        reconnectTask?.cancel()
        battery = nil
        dpiRange = nil
        dpi = nil
        smartShift = nil
        wheelInverted = nil
        thumbwheelInverted = nil
        smoothScrolling = nil
        wheelDiverted = false
        controls = []
        pressed = []
        travel = nil
        scroller.stop()
    }

    private func connect(over link: Link) async {
        log.notice("looking for a mouse on the receiver")
        for index: UInt8 in 1...6 {
            guard !Task.isCancelled, self.link === link else { return }
            do {
                let candidate = try await Device.connect(link: link, index: index)
                guard !Task.isCancelled, self.link === link else { return }
                guard candidate.kind == .mouse || candidate.kind == .trackball else { continue }
                device = candidate
                settings = MouseSettings.load(for: candidate.name)
                status = .connected
                log.notice("connected \(candidate.name, privacy: .public) on slot \(index)")
                await configure(candidate)
                return
            } catch let error as DeviceError where error.isOffline {
                continue
            } catch {
                log.error("slot \(index): \(String(describing: error), privacy: .public)")
            }
        }
        if let device { status = .asleep(device.name) } else { status = .searching }
    }

    private func configure(_ device: Device) async {
        if device.supports(.reprogControls) {
            controls = (try? await device.controls())?.filter(\.isCustomisable) ?? []
        }
        if device.supports(.adjustableDPI) { dpiRange = try? await device.dpiRange() }
        let settings = settings
        enqueue { await self.apply(settings, to: device, previous: nil) }
        await applying?.value
    }

    private func apply(_ settings: MouseSettings, to device: Device, previous: MouseSettings?) async {
        do {
            if let dpi = settings.dpi, device.supports(.adjustableDPI) {
                try await device.setDPI(dpi)
            }
            if let shift = settings.smartShift, device.supports(.smartShift) {
                try await device.setSmartShift(SmartShift(shift))
            }
            if device.supports(.hiResWheel), settings.wheelInverted != nil || settings.smoothScrolling != nil {
                let smooth = settings.smoothScrolling ?? false
                var mode = try await device.wheelMode()
                let original = mode
                mode.diverted = smooth
                mode.highResolution = smooth
                mode.inverted = smooth ? false : (settings.wheelInverted ?? mode.inverted)
                if mode != original { try await device.setWheelMode(mode) }
                wheelDiverted = mode.diverted
                wheelMultiplier = try await device.wheelCapability().multiplier
                scroller.detentUnits = Double(wheelMultiplier)
                if !smooth { scroller.stop() }
            }
            scroller.tuning.pointsPerDetent = settings.scrollSpeed ?? SmoothScroller.Tuning.standard.pointsPerDetent
            if let inverted = settings.thumbwheelInverted, device.supports(.thumbwheel) {
                try await device.setThumbwheelInverted(inverted)
            }
            if device.supports(.reprogControls) {
                for control in controls {
                    let wanted = settings.reporting(for: control.id)
                    let before = previous?.reporting(for: control.id)
                    let isDefault = !wanted.diverted && !wanted.rawMotion
                    if before != wanted, !(before == nil && isDefault) {
                        try await device.setReporting(
                            control.id, diverted: wanted.diverted, rawMotion: wanted.rawMotion)
                    }
                }
                if controls.contains(where: { $0.id == Control.gestureButton }) {
                    let actual = try await device.reporting(Control.gestureButton)
                    log.notice("gesture button diverted=\(actual.diverted) rawMotion=\(actual.rawMotion)")
                }
            }
            lastError = nil
        } catch {
            lastError = String(describing: error)
            log.error("apply: \(String(describing: error), privacy: .public)")
        }
        await readState(from: device)
    }

    private func readState(from device: Device) async {
        if device.supports(.unifiedBattery) { battery = try? await device.battery() }
        if device.supports(.adjustableDPI) { dpi = try? await device.dpi() }
        if device.supports(.smartShift) { smartShift = try? await device.smartShift() }
        if device.supports(.hiResWheel), (try? await device.wheelCapability())?.canInvert == true,
            let mode = try? await device.wheelMode()
        {
            wheelInverted = mode.diverted ? (settings.wheelInverted ?? false) : mode.inverted
            smoothScrolling = mode.diverted
            wheelDiverted = mode.diverted
        }
        if device.supports(.thumbwheel) { thumbwheelInverted = try? await device.thumbwheelInverted() }
        log.notice(
            "state battery=\(self.battery?.percent ?? -1) dpi=\(self.dpi ?? -1) range=\(self.dpiRange?.minimum ?? -1)-\(self.dpiRange?.maximum ?? -1) smartShift=\(String(describing: self.smartShift), privacy: .public) wheelInverted=\(String(describing: self.wheelInverted), privacy: .public) thumbInverted=\(String(describing: self.thumbwheelInverted), privacy: .public) controls=\(self.controls.map(\.name).joined(separator: ","), privacy: .public)"
        )
    }

    private func listen(to link: Link) {
        listener?.cancel()
        listener = Task {
            for await message in link.notifications {
                handle(message)
            }
            if self.link === link { disconnect() }
        }
    }

    private func handle(_ message: Message) {
        guard let device else {
            if message.subID == 0x41, message.payload[0] & 0x40 == 0, let link {
                log.notice("a device linked to the receiver on slot \(message.device)")
                connectIfIdle(over: link, after: .milliseconds(600))
            }
            return
        }
        guard message.device == device.index else { return }
        if message.subID == 0x41 {
            if message.payload[0] & 0x40 != 0 {
                status = .asleep(device.name)
                pressed = []
                scroller.stop()
            } else {
                reconnectSoon()
            }
            return
        }
        switch device.feature(of: message) {
        case .unifiedBattery where message.function == 0:
            battery = Battery(message) ?? battery
        case .wirelessStatus where message.function == 0 && message[0] == 1:
            reconnectSoon()
        case .reprogControls where message.function == 0:
            let now = Device.pressedControls(message)
            let swipes = settings.reporting(for: Control.gestureButton).rawMotion
            for control in now.subtracting(pressed) {
                if control == Control.gestureButton, swipes {
                    travel = (0, 0)
                } else {
                    run(settings.buttons[control])
                }
            }
            if pressed.contains(Control.gestureButton), !now.contains(Control.gestureButton), let travel {
                self.travel = nil
                let threshold = max(40, (dpi ?? 1000) / 12)
                if let direction = SwipeDirection.resolve(dx: travel.dx, dy: travel.dy, threshold: threshold) {
                    log.notice("swipe \(direction.rawValue, privacy: .public) dx=\(travel.dx) dy=\(travel.dy)")
                    run(settings.swipes?[direction])
                } else {
                    run(settings.buttons[Control.gestureButton])
                }
            }
            pressed = now
        case .hiResWheel where message.function == 0:
            guard wheelDiverted else { break }
            guard canPostEvents || CGPreflightPostEventAccess() else {
                lastError =
                    "Smooth scrolling needs permission to send scroll events. Turn on Pinion in System Settings › Privacy & Security › Accessibility."
                break
            }
            let movement = Device.wheelMovement(message)
            let units = movement.highResolution ? movement.units : movement.units * wheelMultiplier
            let direction = (naturalScrolling ? -1 : 1) * ((settings.wheelInverted ?? false) ? -1 : 1)
            scroller.wheel(units * direction)
        case .reprogControls where message.function == 1:
            guard let current = travel else { break }
            let motion = Device.rawMotion(message)
            travel = (current.dx + motion.dx, current.dy + motion.dy)
        default:
            break
        }
    }

    private func reconnectSoon() {
        reconnectTask?.cancel()
        reconnectTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let device else { return }
            status = .connected
            enqueue { await self.apply(self.settings, to: device, previous: nil) }
        }
    }
}
