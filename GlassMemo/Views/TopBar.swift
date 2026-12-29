import SwiftUI

enum MemoFilter: String, CaseIterable {
    case all = "全部"
    case pinned = "置顶"
    case pending = "待同步"
}

enum MemoLayout: String {
    case grid, wall
}

struct TopBar: View {
    @EnvironmentObject var store: MemoStore
    @Binding var filter: MemoFilter
    @Binding var layout: MemoLayout
    @Binding var searchActive: Bool
    @Binding var query: String
    let onSettings: () -> Void
    let onLog: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            headerRow
            if searchActive {
                searchRow
            } else {
                filterRow
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var headerRow: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [GlassPalette.azure, GlassPalette.violet],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "note.text").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                }
                .frame(width: 28, height: 28)
                Text("云笺").font(.headline.weight(.semibold))
            }
            .aweGlassEffect(.regular.tint(.white.opacity(0.18)), in: Capsule())
            .frame(height: 44)
            .padding(.horizontal, 10)

            Spacer(minLength: 4)

            syncPill
            GlassIconButton(symbol: "gearshape", action: onSettings)
        }
    }

    private var syncPill: some View {
        Button {
            if !store.config.isConfigured {
                onSettings()
            } else {
                Task { await store.sync(manual: true) }
            }
        } label: {
            HStack(spacing: 6) {
                if store.phase == .syncing {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: statusSymbol)
                        .font(.system(size: 12, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(statusText)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
        }
        .buttonStyle(AweGlassButtonStyle())
        .accessibilityLabel("同步状态：\(statusText)")
    }

    private var statusSymbol: String {
        if !store.config.isConfigured { return "cloud.slash" }
        if store.phase == .failed { return "exclamationmark.triangle.fill" }
        if store.pendingCount > 0 || store.tombstoneCount > 0 { return "arrow.clockwise" }
        return "checkmark.circle.fill"
    }

    private var statusText: String {
        if !store.config.isConfigured { return "未连接" }
        if store.phase == .syncing { return "同步中" }
        if store.phase == .failed { return "同步失败" }
        if store.pendingCount > 0 || store.tombstoneCount > 0 { return "待同步 \(store.pendingCount + store.tombstoneCount)" }
        return "已同步"
    }

    private var filterRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(MemoFilter.allCases, id: \.self) { item in
                    Button {
                        filter = item
                    } label: {
                        Text(item.rawValue)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .foregroundStyle(filter == item ? Color.white : Color.primary)
                            .background {
                                if filter == item {
                                    Capsule().fill(GlassPalette.azure)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .aweGlassEffect(.regular, in: Capsule())
            .frame(height: 36)

            Spacer(minLength: 0)

            GlassIconButton(symbol: "magnifyingglass", size: 36) { searchActive = true }
            GlassIconButton(symbol: layout == .grid ? "rectangle.split.3x1" : "square.grid.2x2", size: 36) {
                withAnimation(.snappy(duration: 0.25)) {
                    layout = layout == .grid ? .wall : .grid
                }
            }
            GlassIconButton(symbol: "clock.arrow.circlepath", size: 36, action: onLog)
        }
        .frame(height: 36)
    }

    private var searchRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(.secondary)
                TextField("搜索标题、正文或标签", text: $query)
                    .font(.subheadline)
                    .textInputAutocapitalization(.never)
                if !query.isEmpty {
                    Button("清除", systemImage: "xmark.circle.fill") { query = "" }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
            .aweGlassEffect(.regular, in: Capsule())

            Button("取消") {
                query = ""
                searchActive = false
            }
            .font(.subheadline.weight(.medium))
            .buttonStyle(AweGlassButtonStyle())
        }
        .frame(height: 38)
    }
}
