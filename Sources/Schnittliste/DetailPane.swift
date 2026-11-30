import SwiftUI

/// Rechte Seite: Angaben der ausgewählten Zeile, enthaltene Clips und gesprochener Text.
struct DetailPane: View {
    @EnvironmentObject var store: ProjectStore

    var body: some View {
        let rows = store.selectedRows
        Group {
            if rows.count == 1, let row = rows.first {
                RowDetail(row: row)
            } else if rows.count > 1 {
                MultiDetail(rows: rows)
            } else {
                VStack(spacing: 8) {
                    Text("Keine Zeile ausgewählt")
                        .font(.headline)
                    Text("Mehrere Zeilen mit ⇧ oder ⌘ auswählen und mit ⌘J zusammenfassen.")
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.secondary)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(.background)
    }
}

struct RowDetail: View {
    @EnvironmentObject var store: ProjectStore
    let row: Row

    var body: some View {
        let p = store.project
        let nr = (p.rows.firstIndex { $0.id == row.id } ?? 0) + 1
        let shots = Array(p.shots(of: row))
        let spoken = store.transcripts.spoken(in: row, project: p)
        let category = p.category(of: row)

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Zeile \(nr)").font(.title3.weight(.semibold))
                    Text("\(hms(p.tcIn(row))) – \(hms(p.tcOut(row)))  ·  \(hms(p.length(row)))")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                Field("Motiv / Beschreibung") {
                    TextField("", text: store.binding(row.id, \.motiv) { p.motiv(row, transcripts: store.transcripts) },
                              axis: .vertical)
                        .lineLimit(2...5)
                }

                Field("Quelle") {
                    Picker("", selection: Binding(
                        get: { row.categoryID ?? UUID(uuidString: "00000000-0000-0000-0000-000000000000")! },
                        set: { id in store.update(row.id) { $0.categoryID = p.category(id) == nil ? nil : id } })) {
                        Text("Nach Spur (\(category.name))").tag(UUID(uuidString: "00000000-0000-0000-0000-000000000000")!)
                        Divider()
                        ForEach(p.categories) { c in
                            Text("V\(c.track) · \(c.name)").tag(c.id)
                        }
                    }
                    .labelsHidden()
                }

                Field("Herkunft") {
                    HStack {
                        TextField("", text: store.binding(row.id, \.herkunft) { p.herkunft(row, transcripts: store.transcripts) })
                        Menu {
                            ForEach(Project.herkunftOptions, id: \.self) { h in
                                Button(h) { store.update(row.id) { $0.herkunft = h } }
                            }
                        } label: { Image(systemName: "chevron.down") }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }

                Field("Urheber / Lizenzgeber") {
                    TextField(category.urheber, text: store.binding(row.id, \.urheber) { category.urheber })
                }
                Field("Rechteumfang") {
                    TextField(category.rechte, text: store.binding(row.id, \.rechte) { category.rechte })
                }

                if let first = shots.first {
                    Button("Für alle Clips „\(first.name)“ übernehmen") { store.applyToClip(row) }
                        .help("Beschreibung, Quelle und Herkunft als Regel speichern – gilt dann überall, wo dieser Clip vorkommt.")
                }

                if !spoken.isEmpty {
                    Divider()
                    Text("Gesprochen").font(.headline)
                    ForEach(Array(spoken.enumerated()), id: \.offset) { _, part in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(part.speaker).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Text(part.text).textSelection(.enabled)
                        }
                    }
                }

                Divider()
                Text(shots.count == 1 ? "1 Clip" : "\(shots.count) Clips").font(.headline)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(shots.enumerated()), id: \.offset) { _, s in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("V\(s.track)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(TrackColors.color(s.track), in: RoundedRectangle(cornerRadius: 3))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.name).lineLimit(1).truncationMode(.middle)
                                Text("Quelle \(TC.string(s.sourceIn, fps: p.fps))  ·  \(TC.string(s.recordIn - p.recordStart, fps: p.fps)) – \(TC.string(s.recordOut - p.recordStart, fps: p.fps))")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MultiDetail: View {
    @EnvironmentObject var store: ProjectStore
    let rows: [Row]

    var body: some View {
        let p = store.project
        let total = rows.reduce(0) { $0 + p.length($1) }
        VStack(alignment: .leading, spacing: 14) {
            Text("\(rows.count) Zeilen ausgewählt").font(.title3.weight(.semibold))
            Text("zusammen \(hms(total))").monospacedDigit().foregroundStyle(.secondary)
            Button("Zu einer Zeile zusammenfassen") { store.mergeSelection() }
                .keyboardShortcut("j")
            Divider()
            Text("Quelle für alle setzen").font(.headline)
            ForEach(p.categories) { c in
                Button {
                    for r in rows { store.update(r.id) { $0.categoryID = c.id } }
                } label: {
                    HStack {
                        Circle().fill(TrackColors.color(c.track)).frame(width: 8, height: 8)
                        Text("V\(c.track) · \(c.name)")
                    }
                }
            }
            Text("Herkunft für alle setzen").font(.headline)
            Menu("Herkunft wählen") {
                ForEach(Project.herkunftOptions, id: \.self) { h in
                    Button(h) { for r in rows { store.update(r.id) { $0.herkunft = h } } }
                }
            }
            .fixedSize()
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Field<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content
        }
    }
}
