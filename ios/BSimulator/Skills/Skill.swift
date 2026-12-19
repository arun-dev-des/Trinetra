import Foundation

/// The three temple gestures. On the phone they come from the headset remote:
/// play/pause = tap, next track = double tap, previous track = long press.
enum Tap: String {
    case single = "tap"
    case double = "double tap"
    case long = "long press"
}

/// A skill is one thing the glasses can do. Implement only what you need:
/// every method has an empty default. All calls arrive on the main thread.
///
/// `g` is the glasses: `g.say(...)`, `g.show(...)`, `g.photo()`, `g.latestFrame`, `g.log(...)`.
/// See Glasses.swift, section "Skill API". The skill in use is set there too.
@MainActor
protocol Skill: AnyObject {
    /// Shown as the screen's title.
    var name: String { get }
    /// One line on what it does; "help" and long press read it out.
    var summary: String { get }
    /// How many camera frames per second `onFrame` gets. 0 (the default) means none.
    var framesPerSecond: Double { get }

    func onStart(_ g: Glasses)
    func onStop(_ g: Glasses)
    func onFrame(_ frame: Frame, _ g: Glasses)
    func onSpeech(_ text: String, _ g: Glasses)
    func onTap(_ tap: Tap, _ g: Glasses)
}

extension Skill {
    var summary: String { "" }
    var framesPerSecond: Double { 0 }
    func onStart(_ g: Glasses) {}
    func onStop(_ g: Glasses) {}
    func onFrame(_ frame: Frame, _ g: Glasses) {}
    func onSpeech(_ text: String, _ g: Glasses) {}
    func onTap(_ tap: Tap, _ g: Glasses) {}
}
