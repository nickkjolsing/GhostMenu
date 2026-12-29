import Foundation

/// The ghost's little jump when an app gets hidden.
public enum Hop {
    public struct Pose: Equatable, Sendable {
        /// How far off the ground, where 1 is the top of the jump.
        public var lift = 0.0
        public var width = 1.0
        public var height = 1.0

        public init(lift: Double = 0, width: Double = 1, height: Double = 1) {
            self.lift = lift
            self.width = width
            self.height = height
        }
    }

    public static let duration = 1.1
    /// Crouch, jump, land, and a small bounce.
    private static let keys: [(time: Double, pose: Pose)] = [
        (0, Pose()), (0.15, Pose(lift: 0, width: 1.12, height: 0.82)), (0.39, Pose(lift: 1, width: 0.92, height: 1.12)),
        (0.64, Pose(lift: 0, width: 1.12, height: 0.84)), (0.82, Pose(lift: 0.25, width: 0.98, height: 1.04)), (1, Pose()),
    ]

    public static func pose(at seconds: Double) -> Pose {
        let time = seconds / duration
        guard time > 0, let next = keys.firstIndex(where: { $0.time >= time }), next > 0 else { return Pose() }
        let (from, to) = (keys[next - 1], keys[next])
        let part = (time - from.time) / (to.time - from.time)
        let eased = part * part * (3 - 2 * part)
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * eased }
        return Pose(lift: mix(from.pose.lift, to.pose.lift), width: mix(from.pose.width, to.pose.width),
                    height: mix(from.pose.height, to.pose.height))
    }
}

/// Decides when a hidden app is news. Items shuffle about at launch, and one at the edge
/// can come and go as its neighbors change width, so neither should set the ghost off.
public struct HiddenNews: Sendable {
    private static let settling = 10.0, forgotten = 600.0, pause = 5.0
    private let start: Date
    private var lastHidden: [String: Date] = [:]
    private var lastNews = Date.distantPast

    public init(start: Date) { self.start = start }

    /// Call with everything hidden right now, whenever that changes.
    public mutating func isNews(_ ids: [String], at now: Date) -> Bool {
        let hasNew = ids.contains { !current.contains($0) && now.timeIntervalSince(lastHidden[$0] ?? .distantPast) > Self.forgotten }
        // Refreshed for apps that were hidden until now, so the wait starts when one comes back.
        for id in current.union(ids) { lastHidden[id] = now }
        current = Set(ids)
        guard hasNew, now.timeIntervalSince(start) > Self.settling, now.timeIntervalSince(lastNews) > Self.pause else { return false }
        lastNews = now
        return true
    }

    private var current: Set<String> = []
}
