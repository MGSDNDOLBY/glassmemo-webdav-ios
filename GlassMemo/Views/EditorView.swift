import SwiftUI

struct EditorView: View {
    @EnvironmentObject var store: MemoStore
    @Environment(\.dismiss) private var dismiss
    let memo: Memo
    let zoom: Namespace.ID
    let onClose: (Memo) -> Void

    @State private var current: Memo
    @State private var title: String
    @State private var bodyText: String
    @State private var tagInput = ""
    @State private var addingTag = false
    @State private var showDelete = false
    @State private var saveTask: Task<Void, Never>?
    @FocusState private var focusTag: Bool

    init(memo: Memo, zoom: Namespace.ID, onClose: @escaping (Memo) -> Void) {
        self.memo = memo
        self.zoom = zoom
        self.onClose = onClose
        _current = State(initialValue: memo)
        _title = State(initialValue: memo.title)
        _bodyText = State(initialValue: memo.body)
    }

    var body: some View {
        ZStack {
            AmbientBackground()
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        TextField("标题", text: $title)
                            .font(.title2.weight(.bold))
                            .padding(.top, 8)

                        tagsRow

                        Divider()

                        TextEditor(text: $bodyText)
                            .font(.body)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 340)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { formatBar }
        }
        .applyEditorZoom(sourceID: memo.id, zoom: zoom)
        .onChange(of: title) { _, _ in scheduleSave() }
        .onChange(of: bodyText) { _, _ in scheduleSave() }
        .onDisappear {
            flushSave()
            onClose(current)
        }
        .alert("删除备忘录", isPresented: $showDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                store.delete(current)
                dismiss()
            }
        } message: {
            Text("删除后会同步到已连接的 WebDAV 服务器。")
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            GlassIconButton(symbol: "chevron.left") { dismiss() }
            VStack(alignment: .leading, spacing: 1) {
                Text(statusText).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Text(current.updatedAt.relativeMemoText).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            GlassIconButton(
                symbol: current.pinned ? "pin.fill" : "pin",
                tint: current.pinned ? GlassPalette.azure : nil
            ) { togglePin() }
            Menu {
                ShareLink(item: current.markdown()) {
                    Label("分享 Markdown", systemImage: "square.and.arrow.up")
                }
                Button(role: .destructive) { showDelete = true } label: {
                    Label("删除备忘录", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .aweGlassEffect(.regular, in: Circle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private var statusText: String {
        if !store.config.isConfigured { return "仅保存在本地" }
        return current.dirty ? "已本地保存 · 待同步" : "已同步到 WebDAV"
    }

    private var tagsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(current.tags, id: \.self) { tag in
                    HStack(spacing: 4) {
                        Text("#\(tag)").font(.caption2.weight(.medium))
                        Button("移除标签", systemImage: "xmark") { removeTag(tag) }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.plain)
                    }
                    .foregroundStyle(GlassPalette.azure)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(GlassPalette.azure.opacity(0.12), in: Capsule())
                }
                if addingTag {
                    TextField("标签", text: $tagInput)
                        .font(.caption)
                        .textFieldStyle(.plain)
                        .frame(width: 90)
                        .focused($focusTag)
                        .onSubmit { addTag() }
                } else {
                    Button("添加标签", systemImage: "plus") { addingTag = true }
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .aweGlassEffect(.regular, in: Capsule())
                }
            }
        }
    }

    private var formatBar: some View {
        AweGlassEffectContainer {
            HStack(spacing: 6) {
                formatButton("标题", system: "number") { insertText("\n# ") }
                formatButton("加粗", system: "bold") { insertText("**加粗**") }
                formatButton("待办", system: "checklist") { insertText("\n- [ ] ") }
                formatButton("标签", system: "tag") { addingTag = true; focusTag = true }
                Spacer(minLength: 0)
                Button("完成") { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .buttonStyle(AweGlassButtonStyle(prominent: true))
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
    }

    private func formatButton(_ label: String, system: String, action: @escaping () -> Void) -> some View {
        Button(label, systemImage: system, action: action)
            .labelStyle(.iconOnly)
            .font(.system(size: 15, weight: .semibold))
            .frame(width: 36, height: 36)
            .buttonStyle(AweGlassButtonStyle())
    }

    // MARK: - 编辑动作

    private func insertText(_ snippet: String) {
        bodyText += snippet
    }

    private func togglePin() {
        var m = current
        m.title = title
        m.body = bodyText
        m.pinned.toggle()
        store.save(m)
        current = m
    }

    private func removeTag(_ tag: String) {
        var m = current
        m.title = title
        m.body = bodyText
        m.tags.removeAll { $0 == tag }
        store.save(m)
        current = m
    }

    private func addTag() {
        let t = tagInput.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        if !t.isEmpty, !current.tags.contains(t) {
            var m = current
            m.title = title
            m.body = bodyText
            m.tags.append(String(t.prefix(20)))
            store.save(m)
            current = m
        }
        tagInput = ""
        addingTag = false
        focusTag = false
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard !Task.isCancelled else { return }
            commitSave()
        }
    }

    private func flushSave() {
        saveTask?.cancel()
        if title != current.title || bodyText != current.body {
            commitSave()
        }
    }

    private func commitSave() {
        var m = current
        m.title = title
        m.body = bodyText
        store.save(m)
        current = m
    }
}

extension View {
    @ViewBuilder
    func applyEditorZoom(sourceID: String, zoom: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            navigationTransition(.zoom(sourceID: sourceID, in: zoom))
        } else {
            self
        }
    }
}
