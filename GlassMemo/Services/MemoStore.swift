import SwiftUI

enum SyncPhase: String {
    case idle, syncing, success, failed
}

@MainActor
final class MemoStore: ObservableObject {
    @Published private(set) var memos: [Memo] = []
    @Published var config: WebDAVConfig
    @Published var phase: SyncPhase = .idle
    @Published var lastError: String?
    @Published var logs: [SyncLogEntry] = []
    @Published var toast: String?

    private let local = LocalStore()
    private var syncInFlight = false
    private var debounceTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init() {
        config = SyncConfigStore.load()
        memos = local.loadAll()
        logs = [SyncLogEntry(level: .info, message: "云笺已启动，本地备忘录 \(memos.filter { !$0.deleted }.count) 条")]
    }

    var visibleMemos: [Memo] { memos.filter { !$0.deleted } }
    var pendingCount: Int { memos.filter { $0.dirty && !$0.deleted }.count }
    var tombstoneCount: Int { memos.filter { $0.deleted }.count }

    // MARK: - 本地操作

    func updateConfig(_ new: WebDAVConfig) {
        config = new
        SyncConfigStore.save(new)
        log("WebDAV 设置已保存", level: .info)
    }

    func createMemo(title: String = "", body: String = "", tags: [String] = []) -> Memo {
        let memo = Memo.new(title: title, body: body, tags: tags)
        memos.append(memo)
        local.write(memo)
        persistAndScheduleSync()
        return memo
    }

    func save(_ memo: Memo) {
        guard let idx = memos.firstIndex(where: { $0.id == memo.id }) else { return }
        var m = memo
        m.updatedAt = Date()
        m.dirty = true
        memos[idx] = m
        local.write(m)
        persistAndScheduleSync()
    }

    func togglePin(_ memo: Memo) {
        var m = memo
        m.pinned.toggle()
        save(m)
    }

    func delete(_ memo: Memo) {
        guard let idx = memos.firstIndex(where: { $0.id == memo.id }) else { return }
        if memo.remoteETag == nil && !memo.dirty {
            local.remove(memo)
            memos.remove(at: idx)
            local.saveIndex(memos)
        } else {
            var m = memo
            m.deleted = true
            m.dirty = false
            memos[idx] = m
            local.remove(memo)
            persistAndScheduleSync()
        }
        log("已删除备忘录：\(memo.title)", level: .info)
    }

    private func persistAndScheduleSync() {
        sortMemos()
        local.saveIndex(memos)
        debounceTask?.cancel()
        guard config.autoSync, config.isConfigured else { return }
        debounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.sync()
        }
    }

    private func sortMemos() {
        memos.sort { a, b in
            if a.deleted != b.deleted { return !a.deleted }
            if a.pinned != b.pinned { return a.pinned }
            return a.updatedAt > b.updatedAt
        }
    }

    private func makeConflictCopy(of memo: Memo) -> Memo {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMdd-HHmm"
        var copy = memo
        copy.id = UUID().uuidString
        copy.remoteFileName = copy.id + ".md"
        copy.title = memo.title + "（冲突副本 \(formatter.string(from: Date()))）"
        copy.createdAt = Date()
        copy.updatedAt = Date()
        copy.remoteETag = nil
        copy.dirty = true
        copy.deleted = false
        copy.pinned = false
        local.write(copy)
        return copy
    }

    // MARK: - WebDAV 同步

    func testConnection() async -> String {
        guard config.isConfigured else { return "请先填写 WebDAV 服务器地址" }
        do {
            let files = try await WebDAVClient(config: config).testConnection()
            return "连接成功，远程目录有 \(files.count) 个 Markdown 文件"
        } catch {
            return "连接失败：\(error.localizedDescription)"
        }
    }

    func sync(manual: Bool = false) async {
        guard !syncInFlight else { return }
        guard config.isConfigured else {
            if manual {
                showToast("请先在设置中填写 WebDAV 服务器")
                log("未配置 WebDAV 服务器", level: .warning)
            }
            return
        }
        syncInFlight = true
        phase = .syncing
        lastError = nil
        let client = WebDAVClient(config: config)
        var working = memos
        var result = SyncResult()

        do {
            // 1. 获取远端目录清单；目录不存在则自动创建
            let remoteFiles = try await client.listFiles()
            var remoteByFile: [String: RemoteFile] = [:]
            for f in remoteFiles { remoteByFile[f.name] = f }

            // 2. 拉取远端变更（ETag 对比 + 冲突保护）
            let snapshot = working
            for memo in snapshot where !memo.deleted {
                guard let idx = working.firstIndex(where: { $0.id == memo.id }) else { continue }
                if let rf = remoteByFile[memo.remoteFileName] {
                    guard memo.remoteETag != rf.etag else { continue }
                    if memo.dirty {
                        working.append(makeConflictCopy(of: memo))
                        result.conflicts += 1
                        log("检测到冲突：\(memo.title)，已保留本地冲突副本", level: .warning)
                    }
                    let (data, etag) = try await client.fetch(name: rf.name)
                    let text = String(data: data, encoding: .utf8) ?? ""
                    let updated = Memo.parse(markdown: text, fileName: rf.name, remoteETag: etag ?? rf.etag)
                    var merged = updated
                    merged.id = memo.id
                    merged.remoteFileName = memo.remoteFileName
                    merged.remoteETag = etag ?? rf.etag
                    merged.dirty = false
                    merged.deleted = false
                    merged.syncedAt = Date()
                    merged.createdAt = memo.createdAt
                    merged.pinned = memo.pinned || updated.pinned
                    working[idx] = merged
                    local.write(merged)
                    result.pulled += 1
                } else if memo.remoteETag != nil && !memo.dirty {
                    // 远端已删除，本地干净 -> 同步删除
                    local.remove(memo)
                    working.remove(at: idx)
                    result.deleted += 1
                    log("已同步远端删除：\(memo.title)", level: .info)
                }
            }

            // 3. 拉取远端新增文件
            let knownNames = Set(working.map { $0.remoteFileName })
            for (name, rf) in remoteByFile where !knownNames.contains(name) {
                let (data, etag) = try await client.fetch(name: name)
                let text = String(data: data, encoding: .utf8) ?? ""
                var memo = Memo.parse(markdown: text, fileName: name, remoteETag: etag ?? rf.etag)
                memo.remoteETag = etag ?? rf.etag
                memo.syncedAt = Date()
                working.append(memo)
                local.write(memo)
                result.pulled += 1
            }

            // 4. 推送本地删除（墓碑）
            let tombstones = working.filter { $0.deleted }
            for tomb in tombstones {
                do {
                    if tomb.remoteETag != nil {
                        try await client.delete(name: tomb.remoteFileName, etag: tomb.remoteETag)
                    }
                    local.remove(tomb)
                    working.removeAll { $0.id == tomb.id }
                    result.deleted += 1
                    log("已删除远端备忘录：\(tomb.title)", level: .info)
                } catch WebDAVError.preconditionFailed {
                    if let idx = working.firstIndex(where: { $0.id == tomb.id }) {
                        working[idx].deleted = false
                        working[idx].dirty = true
                        working[idx].remoteETag = nil
                    }
                    result.conflicts += 1
                    log("删除冲突：\(tomb.title) 在远端有新修改，已恢复本地", level: .warning)
                }
            }

            // 5. 推送本地修改（If-Match / If-None-Match 防止静默覆盖）
            let dirty = working.filter { $0.dirty && !$0.deleted }
            for memo in dirty {
                let data = memo.markdown().data(using: .utf8) ?? Data()
                do {
                    let etag = try await client.upload(name: memo.remoteFileName, data: data, etag: memo.remoteETag)
                    if let idx = working.firstIndex(where: { $0.id == memo.id }) {
                        working[idx].remoteETag = etag
                        working[idx].dirty = false
                        working[idx].syncedAt = Date()
                    }
                    result.pushed += 1
                } catch WebDAVError.preconditionFailed {
                    working.append(makeConflictCopy(of: memo))
                    result.conflicts += 1
                    log("上传冲突：\(memo.title)，已保留本地冲突副本", level: .warning)
                    do {
                        let (data, etag) = try await client.fetch(name: memo.remoteFileName)
                        let text = String(data: data, encoding: .utf8) ?? ""
                        var remote = Memo.parse(markdown: text, fileName: memo.remoteFileName, remoteETag: etag)
                        remote.id = memo.id
                        remote.remoteFileName = memo.remoteFileName
                        remote.remoteETag = etag
                        remote.dirty = false
                        remote.syncedAt = Date()
                        remote.createdAt = memo.createdAt
                        remote.pinned = memo.pinned || remote.pinned
                        if let idx = working.firstIndex(where: { $0.id == memo.id }) { working[idx] = remote }
                        local.write(remote)
                    } catch {
                        log("拉取远端冲突版本失败：\(error.localizedDescription)", level: .error)
                    }
                }
            }

            memos = working
            sortMemos()
            local.saveIndex(memos)
            config.lastSyncAt = Date()
            SyncConfigStore.save(config)
            phase = .success
            let summary = "同步完成：拉取 \(result.pulled) · 上传 \(result.pushed) · 删除 \(result.deleted) · 冲突 \(result.conflicts)"
            log(summary, level: result.conflicts > 0 ? .warning : .success)
            if manual || result.conflicts > 0 { showToast(summary) }
        } catch {
            memos = working
            local.saveIndex(memos)
            phase = .failed
            lastError = error.localizedDescription
            log("同步失败：\(error.localizedDescription)", level: .error)
            if manual { showToast("同步失败：\(error.localizedDescription)") }
        }
        syncInFlight = false
    }

    // MARK: - 日志与提示

    func log(_ message: String, level: SyncLogLevel = .info) {
        logs.insert(SyncLogEntry(level: level, message: message), at: 0)
        if logs.count > 200 { logs = Array(logs.prefix(200)) }
    }

    func clearLogs() {
        logs = [SyncLogEntry(level: .info, message: "已清空同步日志")]
    }

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_800_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }
}
