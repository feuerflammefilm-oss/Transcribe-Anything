import Foundation

// MARK: - Kopfdaten (wie ORF-Ausschnitt-Erfassung)

struct Header: Codable, Hashable, Sendable {
    var titel = ""
    var prodNummer = ""
    var materialNummer = ""
    /// "Eigenproduktion", "Auftragsproduktion" oder "Koproduktion"
    var produktionsart = "Koproduktion"
    var produzent = ""
    var redakteur = ""
    var bearbeiter = ""
    var datum = Date()
    var sendedatum: Date?

    static let produktionsarten = ["Eigenproduktion", "Auftragsproduktion", "Koproduktion"]
}

// MARK: - Spuren / Materialart

/// Materialart, die einer Videospur zugeordnet ist (V1 = Eigendreh, V2 = ORF-Archiv, V3 = Fremdmaterial).
struct Category: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var track: Int
    var name: String
    var urheber: String
    var rechte: String

    static let defaults: [Category] = [
        Category(track: 1, name: "Eigendreh", urheber: "Feuer und Flamme Film", rechte: "alle Rechte abgegolten"),
        Category(track: 2, name: "ORF-Archiv", urheber: "ORF", rechte: "ORF-Rechte"),
        Category(track: 3, name: "Fremdmaterial", urheber: "", rechte: ""),
    ]
}

/// Regel für Clips, deren Name zu einem Muster passt (z. B. "NATURHIS_*" → ORF-Archiv).
struct ClipRule: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    /// Muster mit * als Platzhalter, ohne Beachtung der Groß-/Kleinschreibung
    var pattern: String
    /// Clips komplett weglassen (z. B. Titel-Grafiken)
    var ignore = false
    var categoryID: UUID?
    var motiv = ""
    var herkunft = ""

    func matches(_ name: String) -> Bool {
        let p = pattern.trimmingCharacters(in: .whitespaces)
        guard !p.isEmpty else { return false }
        // * = beliebig viele Zeichen. Jedes andere Zeichen passt auch auf "?",
        // weil EDLs Umlaute oft verlieren ("KÖBERL" → "K?BERL").
        var regex = "^"
        for ch in p {
            if ch == "*" {
                regex += ".*"
            } else {
                regex += "(?:" + NSRegularExpression.escapedPattern(for: String(ch)) + "|\\?)"
            }
        }
        regex += "$"
        return name.range(of: regex, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static let defaults: [ClipRule] = [
        ClipRule(pattern: "*.PSD", ignore: true),
        ClipRule(pattern: "TITEL*", ignore: true),
    ]
}

// MARK: - Bildspur

/// Ein sichtbares Stück der fertigen Sendung (oberste Videospur gewinnt).
struct Shot: Codable, Hashable, Sendable {
    var name: String
    var reel: String
    var track: Int
    var recordIn: Int
    var recordOut: Int
    var sourceIn: Int
}

/// Ton-Ereignis (für die Verknüpfung mit Transkripten).
struct AudioClip: Codable, Hashable, Sendable {
    var name: String
    var recordIn: Int
    var recordOut: Int
    var sourceIn: Int
}

/// Eine Zeile der Schnittliste: zusammenhängende Shots plus von Hand gesetzte Angaben.
struct Row: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var first: Int
    var last: Int
    var motiv: String?
    var categoryID: UUID?
    var herkunft: String?
    var urheber: String?
    var rechte: String?
    /// Von Hand zusammengefasst – bleibt beim Neu-Gruppieren erhalten
    var merged = false

    var motivSet: Bool { motiv != nil }

    var hasOverrides: Bool {
        merged || motiv != nil || categoryID != nil || herkunft != nil || urheber != nil || rechte != nil
    }
}

/// Eine eingelesene EDL. `track` = alle Bild-Ereignisse auf diese Videospur legen (nil = wie in der EDL).
struct EDLSource: Codable, Sendable {
    var name: String
    var edl: EDL
    var track: Int?
}

// MARK: - Projekt

struct Project: Codable, Sendable {
    var header = Header()
    var fps = 25
    /// Timecode, bei dem die Sendung beginnt (z. B. 01:00:00:00) – wird zu 00:00:00
    var recordStart = 0
    var categories = Category.defaults
    var rules = ClipRule.defaults
    var sources: [EDLSource] = []
    var shots: [Shot] = []
    var audio: [AudioClip] = []
    var rows: [Row] = []
    /// Ende des letzten Bildes (auch weggelassener Grafiken wie Schlusstafel)
    var programEnd = 0
    /// Automatisch zusammenfassen: pro Clip oder alles Aufeinanderfolgende gleicher Quelle
    var groupMode = GroupMode.clip
    /// Kürzere Stücke werden an die vorige Zeile gehängt (Sekunden)
    var minSeconds = 1

    enum GroupMode: String, Codable, CaseIterable, Sendable {
        case clip, quelle
        var title: String {
            switch self {
            case .clip: return "gleicher Clip"
            case .quelle: return "gleiche Quelle"
            }
        }
    }

    init() {}

    // Ältere Dateien ohne neue Felder weiterhin öffnen
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        header = try c.decodeIfPresent(Header.self, forKey: .header) ?? Header()
        fps = try c.decodeIfPresent(Int.self, forKey: .fps) ?? 25
        recordStart = try c.decodeIfPresent(Int.self, forKey: .recordStart) ?? 0
        categories = try c.decodeIfPresent([Category].self, forKey: .categories) ?? Category.defaults
        rules = try c.decodeIfPresent([ClipRule].self, forKey: .rules) ?? ClipRule.defaults
        sources = try c.decodeIfPresent([EDLSource].self, forKey: .sources) ?? []
        shots = try c.decodeIfPresent([Shot].self, forKey: .shots) ?? []
        audio = try c.decodeIfPresent([AudioClip].self, forKey: .audio) ?? []
        rows = try c.decodeIfPresent([Row].self, forKey: .rows) ?? []
        programEnd = try c.decodeIfPresent(Int.self, forKey: .programEnd) ?? (shots.map(\.recordOut).max() ?? 0)
        groupMode = try c.decodeIfPresent(GroupMode.self, forKey: .groupMode) ?? .clip
        minSeconds = try c.decodeIfPresent(Int.self, forKey: .minSeconds) ?? 1
    }

    static let herkunftOptions = ["Szene", "Interview", "Stimmungsbilder", "Zwischenbilder", "Establisher", "Archiv", "Grafik"]

    // MARK: Regeln

    func rule(for name: String) -> ClipRule? { rules.first { $0.matches(name) } }

    func category(_ id: UUID?) -> Category? { categories.first { $0.id == id } }

    func category(forTrack track: Int) -> Category {
        categories.first { $0.track == track } ?? categories.last ?? Category.defaults[0]
    }

    /// Materialart eines Shots: Regel, sonst nach Spur.
    func category(of shot: Shot) -> Category {
        if let c = category(rule(for: shot.name)?.categoryID) { return c }
        return category(forTrack: shot.track)
    }

    // MARK: Werte einer Zeile

    func shots(of row: Row) -> ArraySlice<Shot> {
        guard row.first >= 0, row.last < shots.count, row.first <= row.last else { return [] }
        return shots[row.first...row.last]
    }

    func recordIn(_ row: Row) -> Int { shots(of: row).first?.recordIn ?? 0 }
    func recordOut(_ row: Row) -> Int { shots(of: row).last?.recordOut ?? 0 }

    /// Sekunden ab Sendungsbeginn (abgeschnitten), wie in der Vorlage hh:mm:ss
    func tcIn(_ row: Row) -> Int { TC.seconds(recordIn(row) - recordStart, fps: fps) }
    func tcOut(_ row: Row) -> Int { TC.seconds(recordOut(row) - recordStart, fps: fps) }
    func length(_ row: Row) -> Int { max(0, tcOut(row) - tcIn(row)) }

    func category(of row: Row) -> Category {
        if let c = category(row.categoryID) { return c }
        guard let s = shots(of: row).first else { return categories[0] }
        return category(of: s)
    }

    func motiv(_ row: Row, transcripts: TranscriptLibrary? = nil) -> String {
        if let m = row.motiv { return m }
        guard let s = shots(of: row).first else { return "" }
        if let r = rule(for: s.name), !r.motiv.isEmpty { return r.motiv }
        if let t = transcripts?.match(s.name), let speaker = t.mainSpeakerName {
            return "Interview \(speaker)"
        }
        return s.name
    }

    func herkunft(_ row: Row, transcripts: TranscriptLibrary? = nil) -> String {
        if let h = row.herkunft { return h }
        guard let s = shots(of: row).first else { return "" }
        if let r = rule(for: s.name), !r.herkunft.isEmpty { return r.herkunft }
        if transcripts?.match(s.name) != nil { return "Interview" }
        if category(of: row).track == 2 { return "Archiv" }
        return "Szene"
    }

    func urheber(_ row: Row) -> String { row.urheber ?? category(of: row).urheber }
    func rechte(_ row: Row) -> String { row.rechte ?? category(of: row).rechte }

    /// Gesamtlänge der Sendung (Beginn bis Ende des letzten Bildes)
    var totalLength: Int {
        let end = max(programEnd, shots.map(\.recordOut).max() ?? 0)
        return end > 0 ? TC.seconds(end - recordStart, fps: fps) : 0
    }

    /// Übernimmt neue EDLs (ersetzt die bisherigen) und bildet die Zeilen neu.
    mutating func importEDLs(_ list: [EDLSource]) {
        sources = list
        rows = []
        recordStart = -1
        rebuild()
    }

    /// Baut Bildspur und Zeilen aus den EDLs neu auf (z. B. nach geänderten Regeln).
    /// Von Hand bearbeitete Zeilen bleiben erhalten, solange ihre Schnitte noch existieren.
    mutating func rebuild() {
        let kept = rows.filter(\.hasOverrides).map { r in (row: r, a: recordIn(r), b: recordOut(r)) }

        struct Piece { var event: EDLEvent; var track: Int; var order: Int }
        var pieces: [Piece] = []
        var audioClips: [AudioClip] = []
        var order = 0
        var end = 0
        for item in sources {
            for e in item.edl.events {
                order += 1
                if let vt = e.videoTrack {
                    end = max(end, e.recordOut)
                    let name = e.displayName
                    if rule(for: name)?.ignore == true || rule(for: e.reel)?.ignore == true { continue }
                    guard e.recordOut > e.recordIn else { continue }
                    pieces.append(Piece(event: e, track: item.track ?? vt, order: order))
                }
                let c = e.channel.uppercased()
                if c.hasPrefix("A") || c == "B" {
                    if e.recordOut > e.recordIn {
                        audioClips.append(AudioClip(name: e.displayName, recordIn: e.recordIn,
                                                    recordOut: e.recordOut, sourceIn: e.sourceIn))
                    }
                }
            }
        }

        // Sichtbares Bild: höhere Spur gewinnt; auf derselben Spur das später beginnende (Überlagerung).
        let bounds = Array(Set(pieces.flatMap { [$0.event.recordIn, $0.event.recordOut] })).sorted()
        var result: [Shot] = []
        for (a, b) in zip(bounds, bounds.dropFirst()) {
            var best: Piece?
            for p in pieces where p.event.recordIn <= a && p.event.recordOut >= b {
                if let cur = best {
                    let better = p.track > cur.track
                        || (p.track == cur.track && (p.event.recordIn > cur.event.recordIn
                            || (p.event.recordIn == cur.event.recordIn && p.order > cur.order)))
                    if better { best = p }
                } else {
                    best = p
                }
            }
            guard let w = best else { continue }   // Schwarz / Lücke
            let e = w.event
            let src = e.sourceIn + (a - e.recordIn)
            if var last = result.last, last.reel == e.reel, last.name == e.displayName, last.track == w.track,
               last.recordOut == a, last.sourceIn + (a - last.recordIn) == src {
                last.recordOut = b
                result[result.count - 1] = last
            } else {
                result.append(Shot(name: e.displayName, reel: e.reel, track: w.track,
                                   recordIn: a, recordOut: b, sourceIn: src))
            }
        }

        shots = result
        programEnd = end
        var seen = Set<String>()
        audio = audioClips.filter { seen.insert("\($0.name)|\($0.recordIn)|\($0.sourceIn)").inserted }
            .sorted { $0.recordIn < $1.recordIn }
        if recordStart < 0 {
            let first = shots.first?.recordIn ?? 0
            recordStart = (first / (3600 * fps)) * 3600 * fps   // auf volle Stunde, z. B. 01:00:00:00
        }

        // Bearbeitete Zeilen wieder einsetzen
        var restored: [Row] = []
        for k in kept {
            guard let i = shots.firstIndex(where: { $0.recordIn == k.a }),
                  let j = shots.lastIndex(where: { $0.recordOut == k.b }), i <= j else { continue }
            var r = k.row
            r.first = i
            r.last = j
            restored.append(r)
        }
        rows = restored
        regroup()
    }

    // MARK: Zeilen bilden

    /// Schlüssel, nach dem benachbarte Shots automatisch zu einer Zeile zusammengefasst werden.
    private func groupKey(_ s: Shot) -> String {
        let c = category(of: s)
        if let r = rule(for: s.name), !r.motiv.isEmpty { return "\(c.id)|m:\(r.motiv.lowercased())" }
        switch groupMode {
        case .clip: return "\(c.id)|n:\(s.name.lowercased())"
        case .quelle: return "\(c.id)"
        }
    }

    /// Fasst benachbarte Shots gleicher Materialart und gleicher Beschreibung zusammen.
    /// Von Hand bearbeitete Zeilen bleiben erhalten.
    mutating func regroup() {
        let manual = rows.filter(\.hasOverrides)
        var newRows: [Row] = []
        var i = 0
        while i < shots.count {
            if let m = manual.first(where: { $0.first == i }), m.last < shots.count {
                newRows.append(m)
                i = m.last + 1
                continue
            }
            var j = i
            let key = groupKey(shots[i])
            while j + 1 < shots.count, manual.first(where: { $0.first == j + 1 }) == nil,
                  groupKey(shots[j + 1]) == key, shots[j + 1].recordIn == shots[j].recordOut {
                j += 1
            }
            newRows.append(Row(first: i, last: j))
            i = j + 1
        }

        // Ganz kurze automatische Zeilen (z. B. Blitzschnitte) an die vorige Zeile gleicher Quelle hängen
        let minFrames = minSeconds * fps
        var out: [Row] = []
        for r in newRows {
            let short = recordOut(r) - recordIn(r) < minFrames
            if short, !r.hasOverrides, let prev = out.last, !prev.motivSet,
               category(of: prev).id == category(of: r).id, recordOut(prev) == recordIn(r) {
                out[out.count - 1].last = r.last
            } else {
                out.append(r)
            }
        }
        rows = out
    }

    /// Mehrere aufeinanderfolgende Zeilen zu einer zusammenfassen. Angaben der ersten bleiben.
    mutating func merge(_ ids: Set<UUID>) {
        let idx = rows.indices.filter { ids.contains(rows[$0].id) }
        guard let lo = idx.min(), let hi = idx.max(), lo < hi else { return }
        var merged = rows[lo]
        merged.last = rows[hi].last
        merged.merged = true
        rows.replaceSubrange(lo...hi, with: [merged])
    }

    /// Zeilen wieder in einzelne Shots aufteilen.
    mutating func split(_ ids: Set<UUID>) {
        var out: [Row] = []
        for r in rows {
            if ids.contains(r.id), r.last > r.first {
                for k in r.first...r.last {
                    var n = r
                    n.id = UUID()
                    n.first = k
                    n.last = k
                    n.motiv = nil
                    n.merged = false
                    out.append(n)
                }
            } else {
                out.append(r)
            }
        }
        rows = out
    }

    /// Ton-Stücke, die im Bereich einer Zeile liegen (für Transkript-Text).
    func audio(in row: Row) -> [AudioClip] {
        let a = recordIn(row), b = recordOut(row)
        return audio.filter { $0.recordOut > a && $0.recordIn < b }
    }
}
