# 墨读 MoDu · iOS 版

类似安卓「阅读」的 iOS 小说阅读器：用户自行导入书源，软件负责聚合搜索、目录与正文抓取、排版阅读、缓存与进度保存。**不内置任何书源**，`Resources/sample-source.json` 只是规则模板（example.com 占位）。

## 技术栈
- SwiftUI（iOS 17+）、Observation / ObservableObject
- URLSession 网络层，自研轻量规则引擎（CSS 子集选择器 / JSONPath / 正则净化）
- 本地 JSON 持久化（Documents 目录），后续可迁移 SwiftData
- 书源格式兼容 Legado 字段命名（bookSourceName / searchUrl / ruleSearch / ruleToc / ruleContent …）

## 打开方式
需要 Mac + Xcode 15 以上。

方式一（推荐，XcodeGen）：
```bash
brew install xcodegen
cd MoDu-iOS
xcodegen generate
open MoDu.xcodeproj
```

方式二：Xcode 新建 iOS App 工程（SwiftUI 生命周期），把 `MoDu/` 下全部文件拖入工程，删除模板生成的 ContentView 后运行。

真机运行：在 Xcode 的 Signing & Capabilities 里选自己的 Apple ID 团队即可；上架 App Store 需要 Apple Developer 账号（99 美元/年）。

## 目录
- `MoDu/MoDuApp.swift` 入口
- `MoDu/Models/Book.swift` 书籍 / 章节 / 书源规则模型
- `MoDu/Services/SourceEngine.swift` 书源引擎：搜索、目录、正文、规则解析
- `MoDu/Services/LibraryStore.swift` 书架与书源的存储、导入、进度
- `MoDu/Views/` 书架 / 发现 / 书源 / 阅读器 / 我的

## 书源规则说明
每条规则形如 `class.book-name@text`、`tag.a@href`、`id.content@html`，支持：
- 选择器：`class.名称`、`id.名称`、`tag.名称`、`.名称`、`#名称`
- 取值：`@text`、`@href`、`@src`、`@html`
- 净化：`规则##正则##替换`（可链式多段）
- JSON 接口：规则以 `$.` 开头走 JSONPath
- 搜索地址：`searchUrl` 中用 `{{key}}` 占位关键词，`{{page}}` 占位页码

## 已知限制（V3）
- HTML 解析为轻量实现，复杂嵌套页面建议接入 SwiftSoup 后替换 `RuleParser`
- 支持链式选择器、POST 搜索与自定义请求头；暂不支持需要登录、验证码、JS 渲染的书源，规则里的 JS（<js> / {{...}} 脚本）暂不执行
- EPUB / TTS 听书 / WebDAV 同步在 V2 规划中
