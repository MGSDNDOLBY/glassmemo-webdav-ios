import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: MemoStore
    @State private var filter: MemoFilter = .all
    @State private var layout: MemoLayout = .grid
    @State private var query = ""
    @State private var searchActive = false
    @State private var editing: Memo?
    @State private var showSettings = false
    @State private var showLog = false
    @State private var quickText = ""
    @Namespace private var zoom

    private var filtered: [Memo] {
        store.visibleMemos.filter { memo in
            switch filter {
            case .all: return true
            case .pinned: return memo.pinned
            case .pending: return memo.dirty
            }
        }.filter { memo in
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            return q.isEmpty || memo.searchableText.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()
                VStack(spacing: 0) {
                    TopBar(
                        filter: $filter,
                        layout: $layout,
                        searchActive: $searchActive,
                        query: $query,
                        onSettings: { showSettings = true },
                        onLog: { showLog = true }
                    )
                    MemoListView(
                        memos: filtered,
                        layout: layout,
                        zoom: zoom,
                        onOpen: { editing = $0 },
                        onPin: { store.togglePin($0) },
                        onDelete: { store.delete($0) },
                        onCompose: { commitQuick() },
                        onSettings: { showSettings = true }
                    )
                }
            }
            .aweSafeAreaBar(edge: .bottom, spacing: 0) { composer }
            .navigationDestination(item: $editing) { memo in
                EditorView(memo: memo, zoom: zoom, onClose: { closed in
                    let t = closed.title.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                    let b = closed.body.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                    if t.isEmpty && b.isEmpty { store.delete(closed) }
                })
                .navigationBarHidden(true)
            }
            .overlay(alignment: .bottom) {
                if let toast = store.toast {
                    Text(toast)
                        .font(.caption.weight(.medium))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .aweGlassEffect(.regular, in: Capsule())
                        .padding(.horizontal, 24)
                        .padding(.bottom, 88)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .animation(.snappy(duration: 0.25), value: toast)
                }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showLog) { SyncLogView() }
        .task {
            if store.config.isConfigured, store.config.autoSync {
                await store.sync()
            }
        }
    }

    private var composer: some View {
        AweGlassEffectContainer {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(GlassPalette.azure)
                    TextField("记下此刻的想法…", text: $quickText)
                        .font(.subheadline)
                        .onSubmit { commitQuick() }
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .aweGlassEffect(.regular, in: Capsule())

                Button { commitQuick() } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .bold))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(AweGlassButtonStyle(prominent: true))
                .clipShape(Circle())
                .accessibilityLabel("新建备忘录")
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
    }

    private func commitQuick() {
        let text = quickText.trimmingCharacters(in: .whitespacesAndNewlines)
        quickText = ""
        if text.isEmpty {
            editing = store.createMemo()
            return
        }
        let lines = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        let title = String(lines[0]).trimmingCharacters(in: .whitespaces)
        let body = lines.count > 1 ? String(lines[1]).trimmingCharacters(in: .newlines) : ""
        editing = store.createMemo(title: String(title.prefix(48)), body: body)
    }
}
