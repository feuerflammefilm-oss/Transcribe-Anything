import Foundation

/// Schreibt die Schnittliste als Excel-Datei im Layout der ORF-Ausschnitt-Erfassung.
enum XLSXExport {
    // Stil-Nummern (Reihenfolge wie in cellXfs unten)
    enum S: Int {
        case plain = 0, title, label, labelBig, value, valueBig, date, time, head, timeHead, cell, cellTime, box, note, valueLeft
    }

    enum Value {
        case text(String)
        case number(Double)
        case empty
    }

    struct Cell { var ref: String; var value: Value; var style: S }

    static func data(project p: Project, transcripts: TranscriptLibrary?) throws -> Data {
        var cells: [Int: [Cell]] = [:]
        func put(_ ref: String, _ v: Value, _ s: S) {
            let row = Int(ref.drop(while: { $0.isLetter }))!
            cells[row, default: []].append(Cell(ref: ref, value: v, style: s))
        }
        func text(_ ref: String, _ s: String, _ st: S) { put(ref, s.isEmpty ? .empty : .text(s), st) }
        func box(_ refs: [String]) { refs.forEach { put($0, .empty, .box) } }
        let cols = ["A", "B", "C", "D", "E", "F", "G", "H", "I"]

        // Kopf
        box(cols.map { "\($0)1" })
        text("A2", "AUSSCHNITT-ERFASSUNG", .title); box(["B2", "C2", "D2", "E2", "F2", "G2"])
        text("H2", "DATUM:", .label); put("I2", .number(serial(p.header.datum)), .date)

        text("A3", "Titel:", .labelBig); box(["B3"])
        text("C3", p.header.titel, .valueBig); box(["D3", "E3", "F3", "G3"])
        text("H3", "SENDEDATUM:", .label)
        put("I3", p.header.sendedatum.map { .number(serial($0)) } ?? .empty, .date)

        text("A4", "Prod.Nummer:", .label); box(["B4", "C4"])
        text("D4", p.header.prodNummer, .value); box(["E4"])
        text("F4", "Material-Nummer:", .label); text("G4", p.header.materialNummer, .value)
        text("H4", "GESAMTLÄNGE:", .label); put("I4", .number(Double(p.totalLength) / 86400), .time)

        text("A5", "Produktionsart:", .label); box(["B5", "C5"])
        text("D5", "XX", .value); text("E5", p.header.produktionsart, .value)
        text("F5", "Eigenproduktionen/Auftragsproduktion/Koproduktion", .note); box(["G5"])
        text("H5", "alle Zeitangaben:  hh:mm:ss", .note); box(["I5"])

        text("A6", "Produzent:", .label); box(["B6", "C6"])
        text("D6", "XX", .value); text("E6", p.header.produzent, .value); box(["F6", "G6", "H6", "I6"])

        text("A7", "S-Verantwortl./ Redakteur:", .label); box(["B7", "C7"])
        text("D7", p.header.redakteur, .valueLeft); box(["E7", "F7", "G7", "H7", "I7"])

        text("A8", "Bearbeiter:", .label); box(["B8", "C8"])
        text("D8", p.header.bearbeiter, .valueLeft); box(["E8", "F8", "G8", "H8", "I8"])

        box(cols.map { "\($0)9" })

        for (c, h) in zip(cols, ["Nr.", "TC IN", "TC OUT", "LÄNGE", "MOTIV / BESCHREIBUNG", "QUELLE", "HERKUNFT", "URHEBER / LIZENZGEBER", "RECHTEUMFANG"]) {
            text("\(c)10", h, .head)
        }
        box(["A11"]); text("B11", "Gesamt-Sendelänge:", .timeHead); box(["C11"])
        let sum = p.rows.reduce(0) { $0 + p.length($1) }
        put("D11", .number(Double(sum) / 86400), .timeHead)
        box(["E11", "F11", "G11", "H11", "I11"])

        // Zeilen
        for (i, row) in p.rows.enumerated() {
            let r = 12 + i
            put("A\(r)", .number(Double(i + 1)), .cell)
            put("B\(r)", .number(Double(p.tcIn(row)) / 86400), .cellTime)
            put("C\(r)", .number(Double(p.tcOut(row)) / 86400), .cellTime)
            put("D\(r)", .number(Double(p.length(row)) / 86400), .cellTime)
            text("E\(r)", p.motiv(row, transcripts: transcripts), .cell)
            text("F\(r)", p.category(of: row).name, .cell)
            text("G\(r)", p.herkunft(row, transcripts: transcripts), .cell)
            text("H\(r)", p.urheber(row), .cell)
            text("I\(r)", p.rechte(row), .cell)
        }

        let heights: [Int: Double] = [1: 13.5, 2: 30, 3: 25.5, 4: 22.5, 5: 22.5, 6: 22.5, 7: 22.5, 8: 22.5, 9: 4.5, 10: 22, 11: 13]
        var sheetRows = ""
        for r in cells.keys.sorted() {
            let ht = heights[r] ?? 20
            sheetRows += "<row r=\"\(r)\" ht=\"\(ht)\" customHeight=\"1\">"
            for c in cells[r]!.sorted(by: { colIndex($0.ref) < colIndex($1.ref) }) {
                switch c.value {
                case .empty: sheetRows += "<c r=\"\(c.ref)\" s=\"\(c.style.rawValue)\"/>"
                case .number(let n): sheetRows += "<c r=\"\(c.ref)\" s=\"\(c.style.rawValue)\"><v>\(n)</v></c>"
                case .text(let t):
                    sheetRows += "<c r=\"\(c.ref)\" s=\"\(c.style.rawValue)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(x(t))</t></is></c>"
                }
            }
            sheetRows += "</row>"
        }

        let merges = ["A1:I1", "A2:G2", "A3:B3", "C3:G3", "A4:C4", "A5:C5", "F5:G5", "H5:I5", "A6:C6", "H6:I6",
                      "A7:C7", "D7:F7", "H7:I7", "A8:C8", "D8:F8", "H8:I8", "A9:I9", "B11:C11", "E11:I11"]
        let widths: [(Int, Double)] = [(1, 4.5), (2, 9.8), (3, 9.8), (4, 9.8), (5, 41.3), (6, 22.2), (7, 14.3), (8, 15.7), (9, 17.2)]

        let sheet = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheetPr><pageSetUpPr fitToPage="1"/></sheetPr><sheetViews><sheetView workbookViewId="0" zoomScale="125"><pane ySplit="11" topLeftCell="A12" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><sheetFormatPr defaultRowHeight="15"/><cols>\(widths.map { "<col min=\"\($0.0)\" max=\"\($0.0)\" width=\"\($0.1)\" customWidth=\"1\"/>" }.joined())</cols><sheetData>\(sheetRows)</sheetData><mergeCells count="\(merges.count)">\(merges.map { "<mergeCell ref=\"\($0)\"/>" }.joined())</mergeCells><printOptions horizontalCentered="1"/><pageMargins left="0.59" right="0.59" top="0.59" bottom="0.59" header="0.3" footer="0.3"/><pageSetup paperSize="9" orientation="landscape" fitToWidth="1" fitToHeight="0"/></worksheet>
        """

        let workbook = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Ausschnitterfassung" sheetId="1" r:id="rId1"/></sheets><definedNames><definedName name="_xlnm.Print_Titles" localSheetId="0">Ausschnitterfassung!$10:$10</definedName></definedNames></workbook>
        """
        let workbookRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>
        """
        let rels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>
        """
        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/></Types>
        """

        return try zip([
            ("[Content_Types].xml", contentTypes),
            ("_rels/.rels", rels),
            ("xl/workbook.xml", workbook),
            ("xl/_rels/workbook.xml.rels", workbookRels),
            ("xl/styles.xml", styles),
            ("xl/worksheets/sheet1.xml", sheet),
        ])
    }

    // MARK: - Formate

    /// Schriften: 0 Arial 10, 1 Arial 14 fett, 2 Arial 8 fett, 3 Arial 10 fett, 4 Arial 8
    /// Füllungen: 2 = grau (C0C0C0). Rahmen: 1 = dünn rundum.
    private static let styles = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="2"><numFmt numFmtId="164" formatCode="hh&quot;:&quot;mm&quot;:&quot;ss"/><numFmt numFmtId="165" formatCode="dd.mm.yyyy"/></numFmts><fonts count="5"><font><sz val="10"/><name val="Arial"/></font><font><b/><sz val="14"/><name val="Arial"/></font><font><b/><sz val="8"/><name val="Arial"/></font><font><b/><sz val="10"/><name val="Arial"/></font><font><sz val="8"/><name val="Arial"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FFC0C0C0"/><bgColor indexed="64"/></patternFill></fill></fills><borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border><border><left style="thin"/><right style="thin"/><top style="thin"/><bottom style="thin"/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="15">\
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>\
    <xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>\
    <xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="0" fontId="3" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center"/></xf>\
    <xf numFmtId="0" fontId="4" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="165" fontId="4" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>\
    <xf numFmtId="164" fontId="4" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>\
    <xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="164" fontId="2" fillId="2" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>\
    <xf numFmtId="0" fontId="4" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="164" fontId="4" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>\
    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>\
    <xf numFmtId="0" fontId="4" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf>\
    <xf numFmtId="0" fontId="4" fillId="0" borderId="1" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="left" vertical="center" wrapText="1"/></xf>\
    </cellXfs><cellStyles count="1"><cellStyle name="Standard" xfId="0" builtinId="0"/></cellStyles></styleSheet>
    """

    // MARK: - Hilfen

    private static func x(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func colIndex(_ ref: String) -> Int {
        ref.prefix(while: { $0.isLetter }).unicodeScalars.reduce(0) { $0 * 26 + Int($1.value) - 64 }
    }

    /// Excel-Datumswert (Tage seit 30.12.1899), nur das Kalenderdatum.
    private static func serial(_ date: Date) -> Double {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let local = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let base = cal.date(from: DateComponents(year: 1899, month: 12, day: 30))!
        let day = cal.date(from: local)!
        return (day.timeIntervalSince(base) / 86400).rounded()
    }

    private static func zip(_ files: [(String, String)]) throws -> Data {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("xlsx-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: dir) }
        for (path, content) in files {
            let url = dir.appendingPathComponent(path)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try content.write(to: url, atomically: true, encoding: .utf8)
        }
        let out = dir.appendingPathComponent("out.xlsx")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        p.currentDirectoryURL = dir
        p.arguments = ["-X", "-q", "-r", out.path, "[Content_Types].xml", "_rels", "xl"]
        try p.run()
        p.waitUntilExit()
        return try Data(contentsOf: out)
    }
}
