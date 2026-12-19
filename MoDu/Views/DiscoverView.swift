import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var keyword = ""
    @State private var results: [Book] = []
    @State private var searching = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                if store.sources.filter(\.enabled).isEmpty {
                    Section {
                        Label("还没有启用的书源，先到「书源」页导入", systemImage: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                    }
                }
                if results.isEmpty && !store.searchHistory.isEmpty {
                    Section("搜索历史") {
                        ForEach(store.searchHistory, id: \.self) { word in
                            Button(word) { keyword = word; search() }
                        }
                    }
                }
                Section(results.isEmpty ? "" : "搜索结果（\(results.count)）") {
                    ForEach(results) { book in
                        HStack(spacing: 12) {
                            BookCoverView(book: book).frame(width: 44)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(book.title).font(.headline)
                                Text("\(book.author) · \(book.sourceName)")
                                    .font(.caption).foregroundStyle(.secondary)
                                if !book.intro.isEmpty {
                                    Text(book.intro).font(.caption)
                                        .foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                            Spacer()
                            Button(onShelf(book) ? "已在书架" : "加入书架") {
                                store.addToShelf(book)
                            }
                            .font(.caption)
                            .buttonStyle(.bordered)
                            .disabled(onShelf(book))
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("发现")
            .searchable(text: $keyword, prompt: "搜索书名或作者")
            .onSubmit(of: .search) { search() }
            .overlay { if searching { ProgressView("正在聚合搜索…") } }
            .alert("提示", isPresented: .constant(message != nil)) {
                Button("好") { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private func onShelf(_ book: Book) -> Bool {
        store.books.contains { $0.title == book.title && $0.author == book.author }
    }

    private func search() {
        let word = keyword.trimmingCharacters(in: .whitespaces)
        guard !word.isEmpty else { return }
        if !store.searchHistory.contains(word) {
            store.searchHistory.insert(word, at: 0)
            store.searchHistory = Array(store.searchHistory.prefix(20))
        }
        let enabled = store.sources.filter(\.enabled)
        guard !enabled.isEmpty else { message = "没有启用的书源"; return }
        searching = true
        results = []
        Task { @MainActor in
            // 多书源并发聚合，单个失败不影响其他
            await withTaskGroup(of: [Book].self) { group in
                for source in enabled {
                    group.addTask { (try? await SourceEngine.search(keyword: word, source: source)) ?? [] }
                }
                for await books in group {
                    results.append(contentsOf: books)
                }
            }
            // 同名同作者去重，保留先到的一条
            var seen = Set<String>()
            results = results.filter { seen.insert("\($0.title)|\($0.author)").inserted }
            searching = false
            if results.isEmpty { message = "没有搜到，换个关键词或检查书源是否有效" }
        }
    }
}
