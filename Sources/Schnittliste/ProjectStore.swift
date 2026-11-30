import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class ProjectStore: ObservableObject {
    @Published var project = Project() { didSet { dirty = true } }
    @Published var fileURL: URL?
    @Published var dirty = false
    @Published var selection = Set<UUID>()
    @Published var transcripts = TranscriptLibrary.load()
    @Published var error: String?
    @Published var showSettings = false
    /// EDL-Dateien, die gerade importiert werden (Fenster zur Spur-Zuordnung)
    @Published var pendingImport: [PendingEDL] = []

    struct PendingEDL: Identifiable {
        let id = UUID()
        var url: URL
        var edl: EDL
        /// 0 = Spuren wie in der EDL
        var track: Int
    }

    static let fileExtension = "schnittliste"

    var windowTitle: String {
        let name = fileURL?.deletingPathExtension().lastPathComponent ?? "Neue Schnittliste"
        return dirty ? "\(name) – bearbeitet" : name
    }

    var selectedRows: [Row] { project.rows.filter { selection.contains($0.id) } }

    // MARK: - Zeilen bearbeiten

    func update(_ id: UUID, _ change: (inout Row) -> Void) {
        guard let i = project.rows.firstIndex(where: { $0.id == id }) else { return }
        change(&project.rows[i])
    }

    func binding(_ id: UUID, _ key: WritableKeyPath<Row, String?>, fallback: @escaping () -> String) -> Binding<String> {
        Binding(
            get: { [weak self] in self?.project.rows.first { $0.id == id }?[keyPath: key] ?? fallback() },
            set: { [weak self] v in self?.update(id) { $0[keyPath: key] = v } }
        )
    }

    func mergeSelection() {
        project.merge(selection)
        selection = Set(project.rows.filter { r in selection.contains(r.id) }.map(\.id))
    }

    func splitSelection() {
        let before = Set(project.rows.map(\.id))
        project.split(selection)
        selection = Set(project.rows.map(\.id)).subtracting(before)
    }

    /// Beschreibung, Materialart und Herkunft einer Zeile als Regel für alle Clips mit diesem Namen speichern.
    func applyToClip(_ row: Row) {
        guard let shot = project.shots(of: row).first else { return }
        let name = shot.name
        var rule = project.rules.first { $0.pattern.caseInsensitiveCompare(name) == .orderedSame }
            ?? ClipRule(pattern: name)
        rule.motiv = project.motiv(row, transcripts: transcripts)
        rule.herkunft = project.herkunft(row, transcripts: transcripts)
        rule.categoryID = project.category(of: row).id
        if let i = project.rules.firstIndex(where: { $0.id == rule.id }) {
            project.rules[i] = rule
        } else {
            // genaue Clip-Regeln vor allgemeine Muster stellen
            project.rules.insert(rule, at: 0)
        }
        // Einzelangaben bei allen Zeilen dieses Clips entfernen, damit die Regel greift
        for i in project.rows.indices where project.shots(of: project.rows[i]).first?.name == name {
            project.rows[i].motiv = nil
            project.rows[i].herkunft = nil
            project.rows[i].categoryID = nil
        }
        project.regroup()
    }

    func rebuild() {
        project.rebuild()
        selection = []
    }

    // MARK: - Datei

    func newProject() {
        guard confirmDiscard() else { return }
        project = Project()
        fileURL = nil
        selection = []
        dirty = false
    }

    func open() {
        guard confirmDiscard() else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: Self.fileExtension) ?? .json, .json]
        panel.prompt = "Öffnen"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url)
    }

    func open(_ url: URL) {
        do {
            project = try JSONDecoder().decode(Project.self, from: Data(contentsOf: url))
            fileURL = url
            selection = []
            dirty = false
        } catch {
            self.error = "Die Schnittliste konnte nicht geöffnet werden: \(error.localizedDescription)"
        }
    }

    @discardableResult
    func save(as: Bool = false) -> Bool {
        var url = fileURL
        if url == nil || `as` {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [UTType(filenameExtension: Self.fileExtension) ?? .json]
            panel.nameFieldStringValue = suggestedName + "." + Self.fileExtension
            guard panel.runModal() == .OK, let u = panel.url else { return false }
            url = u
        }
        guard let url else { return false }
        do {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            try enc.encode(project).write(to: url, options: .atomic)
            fileURL = url
            dirty = false
            return true
        } catch {
            self.error = "Speichern fehlgeschlagen: \(error.localizedDescription)"
            return false
        }
    }

    private var suggestedName: String {
        let t = project.header.titel.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? "Schnittliste" : "Schnittliste_\(t)"
    }

    private func confirmDiscard() -> Bool {
        guard dirty, !project.rows.isEmpty else { return true }
        let alert = NSAlert()
        alert.messageText = "Änderungen sichern?"
        alert.informativeText = "Die aktuelle Schnittliste wurde noch nicht gesichert."
        alert.addButton(withTitle: "Sichern")
        alert.addButton(withTitle: "Abbrechen")
        alert.addButton(withTitle: "Nicht sichern")
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    // MARK: - EDL

    func chooseEDLs() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [UTType(filenameExtension: "edl") ?? .plainText, .plainText]
        panel.prompt = "Laden"
        panel.message = "Eine EDL mit allen Spuren – oder je Videospur eine eigene EDL."
        guard panel.runModal() == .OK else { return }
        loadEDLs(panel.urls)
    }

    func loadEDLs(_ urls: [URL]) {
        var list: [PendingEDL] = []
        for (i, url) in urls.enumerated() {
            do {
                let edl = try EDL.load(url, fps: project.fps)
                // mehrere Dateien: der Reihe nach V1, V2, V3 vorschlagen
                list.append(PendingEDL(url: url, edl: edl, track: urls.count > 1 ? min(i + 1, 3) : 0))
            } catch {
                self.error = "\(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
        if !list.isEmpty { pendingImport = list }
    }

    func finishImport() {
        // mit der im Fenster gewählten Bildrate neu einlesen
        let fps = project.fps
        let sources = pendingImport.map {
            EDLSource(name: $0.url.lastPathComponent, edl: (try? EDL.load($0.url, fps: fps)) ?? $0.edl,
                      track: $0.track == 0 ? nil : $0.track)
        }
        pendingImport = []
        project.importEDLs(sources)
        if project.header.titel.isEmpty, let t = sources.first?.edl.title, !t.isEmpty {
            project.header.titel = t
        }
        selection = []
    }

    // MARK: - Export

    func exportExcel() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "xlsx") ?? .data]
        panel.nameFieldStringValue = suggestedName + ".xlsx"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try XLSXExport.data(project: project, transcripts: transcripts).write(to: url, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            self.error = "Export fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    func reloadTranscripts() { transcripts = TranscriptLibrary.load() }
}
