import Foundation

private var failures = 0

private func check(_ condition: Bool, _ message: String, file: StaticString = #file, line: UInt = #line) {
    if !condition {
        failures += 1
        print("FAIL \(file):\(line): \(message)")
    }
}

private func writeLog(_ lines: [String]) -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("TomatoBar-test-\(UUID().uuidString).log")
    try! (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    return url
}

private func transition(_ from: String, _ to: String, _ t: TimeInterval, event: String = "timerFired") -> String {
    "{\"event\":\"\(event)\",\"fromState\":\"\(from)\",\"toState\":\"\(to)\",\"timestamp\":\(t),\"type\":\"transition\"}"
}

private func restStart(_ type: String, _ t: TimeInterval) -> String {
    "{\"restType\":\"\(type)\",\"timestamp\":\(t),\"type\":\"reststart\"}"
}

private func timestamp(_ t: TimeInterval) -> Date {
    Date(timeIntervalSince1970: t)
}

/* Work 20m + 2m waiting counts as 22m work, short rest 5m + 3m waiting counts as 8m rest. */
do {
    let log = writeLog([
        transition("idle", "work", 1000, event: "startStop"),
        transition("work", "awaitingRest", 2200),
        restStart("short", 2320),
        transition("awaitingRest", "rest", 2320, event: "startRest"),
        transition("rest", "awaitingWork", 2620),
        transition("awaitingWork", "work", 2800, event: "startWork"),
    ])
    let result = TBStatsParser.parse(workLen: 25, shortLen: 5, longLen: 15,
                                     now: timestamp(2800), logURL: log)
    try? FileManager.default.removeItem(at: log)
    check(!result.fileMissing && !result.readFailed, "log should parse")
    check(result.days.count == 1, "one day expected, got \(result.days.count)")
    if let day = result.days.first {
        check(abs(day.workSeconds - 1320) < 0.001, "work should be 22m, got \(day.workSeconds)")
        check(abs(day.shortRestSeconds - 480) < 0.001, "short rest should be 8m, got \(day.shortRestSeconds)")
        check(day.longRestSeconds == 0, "long rest should be 0")
        check(day.intervals.map { $0.kind } == [.work, .shortRest],
              "kinds should be work then short rest")
    }
}

/* Break now ends work at press time; Stop during awaiting work ends rest at stop time. */
do {
    let log = writeLog([
        transition("idle", "work", 1000, event: "startStop"),
        transition("work", "rest", 1900, event: "takeBreakNow"),
        restStart("short", 1900),
        transition("rest", "awaitingWork", 2200),
        transition("awaitingWork", "idle", 2500, event: "startStop"),
    ])
    let result = TBStatsParser.parse(workLen: 25, shortLen: 5, longLen: 15,
                                     now: timestamp(2500), logURL: log)
    try? FileManager.default.removeItem(at: log)
    if let day = result.days.first {
        check(abs(day.workSeconds - 900) < 0.001, "work should be 15m, got \(day.workSeconds)")
        check(abs(day.shortRestSeconds - 600) < 0.001, "rest should be 10m, got \(day.shortRestSeconds)")
    } else {
        check(false, "day expected")
    }
}

/* Rest type comes from the reststart event, not only the duration heuristic,
 * and parses whether reststart lands before or after its transition. */
do {
    let log = writeLog([
        transition("idle", "work", 1000, event: "startStop"),
        restStart("long", 1600),
        transition("work", "rest", 1600, event: "takeBreakNow"),
        transition("rest", "awaitingWork", 1840),
        transition("awaitingWork", "idle", 1840, event: "startStop"),
    ])
    let result = TBStatsParser.parse(workLen: 25, shortLen: 5, longLen: 15,
                                     now: timestamp(1840), logURL: log)
    try? FileManager.default.removeItem(at: log)
    if let day = result.days.first {
        check(abs(day.longRestSeconds - 240) < 0.001, "long rest should be 4m, got \(day.longRestSeconds)")
        check(day.shortRestSeconds == 0, "short rest should be 0")
    } else {
        check(false, "day expected")
    }
}

/* Old logs without reststart still classify rest by the duration heuristic. */
do {
    let log = writeLog([
        transition("idle", "work", 1000, event: "startStop"),
        transition("work", "rest", 1600),
        transition("rest", "work", 2500),
        transition("work", "idle", 2510, event: "startStop"),
    ])
    let result = TBStatsParser.parse(workLen: 25, shortLen: 5, longLen: 15,
                                     now: timestamp(2510), logURL: log)
    try? FileManager.default.removeItem(at: log)
    if let day = result.days.first {
        check(abs(day.longRestSeconds - 900) < 0.001, "old 15m rest should be long, got \(day.longRestSeconds)")
    } else {
        check(false, "day expected")
    }
}

if failures > 0 {
    print("\(failures) failure(s)")
    exit(1)
}
print("stats parser tests passed")
