import AppKit
import Observation

struct ClipItem: Identifiable, Hashable {
    let id = UUID()
    let text: String
    var preview: String { String(text.prefix(40)) }
}

@MainActor @Observable
final class ClipboardHistory {
    private(set) var items: [ClipItem] = []
    var limit = 20
    @ObservationIgnored private var changeCount = NSPasteboard.general.changeCount
    @ObservationIgnored private var timer: Timer?

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }

    func copy(_ item: ClipItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.text, forType: .string)
    }

    private func poll() {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != changeCount else { return }
        changeCount = pasteboard.changeCount
        guard let text = pasteboard.string(forType: .string), !text.isEmpty else { return }
        items.insert(ClipItem(text: text), at: 0)
        if items.count > limit { items.removeLast(items.count - limit) }
    }
}
