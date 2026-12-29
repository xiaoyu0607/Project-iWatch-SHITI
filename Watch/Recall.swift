import SwiftUI

@main
struct RecallApp: App {
    var body: some Scene {
        WindowGroup { Library() }
    }
}

private let kinds = ["选择","填空","判断","简答","其他"]

struct Library: View {
    @State private var courses: [Course] = []
    @State private var name = ""
    @State private var warning = ""
    @State private var ready = false
    private let file = URL.documentsDirectory.appendingPathComponent("courses.json")
    private var title: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                if !warning.isEmpty { Text(warning).foregroundStyle(.orange) }
                ForEach(courses.indices, id: \.self) { i in
                    NavigationLink {
                        CourseView(course: $courses[i])
                    } label: {
                        VStack(alignment: .leading) {
                            Text(courses[i].name)
                            Text("\(courses[i].items.count) 道题").font(.caption).foregroundStyle(.mint)
                        }
                    }
                }
                if ready {
                    Section("新建课程") {
                        TextField("课程名", text: $name)
                        Button("创建") {
                            courses.append(Course(name: title, items: []))
                            name = ""
                        }.disabled(title.isEmpty || courses.contains { $0.name == title })
                    }
                }
            }
            .navigationTitle("拾题")
        }
        .task {
            guard !ready else { return }
            do {
                let saved = FileManager.default.fileExists(atPath: file.path)
                guard let source = saved ? file : Bundle.main.url(forResource: "bank", withExtension: "json")
                else { throw CocoaError(.fileNoSuchFile) }
                courses = try JSONDecoder().decode([Course].self, from: Data(contentsOf: source))
                ready = true
            } catch { warning = "题库读取失败，请检查文件。" }
        }
        .onChange(of: courses) { _, updated in
            guard ready else { return }
            do {
                try JSONEncoder().encode(updated).write(to: file, options: .atomic)
                warning = ""
            } catch { warning = "保存失败，请检查可用空间。" }
        }
    }
}

struct CourseView: View {
    @Binding var course: Course
    var body: some View {
        List {
            ForEach([false,true], id: \.self) { associate in
                NavigationLink {
                    Lookup(course: $course, associate: associate)
                } label: {
                    Label(associate ? "联想知识点" : "查题库",
                          systemImage: associate ? "sparkles" : "magnifyingglass")
                    .foregroundStyle(associate ? Color.orange : Color.mint)
                }
            }
            NavigationLink("知识点库") { PointLibrary(course: $course) }
            NavigationLink {
                EditQuestion(course: $course, row: nil)
            } label: { Label("录入题目", systemImage: "plus") }
        }.navigationTitle(course.name)
    }
}

struct Lookup: View {
    @Binding var course: Course
    let associate: Bool
    @State private var query = ""
    @State private var kind = "全部"
    @State private var chapter = ""
    @State private var numbers = false
    @State private var index = Index([])
    @State private var limit = 10
    var body: some View {
        List {
            TextField(associate ? "几个字或关键词" : "搜题干", text: $query)
            if !query.isEmpty { Button("清空输入") { query = "" } }
            if associate {
                let matches = index.suggest(query)
                if clean(query).isEmpty {
                    Text("输入题里的几个字，多个词用空格隔开。未标注的题会显示为相似原题。")
                } else if matches.isEmpty { Text("没有匹配，试试更短的词。") }
                ForEach(matches.indices.prefix(limit), id: \.self) { j in
                    let hit = matches[j]
                    NavigationLink {
                        List {
                            if let point = hit.point, !point.note.isEmpty { Text(point.note) }
                            if hit.rows.isEmpty { Text("暂无关联题目").foregroundStyle(.secondary) }
                            ForEach(hit.rows, id: \.self) { i in questionLink(i) }
                        }.navigationTitle(hit.topic.isEmpty ? "相似原题" : hit.topic)
                    } label: {
                        VStack(alignment: .leading) {
                            Text("\(j+1) · " + (hit.topic.isEmpty ? "相似原题" : hit.topic))
                                .foregroundStyle(hit.topic.isEmpty ? Color.secondary : Color.orange)
                            if let point = hit.point, !point.chapter.isEmpty { Text(point.chapter).font(.caption2) }
                            if let point = hit.point, !point.note.isEmpty {
                                Text(point.note).lineLimit(2)
                            } else if let first = hit.rows.first {
                                Text(course.items[first].stem).lineLimit(2)
                            }
                            Text("命中 " + hit.clues.prefix(3).joined(separator: " · ") + " / \(hit.rows.count) 题")
                                .font(.caption2).foregroundStyle(.mint)
                        }
                    }
                }
                more(matches.count)
            } else {
                Picker("题型", selection: $kind) {
                    ForEach(["全部"] + kinds, id: \.self) { Text($0).tag($0) }
                }
                let chapters = Set(course.items.compactMap(\.chapter).filter { !$0.isEmpty }).sorted()
                if !chapters.isEmpty || !chapter.isEmpty {
                    Picker("章节", selection: $chapter) {
                        Text("全部章节").tag("")
                        ForEach(chapters, id: \.self) { Text($0).tag($0) }
                    }
                }
                Toggle("题干含数字", isOn: $numbers)
                let rows = index.search(query, kind: kind, numbers: numbers, chapter: chapter)
                Section("共 \(rows.count) 题") {
                    if rows.isEmpty { Text("请放宽筛选或录入题目。") }
                    ForEach(rows.prefix(limit), id: \.self) { i in questionLink(i) }
                    more(rows.count)
                }
            }
        }
        .navigationTitle(associate ? "联想" : "题库")
        .onChange(of: course, initial: true) { _, value in index = Index(value.items, points: value.catalog) }
        .onChange(of: query) { _, _ in limit = 10 }
    }

    @ViewBuilder private func more(_ count: Int) -> some View {
        if count > limit { Button("显示更多") { limit += 10 } }
    }
    private func questionLink(_ i: Int) -> some View {
        NavigationLink {
            Detail(course: $course, row: i)
        } label: { Text(course.items[i].stem).lineLimit(3) }
    }
}

struct Detail: View {
    @Binding var course: Course
    let row: Int
    @State private var reveal = false
    var body: some View {
        let item = course.items[row]
        List {
            if let name = item.chapter, !name.isEmpty { Text(name).font(.caption) }
            if !item.topic.isEmpty { Text(item.topic).foregroundStyle(.mint) }
            Text(item.stem)
            Button(reveal ? "隐藏答案" : "看答案") { reveal.toggle() }
            if reveal { Text(item.answer).foregroundStyle(.orange) }
            NavigationLink("编辑 / 补知识点") {
                EditQuestion(course: $course, row: row)
            }
        }.navigationTitle(item.kind)
    }
}

struct EditQuestion: View {
    @Binding var course: Course
    let row: Int?
    @Environment(\.dismiss) private var dismiss
    @State private var loaded = false
    @State private var draft = Question(kind: "选择", stem: "", answer: "", topic: "", keys: "")
    var body: some View {
        Form {
            Picker("题型", selection: $draft.kind) {
                ForEach(kinds, id: \.self) { Text($0).tag($0) }
            }
            TextField("题干和选项", text: $draft.stem)
            TextField("答案", text: $draft.answer)
            if !course.catalog.isEmpty {
                NavigationLink("从知识点库选择") {
                    PointChooser(points: course.catalog, draft: $draft)
                }
            }
            TextField("章节（选填）", text: Binding(get: { draft.chapter ?? "" }, set: { draft.chapter = $0 }))
            TextField("知识点（选填）", text: $draft.topic)
            TextField("别名（选填）", text: $draft.keys)
            Button("保存") {
                draft.topic = draft.topic.trimmingCharacters(in: .whitespacesAndNewlines)
                if let row { course.items[row] = draft } else { course.items.append(draft) }
                dismiss()
            }.disabled([draft.stem, draft.answer].contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        }
        .onAppear { if let row, !loaded { draft = course.items[row]; loaded = true } }
        .navigationTitle("题目")
    }
}

struct PointLibrary: View {
    @Binding var course: Course
    @State private var query = ""
    var body: some View {
        List {
            NavigationLink("＋ 录入知识点") { PointEditor(course: $course, original: nil) }
            TextField("搜名称、别名或内容", text: $query)
            ForEach(course.catalog.filter { query.isEmpty || clean($0.label + $0.keys + $0.note).contains(clean(query)) }) { point in
                NavigationLink(point.label) {
                    List {
                        Text(point.note.isEmpty ? "待补充内容" : point.note)
                        if !point.keys.isEmpty { Text(point.keys).foregroundStyle(.mint) }
                        NavigationLink("编辑知识点") { PointEditor(course: $course, original: point) }
                        Section("相关题目") {
                            ForEach(course.items.indices.filter { course.items[$0].pointID == point.id }, id: \.self) { i in
                                NavigationLink { Detail(course: $course, row: i) } label: {
                                    Text(course.items[i].stem).lineLimit(2)
                                }
                            }
                        }
                    }.navigationTitle(point.topic)
                }
            }
        }.navigationTitle("知识点库")
    }
}

struct PointEditor: View {
    @Binding var course: Course
    let original: Point?
    @State private var draft: Point
    @State private var duplicate = false
    @Environment(\.dismiss) private var dismiss

    init(course: Binding<Course>, original: Point?) {
        _course = course
        self.original = original
        _draft = State(initialValue: original ?? Point(topic: ""))
    }

    var body: some View {
        Form {
            TextField("知识点名称", text: $draft.topic)
            TextField("章节", text: $draft.chapter)
            TextField("别名 / 关键词", text: $draft.keys)
            TextField("定义、公式或要点", text: $draft.note)
            if duplicate { Text("请填写名称，并避免同章重名。").foregroundStyle(.orange) }
            Button("保存") {
                draft.topic = draft.topic.trimmingCharacters(in: .whitespacesAndNewlines)
                draft.chapter = draft.chapter.trimmingCharacters(in: .whitespacesAndNewlines)
                if course.save(draft, replacing: original) { dismiss() } else { duplicate = true }
            }
        }.navigationTitle("知识点")
    }
}

struct PointChooser: View {
    let points: [Point]
    @Binding var draft: Question
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        List(points) { point in
            Button(point.label) {
                draft.chapter = point.chapter
                draft.topic = point.topic
                dismiss()
            }
        }.navigationTitle("关联知识点")
    }
}
