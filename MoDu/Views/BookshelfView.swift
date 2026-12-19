import SwiftUI

struct BookshelfView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var gridMode = true
    @State private var readingBook: Book?

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 16)]

    var body: some View {
        NavigationStack {
            ScrollView {
                if store.books.isEmpty {
                    ContentUnavailableView("书架是空的",
                                           systemImage: "books.vertical",
                                           description: Text("先到「书源」导入书源，再去「发现」搜索小说"))
                        .padding(.top, 80)
                } else if gridMode {
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(sortedBooks) { book in
                            Button { readingBook = book } label: { gridCell(book) }
                                .buttonStyle(.plain)
                                .contextMenu { menu(for: book) }
                        }
                    }
                    .padding()
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(sortedBooks) { book in
                            Button { readingBook = book } label: { listCell(book) }
                                .buttonStyle(.plain)
                                .contextMenu { menu(for: book) }
                            Divider().padding(.leading, 76)
                        }
                    }
                }
            }
            .navigationTitle("书架")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        gridMode.toggle()
                    } label: {
                        Image(systemName: gridMode ? "list.bullet" : "square.grid.2x2")
                    }
                }
            }
            .fullScreenCover(item: $readingBook) { book in
                ReaderView(book: book)
            }
        }
    }

    private var sortedBooks: [Book] {
        store.books.sorted { ($0.pinned ? 1 : 0, $0.addedAt) > ($1.pinned ? 1 : 0, $1.addedAt) }
    }

    private func progressText(_ book: Book) -> String {
        if book.chapters.isEmpty { return book.latestChapter }
        let percent = Int(Double(book.progressChapter) / Double(max(book.chapters.count, 1)) * 100)
        return "已读 \(percent)%"
    }

    private func gridCell(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            BookCoverView(book: book)
            Text(book.title).font(.subheadline).lineLimit(1)
            Text(progressText(book)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func listCell(_ book: Book) -> some View {
        HStack(spacing: 12) {
            BookCoverView(book: book).frame(width: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title).font(.headline)
                Text("\(book.author) · \(book.sourceName.isEmpty ? "本地" : book.sourceName)")
                    .font(.caption).foregroundStyle(.secondary)
                Text(book.latestChapter).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(progressText(book)).font(.caption).foregroundStyle(.orange)
        }
        .padding(.horizontal).padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func menu(for book: Book) -> some View {
        Button {
            var copy = book; copy.pinned.toggle(); store.updateBook(copy)
        } label: { Label(book.pinned ? "取消置顶" : "置顶", systemImage: "pin") }
        Button(role: .destructive) {
            store.removeBook(book)
        } label: { Label("移出书架", systemImage: "trash") }
    }
}
