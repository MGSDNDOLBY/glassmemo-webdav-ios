import SwiftUI

struct MemoCard: View {
    let memo: Memo
    let colorIndex: Int
    var large: Bool = false
    var zoom: Namespace.Value? = nil
    let onOpen: () -> Void
    let onPin: () -> Void
    let onDelete: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: large ? 12 : 8) {
            HStack(alignment: .top, spacing: 6) {
                if memo.pinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(GlassPalette.azure)
                }
                Text(memo.title)
                    .font(large ? .title3.weight(.semibold) : .headline.weight(.semibold))
                    .lineLimit(large ? 3 : 2)
                    .foregroundStyle(.primary)
                Spacer(minLength: 4)
                Circle()
                    .fill(memo.dirty ? GlassPalette.amber : GlassPalette.teal)
                    .frame(width: 7, height: 7)
                    .padding(.top, 6)
            }

            Text(memo.previewText)
                .font(large ? .subheadline : .footnote)
                .foregroundStyle(.secondary)
                .lineLimit(large ? 9 : 4)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 2)

            HStack(spacing: 6) {
                Text(memo.updatedAt.relativeMemoText)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                ForEach(memo.tags.prefix(large ? 3 : 1), id: \.self) { tag in
                    Text("#\(tag)")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(GlassPalette.azure)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(GlassPalette.azure.opacity(0.11), in: Capsule())
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if large {
                    Image(systemName: "arrow.up.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(large ? 20 : 14)
        .frame(maxWidth: .infinity, minHeight: large ? 260 : 132, alignment: .topLeading)
        .aweGlassEffect(.regular.tint(GlassPalette.cardTint(for: colorIndex, scheme: scheme)), in: RoundedRectangle(cornerRadius: large ? 24 : 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: large ? 24 : 20, style: .continuous))
        .onTapGesture(perform: onOpen)
        .applyMemoZoom(id: memo.id, namespace: zoom)
        .contextMenu {
            Button {
                onPin()
            } label: {
                Label(memo.pinned ? "取消置顶" : "置顶", systemImage: memo.pinned ? "pin.slash" : "pin")
            }
            Button {
                UIPasteboard.general.string = memo.markdown()
            } label: {
                Label("复制 Markdown", systemImage: "doc.on.doc")
            }
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }
}

extension View {
    @ViewBuilder
    func applyMemoZoom(id: String, namespace: Namespace.Value?) -> some View {
        if let namespace, #available(iOS 18.0, *) {
            matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }
}
