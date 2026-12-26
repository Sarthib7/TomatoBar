import SwiftState

typealias TBStateMachine = StateMachine<TBStateMachineStates, TBStateMachineEvents>

enum TBStateMachineEvents: EventType {
    case startStop, timerFired, skipRest, takeBreakNow, startRest, startWork
}

enum TBStateMachineStates: StateType {
    case idle, work, awaitingRest, rest, awaitingWork
}
