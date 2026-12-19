import UIKit

/// Built-in voice commands that need no internet.
/// They run before the skill hears anything; anything else goes to the skill.
@MainActor
enum Commands {
    /// Returns true if `text` was a built-in command.
    static func handle(_ text: String, _ g: Glasses) -> Bool {
        let s = text.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
        func has(_ phrases: String...) -> Bool { phrases.contains { s.contains($0) } }

        if has("what time", "the time") {
            g.say("It's \(Date().formatted(date: .omitted, time: .shortened)).")
            return true
        }
        if has("what's the date", "what is the date", "what day", "today's date") {
            g.say("It's \(Date().formatted(.dateTime.weekday(.wide).month(.wide).day())).")
            return true
        }
        if has("battery") {
            UIDevice.current.isBatteryMonitoringEnabled = true
            let level = UIDevice.current.batteryLevel
            g.say(level < 0 ? "I can't read the battery." : "Phone battery is \(Int(level * 100)) percent.")
            return true
        }
        if has("repeat that", "say that again", "say again", "what did you say") {
            g.say(g.lastSaid.isEmpty ? "I haven't said anything yet." : g.lastSaid)
            return true
        }
        if has("online", "offline", "internet") {
            g.say(g.online ? "Yes, you're online." : "You're offline. I still work, using only this phone.")
            return true
        }
        if has("what can you do", "help") {
            g.say(g.skill.summary)
            return true
        }
        return false
    }
}
