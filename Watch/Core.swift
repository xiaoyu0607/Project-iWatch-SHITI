import Foundation

struct Course: Codable, Equatable {
    var name: String
    var items: [Question]
}

struct Question: Codable, Equatable {
    var kind, stem, answer, topic, keys: String
    var chapter: String? = nil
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
}

struct Index {
    let items: [Question]
    private let fields: [[String]]
    init(_ items: [Question]) {
        self.items = items
        fields = items.map { [clean($0.topic), clean($0.keys), clean($0.stem), clean($0.answer)] }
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
        for i in items.indices {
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
            let topic = items[i].topic
            let id = topic.isEmpty ? "q\(i)" : "t" + (items[i].chapter ?? "") + "\u{0}" + topic
            if var hit = groups[id] {
                if score > hit.score {
                    hit.rows.insert(i, at: 0)
                    hit.score = score
                    hit.clues = clues
                } else { hit.rows.append(i) }
                groups[id] = hit
            } else { groups[id] = Match(topic: topic, rows: [i], clues: clues, score: score) }
        }
        return groups.values.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.rows[0] < $1.rows[0]
        }
    }
}
