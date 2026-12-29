import Foundation

struct Course: Codable, Equatable {
    var name: String
    var items: [Question]
    var points: [Point]? = nil

    var catalog: [Point] {
        var list = points ?? []
        var seen = Set(list.map(\.id))
        for item in items where !item.topic.isEmpty {
            let point = Point(topic: item.topic, chapter: item.chapter ?? "")
            if seen.insert(point.id).inserted { list.append(point) }
        }
        return list
    }

    mutating func save(_ point: Point, replacing old: Point?) -> Bool {
        guard !point.topic.isEmpty,
              !catalog.contains(where: { $0.id == point.id && $0.id != old?.id }) else { return false }
        var list = points ?? []
        if let old {
            for i in items.indices where items[i].pointID == old.id {
                items[i].topic = point.topic
                items[i].chapter = point.chapter
            }
            list.removeAll { $0.id == old.id }
        }
        list.append(point)
        points = list
        return true
    }
}

struct Point: Codable, Equatable, Identifiable {
    var topic: String
    var chapter: String = ""
    var keys: String = ""
    var note: String = ""
    var id: String { chapter + "\u{0}" + topic }
    var label: String { chapter.isEmpty ? topic : chapter + " · " + topic }
}

struct Question: Codable, Equatable {
    var kind, stem, answer, topic, keys: String
    var chapter: String? = nil
    var pointID: String { (chapter ?? "") + "\u{0}" + topic }
    var numbered: Bool {
        stem.components(separatedBy: .newlines).first?.contains(where: { $0.unicodeScalars.first?.properties.numericType == .decimal }) == true
    }
}

func clean(_ value: String) -> String {
    value.folding(options: [.widthInsensitive, .caseInsensitive], locale: Locale(identifier: "zh_CN"))
        .filter { $0.isLetter || $0.isNumber }
}

struct Match {
    var topic: String
    var rows: [Int]
    var clues: [String]
    var score: Int
    var point: Point? = nil
}

struct Index {
    let items: [Question]
    private let fields: [[String]]
    private let points: [Point]
    private let linked: [String: [Int]]
    init(_ items: [Question], points: [Point] = []) {
        self.points = points
        self.linked = Dictionary(grouping: items.indices, by: { items[$0].pointID })
        self.items = items
        fields = items.map { [clean($0.topic), clean($0.keys), clean($0.stem), clean($0.answer)] }
            + points.map { [clean($0.topic), clean($0.keys), clean($0.note), ""] }
    }

    func search(_ query: String, kind: String = "全部", numbers: Bool = false, chapter: String = "") -> [Int] {
        let terms = query.split(whereSeparator: { $0.isWhitespace }).map { clean(String($0)) }
        return items.indices.filter { i in
            (chapter.isEmpty || items[i].chapter == chapter) && (kind == "全部" || items[i].kind == kind) && (!numbers || items[i].numbered)
                && terms.allSatisfy { fields[i][2].contains($0) }
        }
    }

    func suggest(_ query: String) -> [Match] {
        let terms = query.split(whereSeparator: { $0.isWhitespace }).map { clean(String($0)) }.filter { !$0.isEmpty }
        guard !terms.isEmpty else { return [] }
        var groups: [String: Match] = [:]
        for i in fields.indices {
            var score = 0
            var clues: [String] = []
            for term in terms {
                let chars = Array(term)
                let parts = chars.count < 2 ? [term] : (1..<chars.count).map { String(chars[($0-1)...$0]) }
                for part in parts where !clues.contains(part) {
                    if let field = fields[i].firstIndex(where: { $0.contains(part) }) {
                        score += [9, 7, 5, 2][field]
                        clues.append(part)
                    }
                }
                if let field = fields[i].firstIndex(where: { $0.contains(term) }) {
                    score += [16, 12, 10, 3][field]
                } else if clues.isEmpty && chars.count >= 2 {
                    let loose = Set(chars.filter { !"的了是在和与为下列哪项".contains($0) && fields[i][2].contains($0) })
                    if loose.count >= 2 {
                        score += loose.count
                        clues += loose.sorted().map(String.init)
                    }
                }
            }
            guard score > 0 else { continue }
            let point = i < items.count ? nil : points[i - items.count]
            let topic = point?.topic ?? items[i].topic
            let id = topic.isEmpty ? "q\(i)" : "t" + (point?.id ?? items[i].pointID)
            if let existing = groups[id], existing.score >= score { continue }
            groups[id] = Match(topic: topic, rows: point == nil ? [i] : [], clues: clues, score: score)
        }
        for point in points {
            let key = "t" + point.id
            guard var hit = groups[key] else { continue }
            hit.point = point
            let first = hit.rows.first
            hit.rows += (linked[point.id] ?? []).filter { $0 != first }
            groups[key] = hit
        }
        for (id, hit) in groups where hit.point == nil && !hit.topic.isEmpty {
            guard let first = hit.rows.first else { continue }
            groups[id]?.rows += (linked[items[first].pointID] ?? []).filter { $0 != first }
        }
        return groups.values.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            let a = $0.rows.first ?? Int.max, b = $1.rows.first ?? Int.max
            if a != b { return a < b }
            return ($0.point?.id ?? "") < ($1.point?.id ?? "")
        }
    }
}
