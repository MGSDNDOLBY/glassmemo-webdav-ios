import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: MemoStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = WebDAVConfig()
    @State private var testing = false
    @State private var testMessage: String?
    @State private var showLog = false

    var body: some View {
        NavigationStack {
            ZStack {
                AmbientBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        serverCard
                        syncCard
                        dataCard
                        aboutCard
                    }
                    .padding(16)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("WebDAV 与同步")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .sheet(isPresented: $showLog) { SyncLogView() }
        }
        .onAppear { draft = store.config }
    }

    private var serverCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("WebDAV 服务器", system: "server.rack")
            field("服务器地址", text: $draft.serverURL, placeholder: "https://dav.example.com/dav/ 或 http://192.168.1.10:8080/")
            field("远程目录", text: $draft.remotePath, placeholder: "GlassMemo")
            HStack(spacing: 10) {
                field("用户名", text: $draft.username, placeholder: "用户名")
                secureField("密码 / 应用密码", text: $draft.password)
            }
            Text("支持坚果云、Nextcloud、群晖与自建 WebDAV；坚果云请填写「应用密码」。建议优先使用 HTTPS。")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    Task { await runTest() }
                } label: {
                    HStack(spacing: 6) {
                        if testing { ProgressView().controlSize(.mini) }
                        Text("测试连接")
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(height: 40)
                }
                .buttonStyle(AweGlassButtonStyle())
                .disabled(testing || !draft.isConfigured)

                Button("保存并同步") {
                    store.updateConfig(draft)
                    dismiss()
                    Task { await store.sync(manual: true) }
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 40)
                .buttonStyle(AweGlassButtonStyle(prominent: true))
                .disabled(!draft.isConfigured)
            }

            if let testMessage {
                Text(testMessage)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(testMessage.hasPrefix("连接成功") ? GlassPalette.teal : Color.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .glassCard()
    }

    private var syncCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("同步策略", system: "arrow.triangle.2.circlepath")
            Toggle("自动同步（编辑后防抖 + 后台定时）", isOn: $draft.autoSync)
                .font(.subheadline)
            HStack {
                Text("定时同步间隔").font(.subheadline)
                Spacer()
                Picker("", selection: $draft.syncIntervalMinutes) {
                    Text("1 分钟").tag(1)
                    Text("3 分钟").tag(3)
                    Text("10 分钟").tag(10)
                    Text("30 分钟").tag(30)
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
            Toggle("允许自签名证书（个人服务器）", isOn: $draft.allowSelfSignedCert)
                .font(.subheadline)
            Text("本地 Markdown 为事实来源；写入使用 ETag / If-Match 防静默覆盖，双方同时修改时自动保留冲突副本。")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .glassCard()
    }

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("本地数据", system: "internaldrive")
            HStack {
                Text("备忘录 \(store.visibleMemos.count) 条 · 待同步 \(store.pendingCount) 条")
                    .font(.subheadline)
                Spacer()
            }
            if let at = store.config.lastSyncAt {
                Text("上次同步：\(at.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("尚未完成同步").font(.caption).foregroundStyle(.secondary)
            }
            Button("查看同步日志") { showLog = true }
                .font(.subheadline.weight(.semibold))
                .frame(height: 38)
                .frame(maxWidth: .infinity)
                .buttonStyle(AweGlassButtonStyle())
        }
        .padding(16)
        .glassCard()
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("云笺 1.0.0").font(.headline.weight(.semibold))
            Text("Awe Liquid Glass 风格 · 本地优先 Markdown 同步 · 密码保存在系统钥匙串")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func sectionTitle(_ title: String, system: String) -> some View {
        Label(title, systemImage: system)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(GlassPalette.azure)
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .font(.subheadline)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func secureField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            SecureField("应用密码", text: text)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func runTest() async {
        testing = true
        testMessage = nil
        do {
            let files = try await WebDAVClient(config: draft).testConnection()
            testMessage = "连接成功，远程目录有 \(files.count) 个 Markdown 文件"
        } catch {
            testMessage = "连接失败：\(error.localizedDescription)"
        }
        testing = false
    }
}

extension View {
    func glassCard() -> some View {
        aweGlassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
