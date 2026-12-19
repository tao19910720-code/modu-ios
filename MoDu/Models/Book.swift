import Foundation

// MARK: - 书籍

struct Book: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var author: String = ""
    var coverURL: String = ""
    var intro: String = ""
    var sourceName: String = ""      // 来自哪个书源，空 = 本地书
    var bookURL: String = ""         // 详情页地址
    var tocURL: String = ""          // 目录页地址
    var latestChapter: String = ""
    var chapters: [Chapter] = []
    var progressChapter: Int = 0     // 读到第几章
    var progressPercent: Double = 0  // 章内进度 0~1
    var addedAt: Date = Date()
    var pinned: Bool = false
}

struct Chapter: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var url: String = ""
    var content: String? = nil       // 已缓存正文
}

// MARK: - 书源（字段命名兼容 Legado）

struct BookSource: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var bookSourceName: String
    var bookSourceUrl: String
    var bookSourceGroup: String? = nil
    var enabled: Bool = true
    var searchUrl: String? = nil     // 含 {{key}} / {{page}} 占位
    var header: String? = nil        // Legado 的自定义请求头，JSON 字符串
    var ruleSearch: SearchRule? = nil
    var ruleBookInfo: BookInfoRule? = nil
    var ruleToc: TocRule? = nil
    var ruleContent: ContentRule? = nil
    var lastCheckOK: Bool? = nil     // 最近一次有效性检测

    enum CodingKeys: String, CodingKey {
        case bookSourceName, bookSourceUrl, bookSourceGroup, enabled
        case searchUrl, header, ruleSearch, ruleBookInfo, ruleToc, ruleContent
    }

    init(bookSourceName: String, bookSourceUrl: String) {
        self.bookSourceName = bookSourceName
        self.bookSourceUrl = bookSourceUrl
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bookSourceName = try c.decode(String.self, forKey: .bookSourceName)
        // Legado 书源地址可能带 ##注释 后缀，请求前剥掉
        let rawUrl = try c.decode(String.self, forKey: .bookSourceUrl)
        bookSourceUrl = rawUrl.components(separatedBy: "##").first ?? rawUrl
        bookSourceGroup = try c.decodeIfPresent(String.self, forKey: .bookSourceGroup)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        searchUrl = try c.decodeIfPresent(String.self, forKey: .searchUrl)
        header = try c.decodeIfPresent(String.self, forKey: .header)
        ruleSearch = try c.decodeIfPresent(SearchRule.self, forKey: .ruleSearch)
        ruleBookInfo = try c.decodeIfPresent(BookInfoRule.self, forKey: .ruleBookInfo)
        ruleToc = try c.decodeIfPresent(TocRule.self, forKey: .ruleToc)
        ruleContent = try c.decodeIfPresent(ContentRule.self, forKey: .ruleContent)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(bookSourceName, forKey: .bookSourceName)
        try c.encode(bookSourceUrl, forKey: .bookSourceUrl)
        try c.encodeIfPresent(bookSourceGroup, forKey: .bookSourceGroup)
        try c.encode(enabled, forKey: .enabled)
        try c.encodeIfPresent(searchUrl, forKey: .searchUrl)
        try c.encodeIfPresent(header, forKey: .header)
        try c.encodeIfPresent(ruleSearch, forKey: .ruleSearch)
        try c.encodeIfPresent(ruleBookInfo, forKey: .ruleBookInfo)
        try c.encodeIfPresent(ruleToc, forKey: .ruleToc)
        try c.encodeIfPresent(ruleContent, forKey: .ruleContent)
    }
}

struct SearchRule: Codable, Hashable {
    var bookList: String? = nil
    var name: String? = nil
    var author: String? = nil
    var coverUrl: String? = nil
    var intro: String? = nil
    var bookUrl: String? = nil
}

struct BookInfoRule: Codable, Hashable {
    var name: String? = nil
    var author: String? = nil
    var coverUrl: String? = nil
    var intro: String? = nil
    var tocUrl: String? = nil
    var lastChapter: String? = nil
}

struct TocRule: Codable, Hashable {
    var chapterList: String? = nil
    var chapterName: String? = nil
    var chapterUrl: String? = nil
}

struct ContentRule: Codable, Hashable {
    var content: String? = nil
}
