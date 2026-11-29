import SwiftUI
import UIKit
import ImageIO
import ArchiveCore

@MainActor
final class OnlineCatalogModel: ObservableObject {
    @Published private(set) var films: [OnlineFilm] = []
    @Published private(set) var busy = false
    @Published private(set) var error: String?
    @Published private(set) var cached = false
    @Published private(set) var page = 1
    @Published private(set) var more = false
    @Published private(set) var applied = ""
    @Published private(set) var attempted = false
    private let service = FilmRegistry()
    private var request: Task<Void,Never>?

    func load(query: String, page number: Int = 1, refresh: Bool = false) {
        guard !busy else { return }
        busy = true
        attempted = true
        error = nil
        cached = false
        let term = query.trimmingCharacters(in:.whitespacesAndNewlines)
        request = Task {
            defer { busy = false; request = nil }
            do {
                let result = try await service.page(query:term,number:number,refresh:refresh)
                try Task.checkCancellation()
                films = result.films
                page = number; more = result.hasMore; applied = term
            } catch is CancellationError {
                error = "已取消，可重新查询。"
            } catch {
                let fallback = await service.cached(query:term,number:number)
                guard !Task.isCancelled else { return }
                films = fallback?.films ?? []
                cached = fallback != nil
                page = number; more = fallback?.hasMore ?? false; applied = term
                switch error as? FilmServiceError {
                case .rateLimited: self.error = "来源暂时限制请求，请稍后再试。"
                case .invalidQuery: self.error = "查询文字或页码不符合要求。"
                case .invalidResponse: self.error = "来源返回非预期数据，暂不继续请求。"
                default: self.error = "在线来源暂时不可用，请检查网络后重试。"
                }
            }
        }
    }
    func cancel() { request?.cancel() }
}

@MainActor
struct OnlineHomeView: View {
    @ObservedObject var workspace: WorkspaceModel
    @Binding var selection: Int
    @StateObject private var catalog = OnlineCatalogModel()
    @State private var query = ""
    @State private var offline = false
    @State private var history: [OnlineFilm] = []
    @State private var showHistory = false
    private let columns = [GridItem(.adaptive(minimum:100),spacing:12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    HStack {
                        TextField("搜索公开电影档案",text:$query)
                            .accessibilityIdentifier("online.search")
                            .submitLabel(.search).onSubmit { showHistory = false; catalog.load(query:query) }
                            .padding(10).background(.thinMaterial,in:RoundedRectangle(cornerRadius:10))
                        Button("搜索") { showHistory = false; catalog.load(query:query) }.buttonStyle(.borderedProminent).disabled(catalog.busy)
                    }
                    Picker("浏览方式",selection:$showHistory) {
                        Text("在线浏览").tag(false)
                        Text("足迹").tag(true)
                    }.pickerStyle(.segmented)
                    if showHistory {
                        HStack {
                            Text("本次会话的浏览足迹").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button("清除") { history = [] }
                        }
                    }
                    HStack(spacing:10) {
                        shortcut("全部","square.grid.2x2") { showHistory = false; query = ""; catalog.load(query:"") }
                        shortcut("个人","heart") { selection = 2 }
                        shortcut("本地","folder") { selection = 1 }
                        shortcut("设置","gearshape") { selection = 4 }
                    }
                    VStack(alignment:.leading,spacing:4) {
                        Text(showHistory ? "最近查看" : catalog.applied.isEmpty ? "精选电影档案" : "搜索结果").font(.title2.bold())
                        Text("美国国会图书馆 · 国家电影登记册精选 · 免账号")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("历史电影资料，不是商业影片最新发布或热度排行。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if catalog.busy {
                        HStack { ProgressView(); Text("正在请求官方来源"); Spacer(); Button("取消") { catalog.cancel() } }
                    }
                    if let error = catalog.error {
                        VStack(alignment:.leading,spacing:8) {
                            Text(error)
                            if catalog.cached { Text("显示本次会话缓存，可能不是最新数据。").font(.caption) }
                            Button("重试") { catalog.load(query:query,refresh:true) }.disabled(catalog.busy)
                        }.padding().frame(maxWidth:.infinity,alignment:.leading)
                            .background(.thinMaterial,in:RoundedRectangle(cornerRadius:12))
                    }
                    if !showHistory && !catalog.busy && catalog.error == nil && catalog.films.isEmpty && catalog.attempted {
                        ContentUnavailableView("没有匹配档案",systemImage:"film",description:Text("换一个电影名称或英文关键词。"))
                    }
                    LazyVGrid(columns:columns,spacing:16) {
                        ForEach(showHistory ? history : catalog.films) { film in
                            NavigationLink {
                                OnlineFilmDetail(film:film,workspace:workspace)
                                    .onAppear {
                                        history.removeAll { $0.id == film.id }
                                        history.insert(film,at:0)
                                        history = Array(history.prefix(30))
                                    }
                            } label: {
                                VStack(alignment:.leading,spacing:6) {
                                    RegistryCover(film:film)
                                    Text(film.title).font(.subheadline.weight(.medium)).lineLimit(2)
                                    Text(film.id).font(.caption).foregroundStyle(Color.accentColor).lineLimit(1)
                                    if let date = film.date { Text(date).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                                }.frame(maxWidth:.infinity,alignment:.leading)
                            }.buttonStyle(.plain)
                        }
                    }
                    if showHistory && history.isEmpty { Text("本次会话暂无浏览足迹").foregroundStyle(.secondary) }
                    if !showHistory && !catalog.films.isEmpty {
                        HStack {
                            Button("上一页") { catalog.load(query:catalog.applied,page:catalog.page-1) }.disabled(catalog.busy || catalog.page == 1)
                            Spacer()
                            Text("第 \(catalog.page) 页").font(.caption)
                            Spacer()
                            Button("下一页") { catalog.load(query:catalog.applied,page:catalog.page+1) }.disabled(catalog.busy || !catalog.more)
                        }.buttonStyle(.bordered)
                    }
                    Button("离线演示与本地入口") { offline = true }
                        .accessibilityIdentifier("online.offline")
                    Text("在线浏览不会自动保存到私人资料库。图片与资料权利以原始档案为准。").font(.footnote).foregroundStyle(.secondary)
                }.padding(16).frame(maxWidth:900).frame(maxWidth:.infinity)
            }.navigationTitle("JavConnect")
                .task { if !catalog.attempted { catalog.load(query:"") } }
                .toolbar {
                    ToolbarItem(placement:.topBarTrailing) {
                        Button { catalog.load(query:query,refresh:true) } label: { Image(systemName:"arrow.clockwise") }
                            .disabled(catalog.busy).accessibilityLabel("刷新在线资料")
                    }
                }
                .sheet(isPresented:$offline) {
                    PreviewHomeView(model:workspace,selection:$selection)
                        .overlay(alignment:.topTrailing) {
                            Button("关闭") { offline = false }.buttonStyle(.bordered).padding()
                        }
                        .onChange(of:selection) { _,_ in offline = false }
                }
        }
    }
    private func shortcut(_ title:String,_ icon:String,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            VStack(spacing:8) {
                Image(systemName:icon).font(.title2)
                Text(title).font(.caption)
            }.frame(maxWidth:.infinity).padding(.vertical,14)
                .background(.thinMaterial,in:RoundedRectangle(cornerRadius:12))
        }.buttonStyle(.plain)
    }
}

@MainActor
struct RegistryCover: View {
    let film: OnlineFilm
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius:12).fill(Color.secondary.opacity(0.10))
            if let image {
                Image(uiImage:image).resizable().scaledToFill()
            } else {
                VStack(spacing:8) {
                    Image(systemName:"film").font(.title2)
                    Text("档案缩略图").font(.caption2)
                }.foregroundStyle(.secondary)
            }
        }.aspectRatio(3/4,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:12))
            .accessibilityHidden(true)
            .task(id:film.thumbnail) {
                image = nil
                guard let url = film.thumbnail else { return }
                do {
                    let bytes = try await FilmRegistry.thumbnailData(url)
                    guard !Task.isCancelled,
                          let source = CGImageSourceCreateWithData(bytes as CFData,nil),
                          let thumb = CGImageSourceCreateThumbnailAtIndex(source,0,[
                            kCGImageSourceCreateThumbnailFromImageAlways:true,
                            kCGImageSourceThumbnailMaxPixelSize:600,
                            kCGImageSourceCreateThumbnailWithTransform:true
                          ] as CFDictionary) else { return }
                    image = UIImage(cgImage:thumb)
                } catch { /* Keep labeled placeholder. */ }
            }
    }
}

@MainActor
struct OnlineFilmDetail: View {
    let film: OnlineFilm
    @ObservedObject var workspace: WorkspaceModel
    @State private var savedMessage = ""
    @State private var confirm = false
    @State private var favoriteOnSave = false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Text(film.title).font(.largeTitle.bold()).textSelection(.enabled)
                RegistryCover(film:film).frame(maxWidth:300).frame(maxWidth:.infinity)
                VStack(alignment:.leading,spacing:12) {
                    LabeledContent("档案编号",value:film.id)
                    if let date = film.date { LabeledContent("档案日期",value:date) }
                    LabeledContent("来源",value:"Library of Congress")
                    if !film.contributors.isEmpty {
                        Text("相关创作者").font(.headline)
                        Text(film.contributors.joined(separator:" · "))
                    }
                }.padding().background(.thinMaterial,in:RoundedRectangle(cornerRadius:14))
                if let summary = film.summary,!summary.isEmpty {
                    Text("档案简介").font(.title2.bold())
                    Text(summary).textSelection(.enabled)
                }
                Link("原始档案与权利说明",destination:film.sourceURL)
                Toggle("保存时加入收藏",isOn:$favoriteOnSave)
                Button("保存至私人资料库",systemImage:"square.and.arrow.down") { confirm = true }
                    .buttonStyle(.borderedProminent).disabled(!workspace.ready)
                if !savedMessage.isEmpty { Text(savedMessage).font(.caption).foregroundStyle(.secondary) }
                Text("详情使用在线检索结果中的公开元数据。未提供评分、评论或影片播放。").font(.footnote).foregroundStyle(.secondary)
            }.padding(16).frame(maxWidth:800).frame(maxWidth:.infinity)
        }.navigationTitle("电影档案").navigationBarTitleDisplayMode(.inline)
            .alert("保存选定档案？",isPresented:$confirm) {
                Button("保存") {
                    do {
                        let record = try LocalRecord(source:"loc-film-registry",externalID:film.id,title:film.title)
                        let info = try ReferenceInfo(category:.history,summary:film.summary ?? "")
                        let inserted = try workspace.addReference(record,info:info)
                        if favoriteOnSave {
                            try workspace.catalog().setFavorite(record,enabled:true)
                        }
                        savedMessage = favoriteOnSave ? "已保存至收藏" : (inserted ? "已保存" : "已存在，未覆盖")
                    } catch { savedMessage = "无法保存，请检查本地资料库。" }
                }
                Button("取消",role:.cancel) {}
            } message: { Text("只保存资料字段，不复制图片或影片。") }
    }
}
