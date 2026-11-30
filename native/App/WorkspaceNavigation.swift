import SwiftUI

@MainActor
private struct WorkspaceMenuRow: View {
    let title: String
    let subtitle: String
    let symbol: String
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title3.weight(.medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 40, height: 40)
                .background(Color.accentColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
    }
}

@MainActor
struct LocalWorkspaceHome: View {
    @ObservedObject var model: WorkspaceModel
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("我的本地空间").font(.title2.bold())
                        Text("\(model.count) 条资料 · \(model.state)")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 12)
                    if !model.ready { Button("重新打开数据库", action: model.open) }
                }
                Section("资料管理") {
                    NavigationLink { NativeLibraryView(model: model) } label: {
                        WorkspaceMenuRow(title: "资料库", subtitle: "搜索、筛选、新增、导入和编辑", symbol: "books.vertical")
                    }.accessibilityIdentifier("local.library")
                    NavigationLink { PersonalLibraryView(model: model) } label: {
                        WorkspaceMenuRow(title: "收藏与清单", subtitle: "收藏、私人清单及资料状态", symbol: "heart")
                    }.accessibilityIdentifier("local.personal")
                }
                Section("知识与数据") {
                    NavigationLink { KnowledgeView(model: model) } label: {
                        WorkspaceMenuRow(title: "知识库与导出", subtitle: "Markdown、PDF、JSON、CSV、Notion", symbol: "square.and.arrow.up")
                    }.accessibilityIdentifier("local.knowledge")
                    NavigationLink { PrivateBackupView(model: model) } label: {
                        WorkspaceMenuRow(title: "备份与恢复", subtitle: "本机私人资料备份", symbol: "externaldrive")
                    }.accessibilityIdentifier("local.backup")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("本地")
            .onAppear { model.open() }
        }
    }
}

@MainActor
struct HierarchicalSettings: View {
    @ObservedObject var model: WorkspaceModel
    @Binding var appearance: String
    @Binding var privacyCover: Bool
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { ConnectionStatusView(model: model) } label: {
                        WorkspaceMenuRow(title: "账号管理", subtitle: "本机身份、授权及连接状态", symbol: "person.crop.circle")
                    }.accessibilityIdentifier("settings.accounts")
                    NavigationLink {
                        List {
                            NavigationLink { NativeLibraryView(model: model) } label: {
                                WorkspaceMenuRow(title: "导入资料", subtitle: "新增或导入本地 JSON", symbol: "square.and.arrow.down")
                            }
                            NavigationLink { KnowledgeView(model: model) } label: {
                                WorkspaceMenuRow(title: "导出与知识库", subtitle: "文件交付及授权连接", symbol: "square.and.arrow.up")
                            }
                            NavigationLink { PrivateBackupView(model: model) } label: {
                                WorkspaceMenuRow(title: "本机备份", subtitle: "导出及恢复私人资料", symbol: "externaldrive")
                            }
                        }.navigationTitle("数据管理").navigationBarTitleDisplayMode(.inline)
                    } label: {
                        WorkspaceMenuRow(title: "导入或导出数据", subtitle: "资料交换、备份与恢复", symbol: "arrow.left.arrow.right")
                    }.accessibilityIdentifier("settings.data")
                    NavigationLink {
                        List {
                            NavigationLink { AppIconPickerView() } label: {
                                WorkspaceMenuRow(title: "应用图标", subtitle: "选择九款可用图标", symbol: "app.badge")
                            }.accessibilityIdentifier("settings.icons")
                            Picker("外观模式", selection: $appearance) {
                                Text("跟随系统").tag("system")
                                Text("浅色").tag("light")
                                Text("深色").tag("dark")
                            }
                        }.navigationTitle("外观").navigationBarTitleDisplayMode(.inline)
                    } label: {
                        WorkspaceMenuRow(title: "外观", subtitle: "应用图标、主题与显示", symbol: "paintpalette")
                    }.accessibilityIdentifier("settings.appearance")
                    NavigationLink {
                        List {
                            NavigationLink {
                                List {
                                    Toggle("离开应用时遮挡内容", isOn: $privacyCover)
                                    Text("仅为界面遮挡，不是身份验证，也不能保证系统截图被阻止。")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }.navigationTitle("隐私保护").navigationBarTitleDisplayMode(.inline)
                            } label: {
                                WorkspaceMenuRow(title: "隐私保护", subtitle: "后台内容遮挡", symbol: "lock.shield")
                            }.accessibilityIdentifier("settings.privacy")
                            NavigationLink {
                                List {
                                    LabeledContent("存储", value: "独立本地 SQLite")
                                    LabeledContent("状态", value: model.state)
                                    LabeledContent("资料数量", value: "\(model.count)")
                                    Text("本机数据库独立；目前不支持跨端自动同步。")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }.navigationTitle("存储状态").navigationBarTitleDisplayMode(.inline)
                            } label: {
                                WorkspaceMenuRow(title: "存储状态", subtitle: "本地数据库信息", symbol: "internaldrive")
                            }
                        }.navigationTitle("高级设置").navigationBarTitleDisplayMode(.inline)
                    } label: {
                        WorkspaceMenuRow(title: "高级设置", subtitle: "隐私、存储及应用行为", symbol: "slider.horizontal.3")
                    }.accessibilityIdentifier("settings.advanced")
                }
                Section {
                    NavigationLink {
                        List {
                            LabeledContent("应用", value: "JavConnect")
                            LabeledContent("版本", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.21.0")
                            Text("Independent · Local-first · Privacy-first")
                                .font(.footnote).foregroundStyle(.secondary)
                        }.navigationTitle("关于").navigationBarTitleDisplayMode(.inline)
                    } label: {
                        WorkspaceMenuRow(title: "关于", subtitle: "版本与项目信息", symbol: "info.circle")
                    }.accessibilityIdentifier("settings.about")
                }
            }
            .listStyle(.plain)
            .navigationTitle("设置")
        }
    }
}
