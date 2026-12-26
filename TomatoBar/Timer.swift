import KeyboardShortcuts
import SwiftState
import SwiftUI

/* Separate observable so only TimerLabel re-renders on each tick, not the whole popover */
class TBDisplay: ObservableObject {
    @Published var timeLeftString: String = ""
}

class TBTimer: ObservableObject {
    @AppStorage("stopAfterBreak") var stopAfterBreak = false
    @AppStorage("showTimerInMenuBar") var showTimerInMenuBar = true
    @AppStorage("showSecondsInMenuBar") var showSecondsInMenuBar = true
    @AppStorage("workIntervalLength") var workIntervalLength = 25
    @AppStorage("shortRestIntervalLength") var shortRestIntervalLength = 5
    @AppStorage("longRestIntervalLength") var longRestIntervalLength = 15
    @AppStorage("workIntervalsInSet") var workIntervalsInSet = 4
    @AppStorage("toggleDoNotDisturb") var toggleDoNotDisturb = false
    // This preference is "hidden"
    @AppStorage("overrunTimeLimit") var overrunTimeLimit = -60.0

    private var stateMachine = TBStateMachine(state: .idle)
    public let player = TBPlayer()
    private var consecutiveWorkIntervals: Int = 0
    private var notificationCenter = TBNotificationCenter()
    private var finishTime: Date!
    private var timerFormatter = DateComponentsFormatter()
    let display = TBDisplay()
    private var minutesFormatter = DateComponentsFormatter()
    private var secondsFormatter = DateComponentsFormatter()
    @Published var timer: DispatchSourceTimer?
    @Published private(set) var phase: TBStateMachineStates = .idle
    private var pingTimer: DispatchSourceTimer?

    init() {
        /*
         * State diagram
         *
         *               startStop
         *       +-------+------+-------+
         *       |              |       |
         *       |              v       | startStop / stopAfterBreak
         *       |           +--------+ |
         *       |           |  work  | |
         *       |           +--------+ |
         *       |     timerFired |  ^  | takeBreakNow
         *       |                v  |  |
         *       |        +---------------+         startRest        +--------+
         *       |        | awaitingRest  |------------------------>|  rest  |
         *       |        +---------------+                         +--------+
         *       |                | startStop                        |     ^
         *       |                v                    timerFired    |     | skipRest
         *       |              +------+          +----------------> v     |
         *       |              | idle |          |            +--------------+
         *       |              +------+          |            | awaitingWork |
         *       |                ^               |            +--------------+
         *       |                | startStop     |                   |
         *       |                +---------------+                   | startWork
         *       |                                                    v
         *       +---------------------------------------------------> work
         *
         */
        stateMachine.addRoutes(event: .startStop, transitions: [
            .idle => .work,
            .work => .idle,
            .awaitingRest => .idle,
            .rest => .idle,
            .awaitingWork => .idle,
        ])
        stateMachine.addRoutes(event: .timerFired, transitions: [.work => .awaitingRest])
        stateMachine.addRoutes(event: .timerFired, transitions: [.rest => .idle]) { _ in
            self.stopAfterBreak
        }
        stateMachine.addRoutes(event: .timerFired, transitions: [.rest => .awaitingWork]) { _ in
            !self.stopAfterBreak
        }
        stateMachine.addRoutes(event: .takeBreakNow, transitions: [.work => .rest])
        stateMachine.addRoutes(event: .skipRest, transitions: [.rest => .work])
        stateMachine.addRoutes(event: .startRest, transitions: [.awaitingRest => .rest])
        stateMachine.addRoutes(event: .startWork, transitions: [.awaitingWork => .work])

        /*
         * "Finish" handlers are called when time interval ended
         * "End"    handlers are called when time interval ended or was cancelled
         */
        stateMachine.addAnyHandler(.any => .work, handler: onWorkStart)
        stateMachine.addAnyHandler(.work => .awaitingRest, order: 0, handler: onWorkFinish)
        stateMachine.addAnyHandler(.work => .rest, order: 0, handler: onWorkFinish)
        stateMachine.addAnyHandler(.work => .any, order: 1, handler: onWorkEnd)
        stateMachine.addAnyHandler(.any => .awaitingRest, handler: onAwaitingRestStart)
        stateMachine.addAnyHandler(.any => .rest, handler: onRestStart)
        stateMachine.addAnyHandler(.any => .awaitingWork, handler: onAwaitingWorkStart)
        stateMachine.addAnyHandler(.any => .idle, handler: onIdleStart)
        stateMachine.addAnyHandler(.any => .any, order: 100, handler: { ctx in
            self.phase = ctx.toState
            logger.append(event: TBLogEventTransition(fromContext: ctx))
            self.updateTimeLeft()
        })

        stateMachine.addErrorHandler { ctx in fatalError("state machine context: <\(ctx)>") }

        timerFormatter.unitsStyle = .positional
        timerFormatter.allowedUnits = [.minute, .second]
        timerFormatter.zeroFormattingBehavior = .pad
        minutesFormatter.unitsStyle = .abbreviated
        minutesFormatter.allowedUnits = [.minute]
        secondsFormatter.unitsStyle = .abbreviated
        secondsFormatter.allowedUnits = [.second]

        Task { @MainActor [weak self] in
            guard let self else { return }
            KeyboardShortcuts.onKeyUp(for: .startStopTimer, action: self.startStop)
        }
        notificationCenter.setActionHandler(handler: onNotificationAction)

        let aem: NSAppleEventManager = NSAppleEventManager.shared()
        aem.setEventHandler(self,
                            andSelector: #selector(handleGetURLEvent(_:withReplyEvent:)),
                            forEventClass: AEEventClass(kInternetEventClass),
                            andEventID: AEEventID(kAEGetURL))
    }

    @objc func handleGetURLEvent(_ event: NSAppleEventDescriptor,
                                 withReplyEvent: NSAppleEventDescriptor) {
        guard let urlString = event.forKeyword(AEKeyword(keyDirectObject))?.stringValue else {
            print("url handling error: cannot get url")
            return
        }
        let url = URL(string: urlString)
        guard url != nil,
              let scheme = url!.scheme,
              let host = url!.host else {
            print("url handling error: cannot parse url")
            return
        }
        guard scheme.caseInsensitiveCompare("tomatobar") == .orderedSame else {
            print("url handling error: unknown scheme \(scheme)")
            return
        }
        switch host.lowercased() {
        case "startstop":
            startStop()
        default:
            print("url handling error: unknown command \(host)")
            return
        }
    }

    func startStop() {
        stateMachine <-! .startStop
    }

    func skipRest() {
        stateMachine <-! .skipRest
    }

    func takeBreakNow() {
        stateMachine <-! .takeBreakNow
    }

    func startRest() {
        stateMachine <-! .startRest
    }

    func startWork() {
        stateMachine <-! .startWork
    }

    func updateTimeLeft() {
        switch phase {
        case .awaitingRest:
            TBStatusItem.shared.setTitle(title: NSLocalizedString("TBTimer.awaitingRest.title",
                                                                  comment: "Rest prompt"))
            return
        case .awaitingWork:
            TBStatusItem.shared.setTitle(title: NSLocalizedString("TBTimer.awaitingWork.title",
                                                                  comment: "Work prompt"))
            return
        case .idle:
            TBStatusItem.shared.setTitle(title: nil)
            return
        default:
            break
        }
        /* No timer has run yet (e.g. a setting was toggled right after launch) */
        guard finishTime != nil else { return }
        display.timeLeftString = timerFormatter.string(from: Date(), to: finishTime)!
        if timer != nil, showTimerInMenuBar {
            TBStatusItem.shared.setTitle(title: showSecondsInMenuBar ? display.timeLeftString : minutesLeftString())
        } else {
            TBStatusItem.shared.setTitle(title: nil)
        }
    }

    /* Minutes rounded up, switching to seconds for the final minute */
    private func minutesLeftString() -> String {
        let secondsLeft = Int(finishTime.timeIntervalSince(Date()))
        if secondsLeft > 60 {
            let minutesLeft = (secondsLeft + 59) / 60
            return minutesFormatter.string(from: TimeInterval(minutesLeft * 60))!
        }
        return secondsFormatter.string(from: TimeInterval(secondsLeft))!
    }

    private func startTimer(seconds: Int) {
        stopTimer()
        finishTime = Date().addingTimeInterval(TimeInterval(seconds))

        let queue = DispatchQueue(label: "Timer")
        let newTimer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        newTimer.schedule(deadline: .now(), repeating: .seconds(1), leeway: .never)
        newTimer.setEventHandler(handler: onTimerTick)
        newTimer.setCancelHandler(handler: onTimerCancel)
        timer = newTimer
        newTimer.resume()
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    private func startPinging() {
        stopPinging()
        player.playDing()
        let queue = DispatchQueue(label: "PingTimer")
        let newTimer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        newTimer.schedule(deadline: .now() + .seconds(5), repeating: .seconds(5), leeway: .milliseconds(100))
        newTimer.setEventHandler { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                if self.phase == .awaitingRest || self.phase == .awaitingWork {
                    self.player.playDing()
                }
            }
        }
        newTimer.resume()
        pingTimer = newTimer
    }

    private func stopPinging() {
        pingTimer?.cancel()
        pingTimer = nil
    }

    private func onTimerTick() {
        /* Cannot publish updates from background thread */
        DispatchQueue.main.async { [self] in
            updateTimeLeft()
            let timeLeft = finishTime.timeIntervalSince(Date())
            if timeLeft <= 0 {
                /*
                 Ticks can be missed during the machine sleep.
                 Stop the timer if it goes beyond an overrun time limit.
                 */
                if timeLeft < overrunTimeLimit {
                    stateMachine <-! .startStop
                } else {
                    stateMachine <-! .timerFired
                }
            }
        }
    }

    private func onTimerCancel() {
        DispatchQueue.main.async { [self] in
            updateTimeLeft()
        }
    }

    private func onNotificationAction(action: TBNotification.Action) {
        switch action {
        case .startRest:
            if stateMachine.state == .awaitingRest {
                startRest()
            }
        case .startWork:
            if stateMachine.state == .awaitingWork {
                startWork()
            }
        }
    }

    private func onWorkStart(context _: TBStateMachine.Context) {
        stopPinging()
        TBStatusItem.shared.setIcon(name: .work)
        player.playWindup()
        player.startWorkAmbience()
        startTimer(seconds: workIntervalLength * 60)
        if toggleDoNotDisturb {
            DispatchQueue.main.async { [self] in
                let ok = DoNotDisturb(state: true)
                if !ok {
                    /* Starting work unfocused was refused: fall back to idle */
                    stateMachine <-! .startStop
                }
            }
        }
    }

    private func onWorkFinish(context _: TBStateMachine.Context) {
        consecutiveWorkIntervals += 1
        stopTimer()
    }

    private func onWorkEnd(context _: TBStateMachine.Context) {
        player.stopWorkAmbience()
        if toggleDoNotDisturb {
            DispatchQueue.main.async { [self] in
                _ = DoNotDisturb(state: false)
            }
        }
    }

    private func onAwaitingRestStart(context _: TBStateMachine.Context) {
        let isLong = consecutiveWorkIntervals >= workIntervalsInSet
        let body = isLong
            ? NSLocalizedString("TBTimer.onRestStart.long.body", comment: "Long break body")
            : NSLocalizedString("TBTimer.onRestStart.short.body", comment: "Short break body")
        notificationCenter.send(
            title: NSLocalizedString("TBTimer.onRestStart.title", comment: "Time's up title"),
            body: body,
            category: .workFinished
        )
        startPinging()
    }

    private func onRestStart(context _: TBStateMachine.Context) {
        stopPinging()
        let isLong = consecutiveWorkIntervals >= workIntervalsInSet
        let length: Int
        let imgName: NSImage.Name
        if isLong {
            length = longRestIntervalLength
            imgName = .longRest
            consecutiveWorkIntervals = 0
        } else {
            length = shortRestIntervalLength
            imgName = .shortRest
        }
        logger.append(event: TBLogEventRestStart(isLong: isLong))
        TBStatusItem.shared.setIcon(name: imgName)
        startTimer(seconds: length * 60)
    }

    private func onAwaitingWorkStart(context _: TBStateMachine.Context) {
        stopTimer()
        notificationCenter.send(
            title: NSLocalizedString("TBTimer.onRestFinish.title", comment: "Break is over title"),
            body: NSLocalizedString("TBTimer.onRestFinish.body", comment: "Break is over body"),
            category: .restFinished
        )
        startPinging()
    }

    private func onIdleStart(context _: TBStateMachine.Context) {
        stopTimer()
        stopPinging()
        TBStatusItem.shared.setIcon(name: .idle)
        consecutiveWorkIntervals = 0
    }
}
