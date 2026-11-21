import CoreHID
import Foundation
import os

nonisolated enum LinkError: Error, Sendable {
    case timeout
    case closed
}

actor Link {
    private struct Pending {
        var request: Message
        var continuation: CheckedContinuation<Message, any Error>
    }

    private static let log = Logger(subsystem: "com.maderastudios.pinion", category: "link")
    private static let reports = HIDReportID(rawValue: ReportID.short.rawValue)!...HIDReportID(rawValue: ReportID.long.rawValue)!

    let client: HIDDeviceClient
    nonisolated let notifications: AsyncStream<Message>
    private let notificationSink: AsyncStream<Message>.Continuation
    private var pending: [UUID: Pending] = [:]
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
                for try await note in await client.monitorNotifications(reportIDsToMonitor: [Self.reports], elementsToMonitor: []) {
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

    func close() {
        guard !isClosed else { return }
        isClosed = true
        reader?.cancel()
        for (_, waiter) in pending { waiter.continuation.resume(throwing: LinkError.closed) }
        pending.removeAll()
        notificationSink.finish()
    }

    func send(_ request: Message, timeout: Duration = .seconds(2)) async throws -> Message {
        guard !isClosed else { throw LinkError.closed }
        let id = UUID()
        let reply = try await withCheckedThrowingContinuation { continuation in
            pending[id] = Pending(request: request, continuation: continuation)
            Task {
                do {
                    try await client.dispatchSetReportRequest(type: .output, id: HIDReportID(rawValue: ReportID.long.rawValue), data: request.encoded(), timeout: timeout)
                } catch {
                    self.fail(id, with: error)
                    return
                }
                try? await Task.sleep(for: timeout)
                self.fail(id, with: LinkError.timeout)
            }
        }
        if let error = reply.error { throw error }
        return reply
    }

    private func fail(_ id: UUID, with error: any Error) {
        pending.removeValue(forKey: id)?.continuation.resume(throwing: error)
    }

    private func receive(_ message: Message) {
        if message.isNotification {
            notificationSink.yield(message)
        } else if let (id, _) = pending.first(where: { message.answers($0.value.request) }) {
            pending.removeValue(forKey: id)?.continuation.resume(returning: message)
        }
    }
}
