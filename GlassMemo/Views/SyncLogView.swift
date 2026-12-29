import SwiftUI

struct SyncLogView: View {
    @EnvironmentObject var store: MemoStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()
                List {
                    ForEach(store.logs) { entry in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: entry.level.symbol)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(levelColor(entry.level))
                                .padding(.top, 2)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.message)
                                    .font(.subheadline)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(entry.at.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                        .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("同步日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("清空") { store.clearLogs() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func levelColor(_ level: SyncLogLevel) -> Color {
        switch level {
        case .info: return GlassPalette.azure
        case .success: return GlassPalette.teal
        case .warning: return GlassPalette.amber
        case .error: return .red
        }
    }
}
