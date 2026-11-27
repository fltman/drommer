import DrommerCore
import Foundation

/// Long work an agent starts and follows (SIBLINGS §2, as Jämmer's): `202 {"job"}`, then `GET /api/v1/jobs/{id}`
/// until it ends, `DELETE` to stop it. A JSON result comes with the FIRST read that says `done`; a file result (a PDF)
/// is fetched once from `GET /api/v1/jobs/{id}/result`. After that the result is gone (`"result": {"gone": true,
/// "why": "fetched"}`), and an unread one expires 10 minutes after the job ends. A paid job stopped after its request
/// left says `mayHaveBeenCharged`.
@MainActor
public final class JobBoard {
    public enum Status: String, Sendable { case queued, running, done, failed, canceled }

    public enum Result: @unchecked Sendable {
        /// Given with the first read that says done.
        case json([String: Any])
        /// Fetched from `/result`.
        case file(Data, contentType: String, name: String)
    }

    /// What the work can tell the board while it runs.
    @MainActor
    public final class Handle {
        weak var board: JobBoard?
        let id: String
        init(board: JobBoard, id: String) { self.board = board; self.id = id }
        /// 0…1.
        public func progress(_ p: Double) { board?.jobs[id]?.progress = min(1, max(0, p)) }
        /// The paid request has left: stopping now may still be charged.
        public func requestLeft() { board?.jobs[id]?.requestLeft = true }
        public var isCanceled: Bool { board?.jobs[id]?.status == .canceled || Task.isCancelled }
    }

    struct Job {
        var id: String
        var kind: String
        var label: String
        var paid: Bool
        var status: Status = .running
        var progress: Double = 0
        var error: (code: String, message: String)?
        var result: Result?
        var gone: String?
        var requestLeft = false
        var ended: Date?
        var task: Task<Void, Never>?
    }

    var jobs: [String: Job] = [:]
    private var order: [String] = []
    /// How long an unread result is kept after the job ends.
    public var keep: TimeInterval = 600
    /// Called whenever a job starts, moves or ends (the window's job line follows it).
    public var changed: (() -> Void)?
    var now: () -> Date = Date.init

    public init() {}

    /// Starts `work` as a job; its id. `label` is what the window says while it runs.
    @discardableResult
    public func start(kind: String, label: String, paid: Bool = false,
                      _ work: @escaping @MainActor (Handle) async throws(EditError) -> Result) -> String {
        let id = "job-" + UUID().uuidString.prefix(8).lowercased()
        jobs[id] = Job(id: id, kind: kind, label: label, paid: paid)
        order.append(id)
        let handle = Handle(board: self, id: id)
        jobs[id]?.task = Task { @MainActor [weak self] in
            do throws(EditError) {
                let r = try await work(handle)
                self?.finish(id, .done, result: r)
            } catch {
                self?.finish(id, .failed, error: (error.code, error.message))
            }
        }
        changed?()
        return id
    }

    private func finish(_ id: String, _ status: Status, result: Result? = nil, error: (String, String)? = nil) {
        guard var j = jobs[id], j.status == .running || j.status == .queued else { return }   // canceled stays canceled
        j.status = status
        j.result = result
        j.error = error
        j.progress = status == .done ? 1 : j.progress
        j.ended = now()
        j.task = nil
        jobs[id] = j
        changed?()
    }

    /// Stops a running job; false when there is no such job or it had already ended.
    @discardableResult
    public func cancel(_ id: String) -> Bool {
        guard var j = jobs[id], j.status == .running || j.status == .queued else { return false }
        j.task?.cancel()
        j.task = nil
        j.status = .canceled
        j.ended = now()
        jobs[id] = j
        changed?()
        return true
    }

    /// The running jobs, oldest first (status, and the window's job line).
    public var running: [(id: String, kind: String, label: String, progress: Double)] {
        order.compactMap { jobs[$0] }.filter { $0.status == .running || $0.status == .queued }.map { ($0.id, $0.kind, $0.label, $0.progress) }
    }

    func expire() {
        let t = now()
        for (id, j) in jobs {
            if let ended = j.ended, j.result != nil, t.timeIntervalSince(ended) > keep {
                jobs[id]?.result = nil
                jobs[id]?.gone = "expired"
            }
            if let ended = j.ended, t.timeIntervalSince(ended) > 3600 { jobs[id] = nil; order.removeAll { $0 == id } }
        }
    }

    /// The job as JSON; a JSON result goes with the first read that says done, and is then gone.
    public func read(_ id: String) -> [String: Any]? {
        expire()
        guard var j = jobs[id] else { return nil }
        var d: [String: Any] = ["id": j.id, "kind": j.kind, "status": j.status.rawValue, "progress": j.progress]
        // `reason` as in a refusal (the same words: busy, model_missing, not_found…), so an agent reads error.reason the
        // same way whether a call was refused up front or its job failed; `code` stays as it was.
        if let e = j.error { d["error"] = ["code": e.code, "reason": e.code, "message": e.message] }
        if j.status == .canceled, j.paid { d["mayHaveBeenCharged"] = j.requestLeft }
        switch j.result {
        case .json(let obj)?:
            d["result"] = obj
            j.result = nil
            j.gone = "fetched"
        case .file(let data, let type, let name)?:
            d["result"] = ["file": "/api/v1/jobs/\(j.id)/result", "contentType": type, "name": name, "bytes": data.count]
        case nil:
            if let why = j.gone { d["result"] = ["gone": true, "why": why] }
        }
        jobs[id] = j
        return d
    }

    /// A file result, once; then it is gone. nil when there is none (not done, not a file, or already fetched).
    public func takeFile(_ id: String) -> (data: Data, contentType: String, name: String)? {
        expire()
        guard case .file(let data, let type, let name)? = jobs[id]?.result else { return nil }
        jobs[id]?.result = nil
        jobs[id]?.gone = "fetched"
        return (data, type, name)
    }

    public func exists(_ id: String) -> Bool { jobs[id] != nil }
}
