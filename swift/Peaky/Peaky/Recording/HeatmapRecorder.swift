import AppKit
import QuartzCore

/// Cumulative gaze heatmap. The screen is divided into a fixed-size grid;
/// each tick we increment the cell under the current gaze point. Snapshots
/// are persisted to disk so the data survives across launches.
///
/// Sampling is intentionally throttled — we only need a few samples per
/// second to build a meaningful heatmap, and we only count gaze that came
/// from the camera (not the mouse fallback).
final class HeatmapRecorder {
    static let shared = HeatmapRecorder()

    /// Cell size in screen pixels. 32 = ~120×67 cells on a 4K screen.
    let cellSize: CGFloat = 32
    /// Sample one out of every N poll ticks. With a 30 Hz poll, 3 → 10 Hz.
    private let sampleEveryNthTick = 3
    /// How often to flush the in-memory grid to disk.
    private let flushInterval: CFTimeInterval = 10

    private let lock = NSLock()
    private var cells: [GridKey: Int] = [:]
    private var totalSamples: Int = 0
    private var startedAt: Date
    private var lastUpdated: Date

    private var tickCounter: Int = 0
    private var lastFlush: CFTimeInterval = 0

    private init() {
        startedAt = Date()
        lastUpdated = Date()
        load()
    }

    /// Called from the main poll loop with the current gaze point in
    /// screen coordinates (NSEvent style, bottom-left origin). Pass nil
    /// when no real gaze is available — the call is ignored.
    func record(gaze: CGPoint?) {
        tickCounter &+= 1
        guard tickCounter % sampleEveryNthTick == 0 else { return }
        guard let gaze else { return }

        let col = Int((gaze.x / cellSize).rounded(.down))
        let row = Int((gaze.y / cellSize).rounded(.down))
        let key = GridKey(col: col, row: row)

        lock.lock()
        cells[key, default: 0] += 1
        totalSamples += 1
        lastUpdated = Date()
        lock.unlock()

        let now = CACurrentMediaTime()
        if now - lastFlush >= flushInterval {
            lastFlush = now
            flush()
        }
    }

    /// Snapshot of the current heatmap, safe to use from any thread.
    func snapshot() -> HeatmapSnapshot {
        lock.lock()
        let snap = HeatmapSnapshot(
            cellSize: cellSize,
            cells: cells,
            totalSamples: totalSamples,
            startedAt: startedAt,
            lastUpdated: lastUpdated
        )
        lock.unlock()
        return snap
    }

    /// Wipe the heatmap and the persisted file.
    func reset() {
        lock.lock()
        cells.removeAll()
        totalSamples = 0
        startedAt = Date()
        lastUpdated = Date()
        lock.unlock()
        flush()
        NSLog("HeatmapRecorder: reset")
    }

    // MARK: - Persistence

    private var fileURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = support.appendingPathComponent("Peaky", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("heatmap.json")
    }

    private func flush() {
        lock.lock()
        let snap = HeatmapSnapshot(
            cellSize: cellSize,
            cells: cells,
            totalSamples: totalSamples,
            startedAt: startedAt,
            lastUpdated: lastUpdated
        )
        lock.unlock()

        do {
            let data = try JSONEncoder().encode(snap.encodable())
            try data.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("HeatmapRecorder: flush failed: %@", "\(error)")
        }
    }

    private func load() {
        let url = fileURL
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let data = try Data(contentsOf: url)
            let payload = try JSONDecoder().decode(HeatmapSnapshot.Encodable.self, from: data)
            let restored = HeatmapSnapshot.from(encodable: payload)
            cells = restored.cells
            totalSamples = restored.totalSamples
            startedAt = restored.startedAt
            lastUpdated = restored.lastUpdated
            NSLog("HeatmapRecorder: loaded %d cells, %d samples since %@",
                  cells.count, totalSamples, "\(startedAt)")
        } catch {
            NSLog("HeatmapRecorder: load failed: %@", "\(error)")
        }
    }
}

struct GridKey: Hashable {
    let col: Int
    let row: Int
}

struct HeatmapSnapshot {
    let cellSize: CGFloat
    let cells: [GridKey: Int]
    let totalSamples: Int
    let startedAt: Date
    let lastUpdated: Date

    /// Highest count in any cell — useful for normalising the display.
    var maxCount: Int { cells.values.max() ?? 0 }

    /// Codable wire format. Keys flattened to "col,row" strings.
    struct Encodable: Codable {
        let cellSize: Double
        let cells: [String: Int]
        let totalSamples: Int
        let startedAt: Date
        let lastUpdated: Date
    }

    func encodable() -> Encodable {
        var flat: [String: Int] = [:]
        flat.reserveCapacity(cells.count)
        for (k, v) in cells {
            flat["\(k.col),\(k.row)"] = v
        }
        return Encodable(
            cellSize: Double(cellSize),
            cells: flat,
            totalSamples: totalSamples,
            startedAt: startedAt,
            lastUpdated: lastUpdated
        )
    }

    static func from(encodable e: Encodable) -> HeatmapSnapshot {
        var unpacked: [GridKey: Int] = [:]
        unpacked.reserveCapacity(e.cells.count)
        for (k, v) in e.cells {
            let parts = k.split(separator: ",")
            guard parts.count == 2,
                  let col = Int(parts[0]),
                  let row = Int(parts[1]) else { continue }
            unpacked[GridKey(col: col, row: row)] = v
        }
        return HeatmapSnapshot(
            cellSize: CGFloat(e.cellSize),
            cells: unpacked,
            totalSamples: e.totalSamples,
            startedAt: e.startedAt,
            lastUpdated: e.lastUpdated
        )
    }
}
