import Foundation

/// 备忘录：内容以标准 Markdown 文件保存在本地，索引与同步状态保存在 index.json
struct Memo: Identifiable, Equatable, Hashable, Codable {
    var id: String
    var remoteFileName: String
    var title: String
    var body: String
    var createdAt: Date
    var updatedAt: Date
    var pinned: Bool
    var tags: [String]
    var remoteETag: String?
    var dirty: Bool
    var deleted: Bool
    var syncedAt: Date?

    static func new(title: String = "", body: String = "", tags: [String] = []) -> Memo {
        let id = UUID().uuidString
        let now = Date()
        return Memo(
            id: id,
            remoteFileName: id + ".md",
            title: title,
            body: body,
            createdAt: now,
            updatedAt: now,
            pinned: false,
            tags: tags,
            remoteETag: nil,
            dirty: true,
            deleted: false,
            syncedAt: nil
        )
    }

    var searchableText: String {
        "\(title) \(body) \(tags.joined(separator: " "))"
    }

    var previewText: String {
        let cleaned = body
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "空白备忘录" : cleaned
    }

    // MARK: - Markdown 序列化

    func markdown() -> String {
        var lines: [String] = ["---"]
        lines.append("id: \(id)")
        lines.append("created: \(Memo.isoString(createdAt))")
        lines.append("updated: \(Memo.isoString(updatedAt))")
        lines.append("pinned: \(pinned ? "true" : "false")")
        if !tags.isEmpty {
            lines.append("tags: \(tags.joined(separator: ", "))")
        }
        lines.append("---")
        lines.append("")
        lines.append("# \(title.isEmpty ? "无标题" : title)")
        lines.append("")
        lines.append(body)
        return lines.joined(separator: "\n") + "\n"
    }

    static func parse(markdown: String, fileName: String, remoteETag: String? = nil) -> Memo {
        let stem = (fileName as NSString).deletingPathExtension
        let lines = markdown.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        var meta: [String: String] = [:]
        var contentStart = 0
        if !lines.isEmpty, lines[0].trimmingCharacters(in: .whitespaces) == "---" {
            if let end = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
                for line in lines[1..<end] {
                    guard let colon = line.firstIndex(of: ":") else { continue }
                    let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                    let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                    meta[key] = value
                }
                contentStart = end + 1
            }
        }

        let contentLines = Array(lines.dropFirst(contentStart))
        var title = stem
        var bodyLines = contentLines
        if let first = contentLines.first, first.hasPrefix("# ") {
            title = String(first.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            bodyLines = Array(contentLines.dropFirst())
        }
        var body = bodyLines.joined(separator: "\n").trimmingCharacters(in: .newlines)
        if body.isEmpty, title == stem, !markdown.isEmpty {
            // 外部 Markdown 文件没有标题行：全文作为正文
            body = contentLines.joined(separator: "\n").trimmingCharacters(in: .newlines)
        }

        let id = meta["id"].map { $0.isEmpty ? stem : $0 } ?? stem
        let created = meta["created"].flatMap { parseISO($0) } ?? Date()
        let updated = meta["updated"].flatMap { parseISO($0) } ?? created
        let pinned = meta["pinned"]?.lowercased() == "true"
        let tags = meta["tags"]?
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty } ?? []

        return Memo(
            id: id,
            remoteFileName: fileName,
            title: title.isEmpty ? "无标题" : title,
            body: body,
            createdAt: created,
            updatedAt: updated,
            pinned: pinned,
            tags: tags,
            remoteETag: remoteETag,
            dirty: false,
            deleted: false,
            syncedAt: nil
        )
    }

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoFormatterPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func isoString(_ date: Date) -> String {
        isoFormatter.string(from: date)
    }

    static func parseISO(_ s: String) -> Date? {
        isoFormatter.date(from: s) ?? isoFormatterPlain.date(from: s)
    }
}

extension Date {
    var relativeMemoText: String {
        let delta = Date().timeIntervalSince(self)
        if delta < 60 { return "刚刚" }
        if delta < 3600 { return "\(Int(delta / 60)) 分钟前" }
        if delta < 86400 { return "\(Int(delta / 3600)) 小时前" }
        if delta < 172800 { return "昨天" }
        let f = DateFormatter()
        f.dateFormat = "M月d日"
        return f.string(from: self)
    }
}
