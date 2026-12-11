import AppKit
import Observation

struct Pin: Identifiable, Hashable {
    let id = UUID()
    var title: String
    var url: URL
}

@Observable
final class PinStore {
    var pins: [Pin] = [
        Pin(title: "Sparkle documentation", url: URL(string: "https://sparkle-project.org/documentation/")!),
        Pin(title: "Human Interface Guidelines", url: URL(string: "https://developer.apple.com/design/human-interface-guidelines/")!),
    ]

    func add(title: String, url: URL) {
        pins.insert(Pin(title: title, url: url), at: 0)
    }

    func open(_ pin: Pin) {
        NSWorkspace.shared.open(pin.url)
    }
}
