import Foundation

@MainActor
final class LibraryStore: ObservableObject {
    @Published var books: [Book] = [] { didSet { save() } }
    @Published var sources: [BookSource] = [] { didSet { save() } }
    @Published var searchHistory: [String] = [] { didSet { save() } }

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("modu-library.json")
    }

    private struct Snapshot: Codable {
        var books: [Book]
        var sources: [BookSource]
        var searchHistory: [String]
    }

    init() {
        load()
        if books.isEmpty && sources.isEmpty { seed() }
    }

    // MARK: 持久化

    private func save() {
        let snapshot = Snapshot(books: books, sources: sources, searchHistory: searchHistory)
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        books = snapshot.books
        sources = snapshot.sources
        searchHistory = snapshot.searchHistory
    }

    /// 首次启动：放一本公版示例书，书源为空（由用户自行导入）。
    private func seed() {
        books = [Book(
            title: "西游记",
            author: "吴承恩",
            intro: "公版示例书。导入书源后，可在「发现」里搜索任意小说加入书架。",
            latestChapter: "第三回 四海千山皆拱伏",
            chapters: [
                Chapter(title: "第一回 灵根育孕源流出", content: "　　诗曰：混沌未分天地乱，茫茫渺渺无人见。自从盘古破鸿蒙，开辟从兹清浊辨。\n\n　　盖闻天地之数，有十二万九千六百岁为一元。将一元分为十二会，乃子、丑、寅、卯、辰、巳、午、未、申、酉、戌、亥之十二支也。"),
                Chapter(title: "第二回 悟彻菩提真妙理", content: "　　话表美猴王得了姓名，怡然踊跃，对菩提前作礼启谢。那祖师即命大众引孙悟空出二门外，教他洒扫应对，进退周旋之节。众仙奉行而出。"),
                Chapter(title: "第三回 四海千山皆拱伏", content: "　　却说美猴王荣归故里，自剿了混世魔王，夺了一口大刀，逐日操演武艺，教小猴砍竹为标，削木为刀，治旗幡，打哨子，一进一退，安营下寨，顽耍多时。")
            ]
        )]
    }

    // MARK: 书架

    func addToShelf(_ book: Book) {
        guard !books.contains(where: { $0.title == book.title && $0.author == book.author }) else { return }
        books.insert(book, at: 0)
    }

    func removeBook(_ book: Book) { books.removeAll { $0.id == book.id } }

    func updateBook(_ book: Book) {
        guard let index = books.firstIndex(where: { $0.id == book.id }) else { return }
        books[index] = book
    }

    func source(named name: String) -> BookSource? {
        sources.first { $0.bookSourceName == name }
    }

    // MARK: 书源导入

    /// 从 JSON 文本导入（单个对象或数组，兼容 Legado 导出格式），返回导入数量。
    @discardableResult
    func importSources(jsonText: String) throws -> Int {
        let data = Data(jsonText.utf8)
        let decoder = JSONDecoder()
        let imported: [BookSource]
        if let array = try? decoder.decode([BookSource].self, from: data) {
            imported = array
        } else {
            imported = [try decoder.decode(BookSource.self, from: data)]
        }
        var count = 0
        for source in imported {
            if let index = sources.firstIndex(where: { $0.bookSourceUrl == source.bookSourceUrl }) {
                sources[index] = source
            } else {
                sources.append(source)
            }
            count += 1
        }
        return count
    }

    func importSources(from urlString: String) async throws -> Int {
        let text = try await SourceEngine.fetch(urlString)
        return try importSources(jsonText: text)
    }

    func removeSource(_ source: BookSource) { sources.removeAll { $0.id == source.id } }

    func exportSourcesJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(sources) else { return "[]" }
        return String(data: data, encoding: .utf8) ?? "[]"
    }
}
