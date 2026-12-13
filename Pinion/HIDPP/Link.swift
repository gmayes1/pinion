import CoreHID
import Foundation
import os

nonisolated enum LinkError: Error, Sendable {
    case timeout
    case closed
}

actor Link {
    private struct Pending {
        var id: UUID
        var request: Message
        var continuation: CheckedContinuation<Message, any Error>
        var write: Task<Void, Never>
        var timer: Task<Void, Never>
    }

    private static let log = Logger(subsystem: "com.maderastudios.pinion", category: "link")
    private static let reports =
        HIDReportID(rawValue: ReportID.short.rawValue)!...HIDReportID(rawValue: ReportID.long.rawValue)!

    let client: HIDDeviceClient
    nonisolated let notifications: AsyncStream<Message>
    private let notificationSink: AsyncStream<Message>.Continuation
    private var pending: [Pending] = []
    private var reader: Task<Void, Never>?
    private var isClosed = false

    init(client: HIDDeviceClient) {
        self.client = client
        (notifications, notificationSink) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(64))
    }

    func open() {
        guard reader == nil else { return }
        reader = Task { [client] in
            do {
                for try await note in await client.monitorNotifications(
                    reportIDsToMonitor: [Self.reports], elementsToMonitor: [])
                {
                    switch note {
                    case .inputReport(_, let data, _):
                        if let message = Message(report: data) { self.receive(message) }
                    case .deviceRemoved:
                        self.close()
                        return
                    default:
                        break
                    }
                }
            } catch {
                Self.log.error("monitor ended: \(error.localizedDescription, privacy: .public)")
            }
            self.close()
        }
    }

    func enableConnectionNotifications() async {
        let request = Message(device: 0xFF, subID: 0x80, address: 0x00, payload: [0x00, 0x09, 0x00])
        do {
            try await client.dispatchSetReportRequest(
                type: .output, id: HIDReportID(rawValue: ReportID.short.rawValue), data: request.encoded(as: .short),
                timeout: .seconds(2))
        } catch {
            Self.log.error("could not enable receiver notifications: \(error.localizedDescription, privacy: .public)")
        }
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        reader?.cancel()
        let waiters = pending
        pending.removeAll()
        for waiter in waiters {
            waiter.write.cancel()
            waiter.timer.cancel()
            waiter.continuation.resume(throwing: LinkError.closed)
        }
        notificationSink.finish()
    }

    func send(_ request: Message, timeout: Duration = .seconds(2)) async throws -> Message {
        guard !isClosed else { throw LinkError.closed }
        let id = UUID()
        let reply = try await withCheckedThrowingContinuation { continuation in
            let write = Task {
                do {
                    try await client.dispatchSetReportRequest(
                        type: .output, id: HIDReportID(rawValue: ReportID.long.rawValue), data: request.encoded(),
                        timeout: timeout)
                } catch {
                    self.fail(id, with: error)
                }
            }
            let timer = Task {
                do { try await Task.sleep(for: timeout * 2) } catch { return }
                Self.log.error("no reply to \(request.description, privacy: .public)")
                self.fail(id, with: LinkError.timeout)
            }
            pending.append(Pending(id: id, request: request, continuation: continuation, write: write, timer: timer))
        }
        if let error = reply.error { throw error }
        return reply
    }

    private func take(at index: Int) -> Pending {
        let waiter = pending.remove(at: index)
        waiter.write.cancel()
        waiter.timer.cancel()
        return waiter
    }

    private func fail(_ id: UUID, with error: any Error) {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        take(at: index).continuation.resume(throwing: error)
    }

    private func receive(_ message: Message) {
        if message.isNotification {
            notificationSink.yield(message)
        } else if let index = pending.firstIndex(where: { message.answers($0.request) }) {
            take(at: index).continuation.resume(returning: message)
        }
    }
}
