import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            BookshelfView()
                .tabItem { Label("书架", systemImage: "books.vertical") }
            DiscoverView()
                .tabItem { Label("发现", systemImage: "magnifyingglass") }
            SourcesView()
                .tabItem { Label("书源", systemImage: "antenna.radiowaves.left.and.right") }
            ProfileView()
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
        }
        .tint(.orange)
    }
}

/// 无封面时用书名排版生成封面
struct BookCoverView: View {
    let book: Book
    var body: some View {
        ZStack {
            LinearGradient(colors: [.indigo, .purple.opacity(0.7)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 6) {
                Text(book.title)
                    .font(.system(.headline, design: .serif))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                if !book.author.isEmpty {
                    Text(book.author)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding(8)
            if !book.coverURL.isEmpty, let url = URL(string: book.coverURL) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: { Color.clear }
            }
        }
        .aspectRatio(3 / 4, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
    }
}
