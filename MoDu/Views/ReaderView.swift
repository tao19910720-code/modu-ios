import SwiftUI

enum ReaderTheme: String, CaseIterable {
    case paper = "纸黄", green = "护眼", night = "夜间", white = "纯白"
    var background: Color {
        switch self {
        case .paper: return Color(red: 0.96, green: 0.92, blue: 0.84)
        case .green: return Color(red: 0.85, green: 0.92, blue: 0.85)
        case .night: return Color(red: 0.08, green: 0.08, blue: 0.10)
        case .white: return .white
        }
    }
    var foreground: Color { self == .night ? Color(white: 0.75) : Color(white: 0.15) }
}

struct ReaderView: View {
    @EnvironmentObject private var store: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State var book: Book
    @State private var chapterIndex = 0
    @State private var content = ""
    @State private var loading = false
    @State private var showControls = false
    @State private var showTOC = false
    @AppStorage("readerFontSize") private var fontSize = 19.0
    @AppStorage("readerLineSpacing") private var lineSpacing = 8.0
    @AppStorage("readerTheme") private var themeRaw = ReaderTheme.paper.rawValue

    private var theme: ReaderTheme { ReaderTheme(rawValue: themeRaw) ?? .paper }
    private var chapterTitle: String {
        book.chapters.indices.contains(chapterIndex) ? book.chapters[chapterIndex].title : book.title
    }

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(chapterTitle)
                        .font(.system(size: fontSize + 4, weight: .bold, design: .serif))
                    if loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                    } else {
                        Text(content.isEmpty ? "暂无正文。导入书源并从发现页加入的书，会自动抓取目录和正文。" : content)
                            .font(.system(size: fontSize, design: .serif))
                            .lineSpacing(lineSpacing)
                            .textSelection(.enabled)
                    }
                    HStack {
                        Button("上一章") { go(to: chapterIndex - 1) }
                            .disabled(chapterIndex <= 0)
                        Spacer()
                        Button("目录") { showTOC = true }
                        Spacer()
                        Button("下一章") { go(to: chapterIndex + 1) }
                            .disabled(chapterIndex >= book.chapters.count - 1)
                    }
                    .font(.subheadline)
                    .padding(.vertical, 24)
                }
                .foregroundStyle(theme.foreground)
                .padding(.horizontal, 22)
                .padding(.vertical, 16)
            }
            .onTapGesture { withAnimation { showControls.toggle() } }

            if showControls { controlBars }
        }
        .statusBarHidden(!showControls)
        .task { await prepare() }
        .sheet(isPresented: $showTOC) {
            NavigationStack {
                List(Array(book.chapters.enumerated()), id: \.offset) { index, chapter in
                    Button {
                        showTOC = false
                        go(to: index)
                    } label: {
                        HStack {
                            Text(chapter.title)
                                .foregroundStyle(index == chapterIndex ? .orange : .primary)
                            Spacer()
                            if chapter.content != nil {
                                Image(systemName: "arrow.down.circle.fill")
                                    .foregroundStyle(.green).font(.caption)
                            }
                        }
                    }
                }
                .navigationTitle("目录（\(book.chapters.count) 章）")
                .navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var controlBars: some View {
        VStack {
            HStack {
                Button { dismiss() } label: { Image(systemName: "chevron.left") }
                Text(book.title).font(.headline).lineLimit(1)
                Spacer()
                Text(book.sourceName.isEmpty ? "本地" : book.sourceName)
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
            .background(.ultraThinMaterial)

            Spacer()

            VStack(spacing: 14) {
                HStack(spacing: 16) {
                    Text("字号")
                    Button("A-") { fontSize = max(14, fontSize - 1) }
                    Slider(value: $fontSize, in: 14...28)
                    Button("A+") { fontSize = min(28, fontSize + 1) }
                }
                HStack(spacing: 16) {
                    Text("行距")
                    Slider(value: $lineSpacing, in: 2...16)
                }
                HStack(spacing: 12) {
                    ForEach(ReaderTheme.allCases, id: \.self) { item in
                        Button(item.rawValue) { themeRaw = item.rawValue }
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(item.background, in: Capsule())
                            .foregroundStyle(item.foreground)
                            .overlay(Capsule().stroke(
                                theme == item ? Color.orange : Color.gray.opacity(0.3), lineWidth: 1.5))
                    }
                }
            }
            .font(.subheadline)
            .padding()
            .background(.ultraThinMaterial)
        }
    }

    // MARK: 数据

    private func prepare() async {
        chapterIndex = min(book.progressChapter, max(book.chapters.count - 1, 0))
        if book.chapters.isEmpty, let source = store.source(named: book.sourceName) {
            loading = true
            if let chapters = try? await SourceEngine.fetchToc(book: book, source: source) {
                book.chapters = chapters
                book.latestChapter = chapters.last?.title ?? book.latestChapter
                store.updateBook(book)
            }
            loading = false
        }
        await loadChapter()
    }

    private func go(to index: Int) {
        guard book.chapters.indices.contains(index) else { return }
        chapterIndex = index
        Task { @MainActor in await loadChapter() }
    }

    private func loadChapter() async {
        guard book.chapters.indices.contains(chapterIndex) else { content = ""; return }
        book.progressChapter = chapterIndex
        store.updateBook(book)
        if let cached = book.chapters[chapterIndex].content {
            content = cached
            return
        }
        guard let source = store.source(named: book.sourceName) else { content = ""; return }
        loading = true
        defer { loading = false }
        do {
            let text = try await SourceEngine.fetchContent(
                chapter: book.chapters[chapterIndex], source: source)
            content = text
            book.chapters[chapterIndex].content = text   // 缓存，断网可读
            store.updateBook(book)
            prefetchNext(source: source)
        } catch {
            content = "正文加载失败：\(error.localizedDescription)\n\n可以到「书源」页检测该书源是否仍然有效。"
        }
    }

    private func prefetchNext(source: BookSource) {
        let next = chapterIndex + 1
        guard book.chapters.indices.contains(next),
              book.chapters[next].content == nil else { return }
        Task { @MainActor in
            if let text = try? await SourceEngine.fetchContent(
                chapter: book.chapters[next], source: source) {
                book.chapters[next].content = text
                store.updateBook(book)
            }
        }
    }
}
