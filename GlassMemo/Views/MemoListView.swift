import SwiftUI

struct MemoListView: View {
    let memos: [Memo]
    let layout: MemoLayout
    var zoom: Namespace.Value? = nil
    let onOpen: (Memo) -> Void
    let onPin: (Memo) -> Void
    let onDelete: (Memo) -> Void
    let onCompose: () -> Void
    let onSettings: () -> Void

    var body: some View {
        Group {
            if memos.isEmpty {
                ContentUnavailableView {
                    Label("还没有备忘录", systemImage: "note.text")
                } description: {
                    Text("在下方输入即可快速记录，或连接自己的 WebDAV 服务器同步已有笔记。")
                } actions: {
                    HStack(spacing: 10) {
                        Button("写第一条") { onCompose() }
                            .buttonStyle(AweGlassButtonStyle(prominent: true))
                        Button("连接服务器") { onSettings() }
                            .buttonStyle(AweGlassButtonStyle())
                    }
                }
            } else if layout == .grid {
                gridView
            } else {
                wallView
            }
        }
    }

    private var gridView: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                spacing: 12
            ) {
                ForEach(Array(memos.enumerated()), id: \.element.id) { index, memo in
                    MemoCard(
                        memo: memo,
                        colorIndex: index,
                        zoom: zoom,
                        onOpen: { onOpen(memo) },
                        onPin: { onPin(memo) },
                        onDelete: { onDelete(memo) }
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
    }

    private var wallView: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 14) {
                ForEach(Array(memos.enumerated()), id: \.element.id) { index, memo in
                    MemoCard(
                        memo: memo,
                        colorIndex: index,
                        large: true,
                        zoom: zoom,
                        onOpen: { onOpen(memo) },
                        onPin: { onPin(memo) },
                        onDelete: { onDelete(memo) }
                    )
                    .frame(width: UIScreen.main.bounds.width * 0.82)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
    }
}
