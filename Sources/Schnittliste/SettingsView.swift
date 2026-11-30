import SwiftUI

/// Spuren (Materialarten) und Clip-Regeln.
struct SettingsView: View {
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @State private var startTC = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    section("Videospuren") {
                        Text("Jede Videospur steht für eine Materialart. Im Schnitt V1, V2, V3 so belegen – dann ordnet die Liste alles automatisch zu.")
                            .font(.callout).foregroundStyle(.secondary)
                        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                            GridRow {
                                Text("Spur"); Text("Quelle"); Text("Urheber / Lizenzgeber"); Text("Rechteumfang")
                            }
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            ForEach($store.project.categories) { $c in
                                GridRow {
                                    HStack(spacing: 5) {
                                        Circle().fill(TrackColors.color(c.track)).frame(width: 8, height: 8)
                                        Text("V\(c.track)").monospacedDigit()
                                    }
                                    TextField("", text: $c.name).frame(width: 150)
                                    TextField("", text: $c.urheber).frame(width: 190)
                                    TextField("", text: $c.rechte).frame(width: 190)
                                }
                            }
                        }
                        HStack {
                            Button("Spur hinzufügen") {
                                let n = (store.project.categories.map(\.track).max() ?? 0) + 1
                                store.project.categories.append(Category(track: n, name: "Spur \(n)", urheber: "", rechte: ""))
                            }
                            if store.project.categories.count > 1 {
                                Button("Letzte Spur entfernen") { store.project.categories.removeLast() }
                            }
                        }
                    }

                    section("Clip-Regeln") {
                        Text("Gelten für Clips, deren Name zum Muster passt (* = beliebig). Die erste passende Regel zählt. So lässt sich auch eine EDL mit nur einer Videospur sortieren, z. B. „NATURHIS_*“ → ORF-Archiv.")
                            .font(.callout).foregroundStyle(.secondary)
                        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                            GridRow {
                                Text("Muster"); Text("Weglassen"); Text("Quelle"); Text("Motiv / Beschreibung"); Text("Herkunft"); Text("")
                            }
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            ForEach($store.project.rules) { $r in
                                GridRow {
                                    TextField("z. B. NATURHIS_*", text: $r.pattern).frame(width: 170)
                                    Toggle("", isOn: $r.ignore).labelsHidden()
                                        .help("Clips komplett weglassen (Titel, Grafiken …)")
                                    Picker("", selection: $r.categoryID) {
                                        Text("nach Spur").tag(UUID?.none)
                                        ForEach(store.project.categories) { c in
                                            Text("V\(c.track) · \(c.name)").tag(UUID?.some(c.id))
                                        }
                                    }
                                    .labelsHidden().frame(width: 160).disabled(r.ignore)
                                    TextField("", text: $r.motiv).frame(width: 220).disabled(r.ignore)
                                    Picker("", selection: $r.herkunft) {
                                        Text("–").tag("")
                                        ForEach(Project.herkunftOptions, id: \.self) { Text($0).tag($0) }
                                    }
                                    .labelsHidden().frame(width: 130).disabled(r.ignore)
                                    Button {
                                        store.project.rules.removeAll { $0.id == r.id }
                                    } label: { Image(systemName: "minus.circle") }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                        Button("Regel hinzufügen") { store.project.rules.append(ClipRule(pattern: "")) }
                    }

                    section("Zusammenfassen & Zeit") {
                        HStack(spacing: 16) {
                            LabeledContent("Automatisch zusammenfassen") {
                                Picker("", selection: $store.project.groupMode) {
                                    ForEach(Project.GroupMode.allCases, id: \.self) { Text($0.title).tag($0) }
                                }
                                .labelsHidden()
                                .frame(width: 150)
                            }
                            .help("„gleiche Quelle“ fasst alles Aufeinanderfolgende einer Materialart zu einer Zeile zusammen – Clip-Regeln mit eigener Beschreibung trennen weiterhin.")
                            LabeledContent("Kürzer als") {
                                Stepper("\(store.project.minSeconds) s an vorige Zeile hängen",
                                        value: $store.project.minSeconds, in: 0...10)
                            }
                        }
                        HStack(spacing: 16) {
                            LabeledContent("Sendungsbeginn") {
                                TextField("01:00:00:00", text: $startTC)
                                    .frame(width: 110)
                                    .monospacedDigit()
                                    .onSubmit(applyStart)
                            }
                            .help("Timecode in der EDL, der in der Liste 00:00:00 ist.")
                            LabeledContent("Bildrate") {
                                Text("\(store.project.fps) fps").monospacedDigit()
                            }
                            .help("Wird beim Laden der EDL festgelegt.")
                        }
                    }
                }
                .padding(20)
            }
            Divider()
            HStack {
                Text("Nach dem Ändern von Regeln „Anwenden“ drücken. Von Hand bearbeitete Zeilen bleiben erhalten.")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Anwenden") { applyStart(); store.rebuild() }
                Button("Fertig") { applyStart(); store.rebuild(); dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 940, height: 640)
        .onAppear { startTC = TC.string(store.project.recordStart, fps: store.project.fps) }
    }

    private func applyStart() {
        if let f = TC.frames(startTC, fps: store.project.fps) { store.project.recordStart = f }
        startTC = TC.string(store.project.recordStart, fps: store.project.fps)
    }

    @ViewBuilder
    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title3.weight(.semibold))
            content()
        }
    }
}

/// Zuordnung der geladenen EDLs zu Videospuren.
struct ImportSheet: View {
    @EnvironmentObject var store: ProjectStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("EDL laden").font(.title2.weight(.semibold))
            Text("Enthält eine EDL schon V1/V2/V3, „wie in der EDL“ lassen. Bei einer EDL pro Spur hier die Spur wählen.")
                .foregroundStyle(.secondary)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                ForEach($store.pendingImport) { $item in
                    GridRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                            Text(summary(item.edl)).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(width: 300, alignment: .leading)
                        Picker("", selection: $item.track) {
                            Text("wie in der EDL").tag(0)
                            ForEach(store.project.categories) { c in
                                Text("V\(c.track) · \(c.name)").tag(c.track)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 200)
                    }
                }
            }
            LabeledContent("Bildrate") {
                Picker("", selection: $store.project.fps) {
                    ForEach([24, 25, 30, 50, 60], id: \.self) { Text("\($0) fps").tag($0) }
                }
                .labelsHidden()
                .frame(width: 100)
            }
            if !store.project.rows.isEmpty {
                Text("Die bisherige Liste wird ersetzt. Kopfdaten, Spuren und Regeln bleiben.")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button("Abbrechen") { store.pendingImport = [] }
                    .keyboardShortcut(.cancelAction)
                Button("Laden") { store.finishImport() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 600)
    }

    private func summary(_ edl: EDL) -> String {
        let tracks = Set(edl.events.compactMap(\.videoTrack)).sorted().map { "V\($0)" }.joined(separator: ", ")
        return "\(edl.events.count) Ereignisse · Videospuren: \(tracks.isEmpty ? "keine" : tracks)"
    }
}
