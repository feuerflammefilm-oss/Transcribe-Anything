import Foundation

/// Ein Ereignis aus einer CMX3600-EDL.
struct EDLEvent: Codable, Hashable, Sendable {
    var number: Int
    var reel: String
    /// Kanal-Feld, z. B. "V", "V2", "A", "A2", "B", "AA/V"
    var channel: String
    var transition: String
    var sourceIn: Int
    var sourceOut: Int
    var recordIn: Int
    var recordOut: Int
    var clipName: String?
    var sourceFile: String?

    /// Videospur (1, 2, 3 …) oder nil bei reinen Ton-Ereignissen.
    var videoTrack: Int? {
        let c = channel.uppercased()
        if c == "B" || c.hasSuffix("/V") || c == "V" { return 1 }
        if c.hasPrefix("V"), let n = Int(c.dropFirst()) { return n }
        return nil
    }

    /// Name, unter dem der Clip angezeigt wird: Clipname (ohne Premiere-Zusatz ".NEW.01"), sonst Reel.
    var displayName: String {
        var name = (clipName ?? "").trimmingCharacters(in: .whitespaces)
        if name.isEmpty { name = reel }
        if let r = name.range(of: #"\.NEW\.\d+$"#, options: .regularExpression) { name.removeSubrange(r) }
        return name
    }
}

struct EDL: Codable, Sendable {
    var title: String
    var dropFrame: Bool
    var events: [EDLEvent]

    private enum CodingKeys: String, CodingKey { case title, dropFrame, events }

    enum ParseError: LocalizedError {
        case unreadable, empty
        var errorDescription: String? {
            switch self {
            case .unreadable: return "Die Datei konnte nicht gelesen werden."
            case .empty: return "In der Datei wurden keine EDL-Ereignisse gefunden."
            }
        }
    }

    static func load(_ url: URL, fps: Int) throws -> EDL {
        let data = try Data(contentsOf: url)
        guard let text = decode(data) else { throw ParseError.unreadable }
        let edl = parse(text, fps: fps)
        guard !edl.events.isEmpty else { throw ParseError.empty }
        return edl
    }

    /// EDLs kommen in UTF-8, Windows-1252 oder Mac Roman.
    static func decode(_ data: Data) -> String? {
        if let s = String(data: data, encoding: .utf8) { return s }
        if let s = String(data: data, encoding: .windowsCP1252) { return s }
        return String(data: data, encoding: .macOSRoman)
    }

    private static let tcPattern = #"(\d{1,2}[:;.]\d{2}[:;.]\d{2}[:;.]\d{2})"#
    private static let eventRegex = try! NSRegularExpression(
        pattern: #"^\s*(\d{1,6})\s+(.+?)\s+"# + tcPattern + #"\s+"# + tcPattern + #"\s+"# + tcPattern + #"\s+"# + tcPattern + #"\s*$"#)

    static func parse(_ text: String, fps: Int) -> EDL {
        var title = ""
        var drop = false
        var events: [EDLEvent] = []

        let lines = text.components(separatedBy: .newlines)
        for raw in lines {
            let line = raw.replacingOccurrences(of: "\u{FFFD}", with: "?")
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            let upper = trimmed.uppercased()

            if upper.hasPrefix("TITLE:") {
                title = String(trimmed.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                continue
            }
            if upper.hasPrefix("FCM:") {
                drop = upper.contains("DROP") && !upper.contains("NON")
                continue
            }
            if trimmed.hasPrefix("*") {
                guard !events.isEmpty else { continue }
                let comment = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                let cu = comment.uppercased()
                if cu.hasPrefix("FROM CLIP NAME:") {
                    events[events.count - 1].clipName = value(after: ":", in: comment)
                } else if cu.hasPrefix("SOURCE FILE:") {
                    events[events.count - 1].sourceFile = value(after: ":", in: comment)
                }
                continue
            }

            let ns = line as NSString
            guard let m = eventRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { continue }
            let g = { (i: Int) in ns.substring(with: m.range(at: i)) }
            guard let num = Int(g(1)),
                  let si = TC.frames(g(3), fps: fps), let so = TC.frames(g(4), fps: fps),
                  let ri = TC.frames(g(5), fps: fps), let ro = TC.frames(g(6), fps: fps),
                  let (reel, channel, transition) = splitMiddle(g(2))
            else { continue }
            events.append(EDLEvent(number: num, reel: reel, channel: channel, transition: transition,
                                   sourceIn: si, sourceOut: so, recordIn: ri, recordOut: ro))
        }
        return EDL(title: title, dropFrame: drop, events: events)
    }

    private static func value(after sep: Character, in s: String) -> String {
        guard let i = s.firstIndex(of: sep) else { return "" }
        return s[s.index(after: i)...].trimmingCharacters(in: .whitespaces)
    }

    /// "REEL NAME  V  C" bzw. "REEL  V  D  025" → (Reel, Kanal, Übergang).
    /// Von rechts gelesen, damit Reel-Namen mit Leerzeichen erhalten bleiben.
    private static func splitMiddle(_ s: String) -> (String, String, String)? {
        var tokens = s.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard tokens.count >= 3 else { return nil }
        // optionale Übergangsdauer (z. B. "025") nach D/W/K
        if tokens.count >= 4, let last = tokens.last, Int(last) != nil,
           tokens[tokens.count - 2].range(of: #"^(D|W\d+|K|KB|KO)$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            tokens.removeLast()
        }
        let transition = tokens.removeLast()
        let channel = tokens.removeLast()
        let reel = tokens.joined(separator: " ")
        guard !reel.isEmpty else { return nil }
        return (reel, channel, transition)
    }
}
