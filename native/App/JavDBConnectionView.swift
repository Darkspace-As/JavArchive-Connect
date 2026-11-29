import SwiftUI
import ArchiveCore

@MainActor
struct JavDBConnectionView: View {
    private enum TokenState: Equatable { case loading, absent, present, unavailable }

    @State private var username = ""
    @State private var password = ""
    @State private var tokenState: TokenState = .loading
    @State private var verified = false
    @State private var busy = false
    @State private var message = ""
    @State private var operation: Task<Void, Never>?
    @State private var operationID: UUID?

    var onStatusChange: () -> Void

    init(onStatusChange: @escaping () -> Void = {}) {
        self.onStatusChange = onStatusChange
    }

    private var tokenLabel: String {
        switch tokenState {
        case .loading: return "正在读取"
        case .absent: return "未配置"
        case .present: return verified ? "已验证" : "已保存，尚未验证"
        case .unavailable: return "Keychain 暂时不可用"
        }
    }

    var body: some View {
        List {
            Section("JavDB · 非官方 API") {
                LabeledContent("本机令牌", value: tokenLabel)
                if tokenState == .absent {
                    TextField("用户名", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(busy)
                    SecureField("密码", text: $password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(busy)
                    Button("登录并保存令牌", action: login)
                        .disabled(busy || username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
                } else if tokenState == .present {
                    Button("验证已保存的登录", action: verify)
                        .disabled(busy)
                    Button("移除本机令牌", role: .destructive, action: disconnect)
                        .disabled(busy)
                } else if tokenState == .unavailable {
                    Button("重试读取本机 Keychain", action: reload)
                        .disabled(busy)
                }
                if busy { ProgressView() }
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
            Section("凭据与范围") {
                Text("密码只用于这次登录请求，不写入文件或 Keychain；登录返回的 bearer token 只保存在本机 Keychain。此应用不保存 JavDB 密码，也不会自动重登或自动发起连接。")
                Text("连接走 javdb.com 主站 HTTPS，不使用第三方镜像；跨站重定向会被阻止。该 API 客户端为非官方实现，接口与上游许可状态未经确认，可能随服务调整而失效。")
                Text("此连接仅用于只读搜索、详情、评论与排行榜。不会请求磁力、图片/视频资源或执行账号状态修改。断开只删除本机 token，不会撤销服务端 session。")
            }
        }
        .navigationTitle("JavDB 连接")
        .onAppear(perform: reload)
        .onDisappear {
            cancelOperation()
            onStatusChange()
        }
    }

    private func reload() {
        do {
            tokenState = try JavDBTokenVault.read() == nil ? .absent : .present
            verified = false
            message = ""
        } catch {
            tokenState = .unavailable
            verified = false
            message = "无法读取本机 Keychain；为避免覆盖凭据，暂不显示登录表单。"
        }
    }

    private func login() {
        guard !busy, tokenState == .absent else { return }
        let account = username
        let oneShotPassword = password
        password = ""
        busy = true
        message = ""
        let requestID = UUID()
        operationID = requestID
        operation = Task { @MainActor in
            defer { finishOperation(requestID) }
            do {
                let token = try await JavDBClient().login(username: account, password: oneShotPassword)
                try Task.checkCancellation()
                try JavDBTokenVault.save(token)
                tokenState = .present
                verified = false
                username = ""
                message = "登录成功；令牌已保存到本机 Keychain。"
            } catch is CancellationError {
                return
            } catch is JavDBTokenVaultError {
                tokenState = .unavailable
                verified = false
                message = "登录可能已成功，但本机 Keychain 未能保存令牌；请先重试读取，不要重复登录。"
            } catch let error as JavDBAPIError {
                message = error.localizedDescription
            } catch {
                message = "登录或本机凭据保存失败；未显示服务返回内容。"
            }
        }
    }

    private func verify() {
        guard !busy, tokenState == .present else { return }
        busy = true
        message = ""
        let requestID = UUID()
        operationID = requestID
        operation = Task { @MainActor in
            defer { finishOperation(requestID) }
            do {
                guard let token = try JavDBTokenVault.read() else {
                    tokenState = .absent
                    verified = false
                    message = "本机没有已保存的令牌。"
                    return
                }
                try await JavDBClient(token: token).checkAuth()
                try Task.checkCancellation()
                verified = true
                message = "服务端已验证当前令牌。"
            } catch is CancellationError {
                return
            } catch is JavDBTokenVaultError {
                tokenState = .unavailable
                verified = false
                message = "无法读取本机 Keychain；未向 JavDB 发送验证请求。"
            } catch let error as JavDBAPIError {
                verified = false
                message = error.localizedDescription
            } catch {
                verified = false
                message = "验证失败；凭据内容未显示。"
            }
        }
    }

    private func disconnect() {
        guard !busy, tokenState == .present else { return }
        do {
            try JavDBTokenVault.remove()
            tokenState = .absent
            verified = false
            username = ""
            password = ""
            message = "已移除本机令牌；服务端 session 未撤销。"
        } catch {
            message = "移除本机令牌失败；令牌状态未变更。"
        }
    }

    private func cancelOperation() {
        operation?.cancel()
        operation = nil
        operationID = nil
        busy = false
        password = ""
    }

    private func finishOperation(_ requestID: UUID) {
        guard operationID == requestID else { return }
        busy = false
        operation = nil
        operationID = nil
    }
}
