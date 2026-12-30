import Foundation
import OSLog

extension METAR {
  enum Client { case app, widget }

  struct Schedule: Codable {
    let checked, next: Double
    var failed = false
    // Optional for forecasts saved before foreground retries were introduced.
    var quickRetryAt: Double?
    static let retryDelay = 5.0

    static let mergeWindow = 60.0

    static func after(_ batch: Batch?, previous: Self?, at now: Double) -> Self {
      if let batch {
        guard batch.emptyResponse else { return batch.schedule }
        // An empty regional response must not erase a known upcoming release.
        let next = previous.flatMap { $0.next > now ? $0.next : nil } ?? batch.schedule.next
        let retry = previous?.quickRetryAt == nil ? now + retryDelay : nil
        return Self(checked: batch.schedule.checked, next: next, quickRetryAt: retry)
      }

      // Only a foreground client gets the extra attempt before normal backoff.
      if let previous, previous.failed {
        let quick = previous.quickRetryAt != nil && now < previous.next
        let delay = quick ? 120.0 : 900.0
        METAR.log.error("Repeated failure, retry in \(Int(delay)) seconds")
        return Self(checked: now, next: now + delay, failed: true)
      }
      return Self(checked: now, next: now + 120, failed: true, quickRetryAt: now + retryDelay)
    }

    // Keep the learned release time in the shared cache. Only the foreground
    // app polls between releases, and a nearby release wins over an early poll.
    func deadline(for client: Client, at now: Double) -> Double {
      guard client == .app else { return next }
      if let quickRetryAt { return min(quickRetryAt, next) }
      if failed { return next }
      // On resume, an overdue check can also coincide with an imminent release.
      let poll = max(now, checked + 5 * 60)
      return next <= poll + Self.mergeWindow ? next : poll
    }

    // Two views can poll the same region a few seconds apart. A request
    // started before a scheduled release cannot satisfy that release.
    func canReuseRequest(started: Double, at now: Double) -> Bool {
      guard started > checked, (0...Self.mergeWindow).contains(now - started) else { return false }
      return now < next || started >= next
    }
  }

  struct Batch {
    let observations: [METAR]
    let schedule: Schedule
    var emptyResponse = false
  }

  /// Learn each airport's routine UTC reporting phase and delivery lag from the
  /// history in one regional response. SPECI reports never shift the schedule.
  struct History {
    private var stations: [String: [Double: Double]] = [:]
    private let fractional: ISO8601DateFormatter = {
      let formatter = ISO8601DateFormatter()
      formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      return formatter
    }()
    private let whole = ISO8601DateFormatter()

    mutating func record(station: String, time: Double, receipt: String?) {
      let received = receipt.flatMap { fractional.date(from: $0) ?? whole.date(from: $0) }
      let delay = (received?.timeIntervalSince1970 ?? time - 1) - time
      // An amended report for the same observation must not inflate the lag.
      if let old = stations[station]?[time], old >= 0, delay < 0 || old <= delay { return }
      stations[station, default: [:]][time] = delay
    }

    private func publication(_ reports: [Double: Double], now: Double) -> Double? {
      let times = reports.keys.sorted()
      guard let last = times.last, now - last < 4500 else { return nil }
      // Round small variations in the observation minute. A missing report
      // produces a longer gap, so prefer the most frequent interval.
      let gaps = zip(times, times.dropFirst()).map { (a, b) in
        ((b - a) / 300).rounded() * 300
      }.filter { (600...3600).contains($0) }
      let counts = Dictionary(grouping: gaps, by: { $0 }).mapValues(\.count)
      guard let winner = counts.max(by: {
        $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value
      }), winner.value >= 2 else { return now + 900 }
      let period = winner.key

      let delays = reports.values.filter { (0...900).contains($0) }.sorted()
      let median = delays.isEmpty ? 180 : delays[delays.count / 2]
      let buffer = ceil((median + 30) / 60) * 60
      var due = last + period + buffer
      // A late publication gets one retry, anchored to the expected time.
      // Polling again must not restart that window.
      if due <= now && now < due + 120 { return due + 120 }
      while due <= now { due += period }
      return due
    }

    func schedule(at now: Double, hasObservations: Bool) -> Schedule {
      let due = stations.values.compactMap { publication($0, now: now) }.sorted()
      guard let first = due.first else {
        return Schedule(checked: now, next: now + (hasObservations ? 900 : 3600))
      }
      // One area query can collect neighboring releases a minute apart.
      let next = due.last(where: { $0 <= first + Schedule.mergeWindow }) ?? first
      return Schedule(checked: now, next: next)
    }
  }
}
