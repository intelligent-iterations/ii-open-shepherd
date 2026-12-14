import BackgroundTasks
import Flutter
import UIKit

/// A single, user-requested batch of SSH checks. This bridge sees only
/// progress counts. SSH and notification delivery stay on the existing session.
final class CompletionWatch {
    private let identifier = (Bundle.main.bundleIdentifier ?? "") + ".watch.completions"
    private var channel: FlutterMethodChannel?
    private var registered = false
    private var token: Int?
    private var pending: FlutterResult?
    private var running: BGTask?
    private var timeout: Timer?
    private var limit: Int64 = 0

    func register() {
        guard #available(iOS 26.0, *) else { return }
        registered = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: identifier, using: .main
        ) { [weak self] task in
            guard let self, let id = self.token, let reply = self.pending,
                  let job = task as? BGContinuedProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self.pending = nil
            self.running = job
            job.expirationHandler = { [weak self] in
                DispatchQueue.main.async { self?.expire(id) }
            }
            job.progress.totalUnitCount = self.limit
            job.progress.completedUnitCount = 0
            self.timeout?.invalidate()
            self.timeout = Timer.scheduledTimer(withTimeInterval: 900, repeats: false) {
                [weak self] _ in self?.expire(id)
            }
            reply(true)
        }
    }

    func bind(_ messenger: FlutterBinaryMessenger) {
        let bridge = FlutterMethodChannel(name: "relay/completionWatch", binaryMessenger: messenger)
        channel = bridge
        bridge.setMethodCallHandler { [weak self] call, reply in
            guard let self, #available(iOS 26.0, *), self.registered else {
                reply(false)
                return
            }
            if call.method == "available" { reply(true); return }
            guard let args = call.arguments as? [String: Int], let id = args["id"] else {
                reply(false)
                return
            }
            switch call.method {
            case "begin":
                guard self.token == nil, UIApplication.shared.applicationState == .active,
                      let count = args["checks"], (1...90).contains(count) else {
                    reply(false)
                    return
                }
                self.token = id
                self.limit = Int64(count)
                self.pending = reply
                self.timeout = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) {
                    [weak self] _ in self?.expire(id)
                }
                let request = BGContinuedProcessingTaskRequest(
                    identifier: self.identifier, title: "Watching for the next completion",
                    subtitle: "Checking over SSH for up to 15 minutes"
                )
                request.strategy = .fail
                do { try BGTaskScheduler.shared.submit(request) }
                catch { self.finish(success: false) }
            case "checked":
                guard self.token == id, let job = self.running as? BGContinuedProcessingTask,
                      let checks = args["checks"], checks > 0 && checks <= self.limit else {
                    reply(false)
                    return
                }
                job.progress.completedUnitCount = Int64(checks)
                reply(true)
            case "finish":
                guard self.token == id else { reply(false); return }
                self.finish(success: args["success"] == 1)
                reply(true)
            default: reply(FlutterMethodNotImplemented)
            }
        }
    }

    private func expire(_ id: Int) {
        guard id == token else { return }
        finish(success: false)
        channel?.invokeMethod("expired", arguments: id)
    }

    private func finish(success: Bool) {
        timeout?.invalidate()
        timeout = nil
        let reply = pending
        pending = nil
        token = nil
        let job = running
        running = nil
        if let job {
            job.expirationHandler = nil
            job.setTaskCompleted(success: success)
        } else if reply != nil {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
        }
        reply?(false)
    }
}
