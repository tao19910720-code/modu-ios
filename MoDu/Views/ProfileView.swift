import UIKit
import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var showExport = false

    private var cachedChapters: Int {
        store.books.reduce(0) { $0 + $1.chapters.filter { $1.content != nil }.count }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 16) {
                        Image(systemName: "book.pages.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("墨读").font(.title3.bold())
                            Text("书架 \(store.books.count) 本 · 书源 \(store.sources.count) 个 · 已缓存 \(cachedChapters) 章")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                }
                Section("阅读") {
                    Label("阅读统计", systemImage: "chart.bar")
                    Label("字体管理", systemImage: "textformat")
                    Label("听书（V2）", systemImage: "headphones")
                        .foregroundStyle(.secondary)
                }
                Section("数据") {
                    Button { showExport = true } label: {
                        Label("导出书源 JSON", systemImage: "square.and.arrow.up")
                    }
                    Label("WebDAV 同步（V2）", systemImage: "icloud")
                        .foregroundStyle(.secondary)
                    Button(role: .destructive) {
                        store.searchHistory = []
                    } label: {
                        Label("清空搜索历史", systemImage: "trash")
                    }
                }
                Section {
                    Text("墨读不内置任何书源，内容来自用户自行导入的书源。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("我的")
            .sheet(isPresented: $showExport) {
                NavigationStack {
                    ScrollView {
                        Text(store.exportSourcesJSON())
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                    .navigationTitle("书源 JSON")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("复制") { UIPasteboard.general.string = store.exportSourcesJSON() }
                        }
                    }
                }
            }
        }
    }
}
