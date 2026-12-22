// Optional game controller for Odyssey, on macOS: started by lib/pad.tcl only when asked for.
// It writes the actions of odyssey::drive, one a line.
import Foundation
import GameController

// VMD is in front, not this helper: without this macOS (11.3 and later) keeps the input from it.
if #available(macOS 11.3, *) { GCController.shouldMonitorBackgroundEvents = true }

func send(_ key: String) {
    FileHandle.standardOutput.write(Data((key + "\n").utf8))
}

// A closed or signalled pipe means the VMD panel has gone away.
FileHandle.standardInput.readabilityHandler = { _ in exit(0) }
var previous = Set<String>()
var repeatAt = [String: TimeInterval]()
var connected = false
Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { _ in
    guard let pad = GCController.controllers().compactMap({ $0.extendedGamepad }).first else {
        if connected { send("disconnected") }
        connected = false
        previous.removeAll()
        return
    }
    if !connected { send("connected"); connected = true }
    let now = ProcessInfo.processInfo.systemUptime
    var held = Set<String>()
    func press(_ key: String, _ down: Bool, _ interval: Double = 0) {
        guard down else { return }
        held.insert(key)
        if !previous.contains(key) || (interval > 0 && now >= (repeatAt[key] ?? 0)) {
            send(key)
            repeatAt[key] = now + interval
        }
    }
    let stick = pad.leftThumbstick
    press("left", pad.dpad.left.isPressed || stick.xAxis.value < -0.45, 0.145)
    press("right", pad.dpad.right.isPressed || stick.xAxis.value > 0.45, 0.145)
    press("up", pad.dpad.up.isPressed || stick.yAxis.value > 0.45, 0.145)
    press("down", pad.dpad.down.isPressed || stick.yAxis.value < -0.45, 0.145)
    press("act", pad.buttonA.isPressed)
    press("pause", pad.buttonB.isPressed || pad.buttonMenu.isPressed)
    press("lab", pad.buttonX.isPressed)
    press("go", pad.buttonY.isPressed)
    press("focus", pad.rightShoulder.isPressed || pad.leftShoulder.isPressed)
    press("faster", pad.rightTrigger.isPressed, 0.25)
    press("slower", pad.leftTrigger.isPressed, 0.25)
    previous = held
}
send("ready")
RunLoop.main.run()
