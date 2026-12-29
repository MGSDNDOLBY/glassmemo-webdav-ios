import Foundation

/// 本地 Markdown 文件 + 同步索引存储
final class LocalStore {
    let notesDir: URL
    private let metaDir: URL
    private let indexURL: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        notesDir = docs.appendingPathComponent("Notes", isDirectory: true)
        metaDir = docs.appendingPathComponent(".glassmemo", isDirectory: true)
        indexURL = metaDir.appendingPathComponent("index.json")
        try? FileManager.default.createDirectory(at: notesDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: metaDir, withIntermediateDirectories: true)
    }

    func loadAll() -> [Memo] {
        let index: [Memo] = (try? Data(contentsOf: indexURL))
            .flatMap { try? JSONDecoder().decode([Memo].self, from: $0) } ?? []
        var byId: [String: Memo] = [:]
        for m in index { byId[m.id] = m }

        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: notesDir, includingPropertiesForKeys: nil)) ?? []
        var seen = Set<String>()
        for url in files where url.pathExtension.lowercased() == "md" {
            let fileName = url.lastPathComponent
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            var memo = Memo.parse(markdown: text, fileName: fileName)
            if let existing = byId[memo.id] {
                memo.remoteETag = existing.remoteETag
                memo.dirty = existing.dirty
                memo.deleted = existing.deleted
                memo.syncedAt = existing.syncedAt
                memo.createdAt = existing.createdAt
                memo.pinned = existing.pinned || memo.pinned
                if !memo.tags.isEmpty { memo.tags = existing.tags }
                // 文件名始终以磁盘上的真实文件为准
                memo.remoteFileName = fileName
            } else {
                // 本地新增但未入索引的文件需要推送
                memo.dirty = true
            }
            byId[memo.id] = memo
            seen.insert(memo.id)
        }

        // 清理文件已不存在且非删除墓碑的索引项
        let cleaned = byId.values.filter { seen.contains($0.id) || $0.deleted }
        let sorted = cleaned.sorted { a, b in
            if a.deleted != b.deleted { return !a.deleted }
            if a.pinned != b.pinned { return a.pinned }
            return a.updatedAt > b.updatedAt
        }
        saveIndex(sorted)
        return sorted
    }

    func saveIndex(_ memos: [Memo]) {
        if let data = try? JSONEncoder().encode(memos) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }

    func write(_ memo: Memo) {
        let url = notesDir.appendingPathComponent(memo.remoteFileName)
        try? memo.markdown().write(to: url, atomically: true, encoding: .utf8)
    }

    func remove(_ memo: Memo) {
        let url = notesDir.appendingPathComponent(memo.remoteFileName)
        try? FileManager.default.removeItem(at: url)
    }

    func renameFile(from oldName: String, to newName: String) {
        guard oldName != newName else { return }
        let from = notesDir.appendingPathComponent(oldName)
        let to = notesDir.appendingPathComponent(newName)
        try? FileManager.default.moveItem(at: from, to: to)
    }
}
