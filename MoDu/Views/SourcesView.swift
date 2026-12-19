import UIKit
import SwiftUI

struct SourcesView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var showImport = false
    @State private var checking = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                if store.sources.isEmpty {
                    ContentUnavailableView("还没有书源",
                                           systemImage: "antenna.radiowaves.left.and.right",
                                           description: Text("点右上角 + ，粘贴书源 JSON 或输入书源地址导入。兼容安卓「阅读」的书源格式。"))
                }
                ForEach(store.sources) { source in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(source.bookSourceName).font(.headline)
                                if let ok = source.lastCheckOK {
                                    Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                                        .foregroundStyle(ok ? .green : .red)
                                        .font(.caption)
                                }
                            }
                            Text(source.bookSourceUrl)
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            if let group = source.bookSourceGroup, !group.isEmpty {
                                Text(group).font(.caption2)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(.orange.opacity(0.15), in: Capsule())
                            }
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { source.enabled },
                            set: { value in
                                if let index = store.sources.firstIndex(where: { $0.id == source.id }) {
                                    store.sources[index].enabled = value
                                }
                            }))
                            .labelsHidden()
                    }
                    .swipeActions {
                        Button(role: .destructive) { store.removeSource(source) } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle("书源")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        checkAll()
                    } label: {
                        if checking { ProgressView() } else { Text("检测") }
                    }
                    .disabled(store.sources.isEmpty || checking)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showImport = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showImport) { ImportSourceView() }
            .alert("提示", isPresented: .constant(message != nil)) {
                Button("好") { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private func checkAll() {
        checking = true
        Task { @MainActor in
            for source in store.sources {
                let ok = await SourceEngine.check(source: source)
                if let index = store.sources.firstIndex(where: { $0.id == source.id }) {
                    store.sources[index].lastCheckOK = ok
                }
            }
            checking = false
            let okCount = store.sources.filter { $0.lastCheckOK == true }.count
            message = "检测完成：\(okCount)/\(store.sources.count) 个书源可用"
        }
    }
}

struct ImportSourceView: View {
    @EnvironmentObject private var store: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0   // 0 粘贴 JSON，1 输入地址，2 手动新建
    @State private var jsonText = ""
    @State private var urlText = ""
    @State private var name = ""
    @State private var siteURL = ""
    @State private var searchURL = ""
    @State private var error: String?
    @State private var importing = false

    var body: some View {
        NavigationStack {
            Form {
                Picker("导入方式", selection: $mode) {
                    Text("粘贴 JSON").tag(0)
                    Text("输入地址").tag(1)
                    Text("手动新建").tag(2)
                }
                .pickerStyle(.segmented)

                switch mode {
                case 0:
                    Section("书源 JSON（兼容 Legado 格式）") {
                        TextEditor(text: $jsonText).frame(minHeight: 180).font(.caption.monospaced())
                        Button("从剪贴板粘贴") {
                            jsonText = UIPasteboard.general.string ?? ""
                        }
                    }
                case 1:
                    Section("书源文件地址") {
                        TextField("https://example.com/sources.json", text: $urlText)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                    }
                default:
                    Section("基本信息") {
                        TextField("书源名称", text: $name)
                        TextField("站点地址 https://…", text: $siteURL)
                            .textInputAutocapitalization(.never).keyboardType(.URL)
                        TextField("搜索地址，含 {{key}} 占位", text: $searchURL)
                            .textInputAutocapitalization(.never)
                    }
                    Section {
                        Text("手动新建只保存基本信息，搜索/目录/正文规则建议用 JSON 导入后在电脑上编辑。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }

                if let error {
                    Section { Text(error).foregroundStyle(.red).font(.caption) }
                }
            }
            .navigationTitle("添加书源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(importing ? "导入中…" : "导入") { doImport() }
                        .disabled(importing)
                }
            }
        }
    }

    private func doImport() {
        error = nil
        importing = true
        Task { @MainActor in
            do {
                switch mode {
                case 0:
                    _ = try store.importSources(jsonText: jsonText)
                case 1:
                    _ = try await store.importSources(from: urlText)
                default:
                    guard !name.isEmpty, !siteURL.isEmpty else {
                        throw NSError(domain: "MoDu", code: 1,
                                      userInfo: [NSLocalizedDescriptionKey: "名称和站点地址不能为空"])
                    }
                    var source = BookSource(bookSourceName: name, bookSourceUrl: siteURL)
                    source.searchUrl = searchURL.isEmpty ? nil : searchURL
                    _ = try store.importSources(jsonText: String(
                        data: JSONEncoder().encode([source]), encoding: .utf8) ?? "[]")
                }
                dismiss()
            } catch {
                self.error = "导入失败：\(error.localizedDescription)"
            }
            importing = false
        }
    }
}
