import SwiftUI
import ArchiveCore

/// Reads the optional local connection state without making a request or changing the database.
@MainActor
struct HomeJavDBSourceLink: View {
    @ObservedObject var model: WorkspaceModel

    private enum ConnectionState {
        case loading, absent, stored, unavailable

        var label: String {
            switch self {
            case .loading: return "读取中"
            case .absent: return "未配置"
            case .stored: return "本机令牌已保存"
            case .unavailable: return "凭据暂不可读"
            }
        }
    }

    @State private var state: ConnectionState = .loading

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink {
                if state == .stored {
                    OnlineCatalogSearchView(repository: model.onlineCatalog, workspace: model,
                                             historyStore: model.browsingHistory)
                } else {
                    JavDBConnectionView(onStatusChange: reload)
                }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "network")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("JavDB").font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(state.label).font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(state == .loading)
            .accessibilityIdentifier("home.javdb")
            Divider().frame(height: 28)
            NavigationLink {
                JavDBConnectionView(onStatusChange: reload)
            } label: {
                Image(systemName: "person.crop.circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("管理 JavDB 连接")
            .accessibilityIdentifier("home.javdb.manage")
        }
        .padding(10)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.10)) }
        .onAppear(perform: reload)
    }

    private func reload() {
        do {
            state = try JavDBTokenVault.read() == nil ? .absent : .stored
        } catch {
            state = .unavailable
        }
    }
}
