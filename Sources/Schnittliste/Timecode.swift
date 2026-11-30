import Foundation

/// Timecode-Rechnung in Frames (Non-Drop-Frame).
enum TC {
    /// "10:43:11:06" → Frames. Auch "hh:mm:ss" (dann 0 Frames). Ungültig → nil.
    static func frames(_ text: String, fps: Int) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespaces)
            .split(whereSeparator: { $0 == ":" || $0 == ";" || $0 == "." })
            .map { Int($0) }
        guard parts.count == 3 || parts.count == 4, parts.allSatisfy({ $0 != nil }) else { return nil }
        let n = parts.map { $0! }
        let f = n.count == 4 ? n[3] : 0
        return ((n[0] * 60 + n[1]) * 60 + n[2]) * fps + f
    }

    /// Frames → "hh:mm:ss:ff"
    static func string(_ frames: Int, fps: Int) -> String {
        let f = max(0, frames)
        let s = f / fps
        return String(format: "%02d:%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60, f % fps)
    }

    /// Frames → "hh:mm:ss" (Frames abgeschnitten)
    static func hms(_ frames: Int, fps: Int) -> String {
        let s = max(0, frames) / fps
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }

    /// Ganze Sekunden (abgeschnitten)
    static func seconds(_ frames: Int, fps: Int) -> Int { max(0, frames) / fps }
}
