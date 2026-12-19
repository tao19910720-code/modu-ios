import Foundation

/// 书源引擎：按规则抓取搜索结果、目录与正文。
/// V3 为轻量 HTML 解析（Legado 选择器链 + 正则净化 + JSONPath），
/// 支持真实书源常见的写法：`class.x@tag.a@text` 链式选择器、
/// `id.list@tag.dd@tag.a` 列表规则、`.0` 下标、POST 搜索、自定义请求头。
/// 复杂站点可在 RuleParser 处替换为 SwiftSoup 实现，接口不变。
enum SourceEngine {

    enum EngineError: LocalizedError {
        case badURL(String)
        case http(Int)
        case emptyRule(String)
        var errorDescription: String? {
            switch self {
            case .badURL(let u): return "地址无效：\(u)"
            case .http(let code): return "请求失败（HTTP \(code)）"
            case .emptyRule(let name): return "书源缺少\(name)规则"
            }
        }
    }

    // MARK: 网络

    static func fetch(_ urlString: String, base: String? = nil,
                      method: String = "GET", body: String? = nil,
                      headers: [String: String] = [:]) async throws -> String {
        let resolved = resolve(urlString, base: base)
        let url = URL(string: resolved)
            ?? resolved.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed)
                .flatMap { URL(string: $0) }
        guard let url else { throw EngineError.badURL(resolved) }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15",
                         forHTTPHeaderField: "User-Agent")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        if let body {
            request.httpBody = Data(body.utf8)
            if request.value(forHTTPHeaderField: "Content-Type") == nil {
                request.setValue("application/x-www-form-urlencoded",
                                 forHTTPHeaderField: "Content-Type")
            }
        }
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw EngineError.http(http.statusCode)
        }
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .init(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))))
            ?? ""
    }

    static func resolve(_ urlString: String, base: String?) -> String {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") { return trimmed }
        guard let base, let baseURL = URL(string: base),
              let joined = URL(string: trimmed, relativeTo: baseURL) else { return trimmed }
        return joined.absoluteString
    }

    /// Legado 书源的 header 字段是 JSON 字符串，如 {"User-Agent":"..."}
    static func sourceHeaders(_ source: BookSource) -> [String: String] {
        guard let header = source.header,
              let data = header.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return object.mapValues { "\($0)" }
    }

    // MARK: 搜索

    static func search(keyword: String, source: BookSource) async throws -> [Book] {
        guard let searchUrl = source.searchUrl, let rule = source.ruleSearch else {
            throw EngineError.emptyRule("搜索")
        }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let encoded = keyword.addingPercentEncoding(withAllowedCharacters: allowed) ?? keyword

        // Legado 的 searchUrl 可能带 ,{"method":"POST","body":"...","headers":{...}} 选项后缀
        var plainSearchUrl = searchUrl
        var method = "GET"
        var body: String? = nil
        var headers = sourceHeaders(source)
        if let range = searchUrl.range(of: ",{") {
            plainSearchUrl = String(searchUrl[..<range.lowerBound])
            let jsonText = "{" + String(searchUrl[range.upperBound...])
            if let data = jsonText.data(using: .utf8),
               let options = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                method = (options["method"] as? String ?? "GET").uppercased()
                body = options["body"] as? String
                if let extra = options["headers"] as? [String: Any] {
                    for (key, value) in extra { headers[key] = "\(value)" }
                } else if let extraText = options["headers"] as? String,
                          let extraData = extraText.data(using: .utf8),
                          let extra = try? JSONSerialization.jsonObject(with: extraData) as? [String: Any] {
                    for (key, value) in extra { headers[key] = "\(value)" }
                }
            }
        }
        let url = plainSearchUrl
            .replacingOccurrences(of: "{{key}}", with: encoded)
            .replacingOccurrences(of: "{{page}}", with: "1")
        let filledBody = body?
            .replacingOccurrences(of: "{{key}}", with: encoded)
            .replacingOccurrences(of: "{{page}}", with: "1")
        let html = try await fetch(url, base: source.bookSourceUrl,
                                   method: method, body: filledBody, headers: headers)
        let items = RuleParser.list(html: html, rule: rule.bookList)
        return items.compactMap { item in
            guard let name = RuleParser.first(html: item, rule: rule.name), !name.isEmpty else { return nil }
            return Book(
                title: name,
                author: RuleParser.first(html: item, rule: rule.author) ?? "",
                coverURL: resolve(RuleParser.first(html: item, rule: rule.coverUrl) ?? "", base: source.bookSourceUrl),
                intro: RuleParser.first(html: item, rule: rule.intro) ?? "",
                sourceName: source.bookSourceName,
                bookURL: resolve(RuleParser.first(html: item, rule: rule.bookUrl) ?? "", base: source.bookSourceUrl)
            )
        }
    }

    // MARK: 目录

    static func fetchToc(book: Book, source: BookSource) async throws -> [Chapter] {
        guard let rule = source.ruleToc else { throw EngineError.emptyRule("目录") }
        let headers = sourceHeaders(source)
        var tocURL = book.tocURL.isEmpty ? book.bookURL : book.tocURL
        if book.tocURL.isEmpty, let infoRule = source.ruleBookInfo, infoRule.tocUrl != nil {
            let infoHTML = try await fetch(book.bookURL, base: source.bookSourceUrl, headers: headers)
            if let found = RuleParser.first(html: infoHTML, rule: infoRule.tocUrl), !found.isEmpty {
                tocURL = resolve(found, base: source.bookSourceUrl)
            }
        }
        let html = try await fetch(tocURL, base: source.bookSourceUrl, headers: headers)
        let items = RuleParser.list(html: html, rule: rule.chapterList)
        return items.compactMap { item in
            guard let name = RuleParser.first(html: item, rule: rule.chapterName), !name.isEmpty else { return nil }
            let link = RuleParser.first(html: item, rule: rule.chapterUrl) ?? ""
            return Chapter(title: name, url: resolve(link, base: tocURL))
        }
    }

    // MARK: 正文

    static func fetchContent(chapter: Chapter, source: BookSource) async throws -> String {
        guard let rule = source.ruleContent?.content else { throw EngineError.emptyRule("正文") }
        let html = try await fetch(chapter.url, base: source.bookSourceUrl,
                                   headers: sourceHeaders(source))
        let raw = RuleParser.first(html: html, rule: rule) ?? ""
        return RuleParser.cleanText(raw)
    }

    // MARK: 有效性检测

    static func check(source: BookSource) async -> Bool {
        do {
            let results = try await search(keyword: "小说", source: source)
            return !results.isEmpty
        } catch {
            return false
        }
    }
}

// MARK: - 规则解析

enum RuleParser {

    private static let voidTags: Set<String> = [
        "img", "br", "hr", "input", "meta", "link",
        "area", "base", "col", "embed", "source", "track", "wbr"
    ]
    private static let knownTags: Set<String> = [
        "div", "span", "a", "p", "li", "ul", "ol", "dd", "dt", "td", "tr",
        "table", "img", "h1", "h2", "h3", "h4", "section", "article"
    ]

    /// 按列表规则切出条目 HTML 片段；无列表规则时整页作为一条。
    /// 列表规则可以是链式的，如 `id.list@tag.dd@tag.a`。
    static func list(html: String, rule: String?) -> [String] {
        guard let rule, !rule.isEmpty else { return [html] }
        if rule.hasPrefix("$.") { return jsonList(html: html, path: rule) }
        return elements(html: html, chain: chainSegments(rule))
    }

    /// 取规则命中的第一个值。
    static func first(html: String, rule: String?) -> String? {
        guard let rule, !rule.isEmpty else { return nil }
        let segments = rule.components(separatedBy: "##")
        var value = extract(html: html, rule: segments[0])
        var i = 1
        while i < segments.count {
            let pattern = segments[i]
            let replacement = i + 1 < segments.count ? segments[i + 1] : ""
            if let regex = try? NSRegularExpression(pattern: pattern) {
                value = regex.stringByReplacingMatches(
                    in: value, range: NSRange(value.startIndex..., in: value),
                    withTemplate: replacement)
            }
            i += 2
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func extract(html: String, rule: String) -> String {
        let trimmed = rule.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("$.") {
            return jsonValue(html: html, path: trimmed) ?? ""
        }
        var segments = chainSegments(trimmed)
        var attrName = "text"
        if segments.count > 1, let last = segments.last, !isSelectorSegment(last) {
            attrName = last
            segments.removeLast()
        }
        let element: String
        if segments.count == 1, !isSelectorSegment(segments[0]) {
            // 规则只有取值段（如目录条目已是 <a> 时的 chapterName: "text"）
            attrName = segments[0]
            element = html
        } else {
            guard let found = elements(html: html, chain: segments).first else { return "" }
            element = found
        }
        switch attrName {
        case "text", "ownText", "textNodes": return stripTags(element)
        case "html": return element
        default: return attribute(attrName, in: element) ?? ""
        }
    }

    /// 把规则拆成选择器链。支持 Legado 默认语法与简单的 @css: 写法。
    private static func chainSegments(_ rule: String) -> [String] {
        var text = rule.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("@css:") { text = String(text.dropFirst(5)) }
        if text.hasPrefix("css:") {
            let body = String(text.dropFirst(4))
            var attrSuffix: String? = nil
            var selectorPart = body
            if let atRange = body.range(of: "@", options: .backwards) {
                let tail = String(body[atRange.upperBound...])
                if !isSelectorSegment(tail) {
                    attrSuffix = tail
                    selectorPart = String(body[..<atRange.lowerBound])
                }
            }
            var chain: [String] = []
            for part in selectorPart.components(separatedBy: CharacterSet(charactersIn: "> "))
            where !part.isEmpty {
                if let hashRange = part.range(of: "#") {
                    chain.append("id." + String(part[hashRange.upperBound...]))
                } else if let dotRange = part.range(of: ".") {
                    chain.append("class." + String(part[dotRange.upperBound...]))
                } else {
                    chain.append("tag." + part)
                }
            }
            if let attrSuffix { chain.append(attrSuffix) }
            return chain
        }
        return text.components(separatedBy: "@").filter { !$0.isEmpty }
    }

    private static func isSelectorSegment(_ segment: String) -> Bool {
        let s = segment.trimmingCharacters(in: .whitespaces)
        let prefixes = ["class.", "id.", "tag.", "text.", "css:", ".", "#"]
        if prefixes.contains(where: { s.hasPrefix($0) }) { return true }
        return knownTags.contains(s.lowercased())
    }

    // MARK: 元素查找（带同名标签嵌套配平）

    private static func elements(html: String, chain: [String]) -> [String] {
        var current = [html]
        for (step, segment) in chain.enumerated() {
            var next: [String] = []
            for fragment in current {
                let scope = step == 0 ? fragment : innerHTML(fragment)
                next.append(contentsOf: findElements(in: scope, segment: segment))
            }
            current = next
            if current.isEmpty { break }
        }
        return current
    }

    private static func innerHTML(_ fragment: String) -> String {
        guard let openEnd = fragment.range(of: ">") else { return fragment }
        let rest = fragment[openEnd.upperBound...]
        if let closeStart = rest.range(of: "</", options: .backwards) {
            return String(rest[..<closeStart.lowerBound])
        }
        return String(rest)
    }

    /// 单段选择器：class.x / id.x / tag.x / text.x / .x / #x / 纯标签名，可带 .N 下标
    private static func findElements(in html: String, segment: String) -> [String] {
        var seg = segment.trimmingCharacters(in: .whitespaces)
        var index: Int? = nil
        if !seg.hasPrefix("text."),
           let regex = try? NSRegularExpression(pattern: #"^(.*)\.(\d+)$"#),
           let match = regex.firstMatch(in: seg, range: NSRange(seg.startIndex..., in: seg)),
           let baseRange = Range(match.range(at: 1), in: seg),
           let indexRange = Range(match.range(at: 2), in: seg) {
            index = Int(seg[indexRange])
            seg = String(seg[baseRange])
        }

        let kind: String
        let name: String
        if seg.hasPrefix("class.") { kind = "class"; name = String(seg.dropFirst(6)) }
        else if seg.hasPrefix(".") { kind = "class"; name = String(seg.dropFirst(1)) }
        else if seg.hasPrefix("id.") { kind = "id"; name = String(seg.dropFirst(3)) }
        else if seg.hasPrefix("#") { kind = "id"; name = String(seg.dropFirst(1)) }
        else if seg.hasPrefix("tag.") { kind = "tag"; name = String(seg.dropFirst(4)) }
        else if seg.hasPrefix("text.") { kind = "text"; name = String(seg.dropFirst(5)) }
        else { kind = "tag"; name = seg }

        guard let openRegex = try? NSRegularExpression(
            pattern: #"<(\w+)([^>]*)>"#, options: [.caseInsensitive]) else { return [] }
        let fullRange = NSRange(html.startIndex..., in: html)
        var results: [String] = []

        for match in openRegex.matches(in: html, range: fullRange) {
            guard let tagRange = Range(match.range(at: 1), in: html),
                  let openingRange = Range(match.range, in: html) else { continue }
            let tag = String(html[tagRange])
            let opening = String(html[openingRange])

            switch kind {
            case "tag":
                guard tag.lowercased() == name.lowercased() else { continue }
            case "class":
                let classes = (attribute("class", in: opening) ?? "")
                    .components(separatedBy: .whitespaces).filter { !$0.isEmpty }
                guard classes.contains(name) else { continue }
            case "id":
                guard attribute("id", in: opening) == name else { continue }
            default:
                guard ["a", "span", "div", "li", "p", "td", "dd", "dt"]
                    .contains(tag.lowercased()) else { continue }
            }

            let element: String
            if voidTags.contains(tag.lowercased())
                || opening.dropLast().trimmingCharacters(in: .whitespaces).hasSuffix("/") {
                element = opening
            } else {
                // 同名标签嵌套时数深度，找真正配对的闭合标签；
                // 旧版正则非贪婪匹配会在第一个内层闭合标签处截断条目
                guard let pairRegex = try? NSRegularExpression(
                    pattern: "</?\(tag)\\b[^>]*>", options: [.caseInsensitive]) else { continue }
                let searchRange = NSRange(location: match.range.upperBound,
                                          length: fullRange.length - match.range.upperBound)
                var depth = 1
                var endLocation: Int? = nil
                for token in pairRegex.matches(in: html, range: searchRange) {
                    guard let tokenRange = Range(token.range, in: html) else { continue }
                    let tokenText = String(html[tokenRange])
                    if tokenText.hasPrefix("</") {
                        depth -= 1
                        if depth == 0 { endLocation = token.range.upperBound; break }
                    } else if !tokenText.dropLast()
                        .trimmingCharacters(in: .whitespaces).hasSuffix("/") {
                        depth += 1
                    }
                }
                guard let end = endLocation,
                      let elementRange = Range(
                        NSRange(location: match.range.location,
                                length: end - match.range.location), in: html)
                else { continue }
                element = String(html[elementRange])
            }

            if kind == "text", !stripTags(element).contains(name) { continue }
            results.append(element)
        }

        if let index {
            return results.indices.contains(index) ? [results[index]] : []
        }
        return results
    }

    private static func attribute(_ name: String, in element: String) -> String? {
        let pattern = "(?<![\\w-])\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(
                in: element, range: NSRange(element.startIndex..., in: element))
        else { return nil }
        for group in 1...3 where match.range(at: group).location != NSNotFound {
            if let range = Range(match.range(at: group), in: element) {
                return String(element[range])
            }
        }
        return nil
    }

    static func stripTags(_ html: String) -> String {
        var text = html
            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "</p>", with: "\n")
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'"]
        for (k, v) in entities { text = text.replacingOccurrences(of: k, with: v) }
        return text
    }

    static func cleanText(_ raw: String) -> String {
        let text = raw.contains("<") ? stripTags(raw) : raw
        let lines = text.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.map { "　　" + $0 }.joined(separator: "\n\n")
    }

    // MARK: JSONPath（$.a.b / $.a[0].b 子集）

    private static func jsonObject(_ html: String) -> Any? {
        guard let data = html.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    private static func traverse(_ object: Any?, path: String) -> Any? {
        var current = object
        for part in path.dropFirst(2).components(separatedBy: ".") where !part.isEmpty {
            if let dict = current as? [String: Any] {
                current = dict[part]
            } else if let array = current as? [Any], let index = Int(part), array.indices.contains(index) {
                current = array[index]
            } else { return nil }
        }
        return current
    }

    private static func jsonValue(html: String, path: String) -> String? {
        guard let value = traverse(jsonObject(html), path: path) else { return nil }
        return "\(value)"
    }

    private static func jsonList(html: String, path: String) -> [String] {
        guard let array = traverse(jsonObject(html), path: path) as? [Any] else { return [] }
        return array.compactMap {
            (try? JSONSerialization.data(withJSONObject: $0)).flatMap { String(data: $0, encoding: .utf8) }
        }
    }
}
