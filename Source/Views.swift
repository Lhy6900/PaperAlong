import SwiftUI
import PDFKit
import UniformTypeIdentifiers
struct PrimaryAction:ButtonStyle {
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.system(size:13,weight:.medium)).foregroundStyle(.white)
            .padding(.horizontal,12).frame(height:29)
            .background(night.opacity(enabled ? (configuration.isPressed ? 0.80:1):0.4),in:RoundedRectangle(cornerRadius:7,style:.continuous))
            .contentShape(Rectangle())
    }
}
struct Tutor:View {
    var size:CGFloat=36
    var body:some View {
        Image(nsImage:CompanionIcon.image(for:Brand.theme)).resizable().interpolation(.high).aspectRatio(contentMode:.fit).frame(width:size,height:size).accessibilityHidden(true)
    }
}
struct Tool:View {
    let symbol:String
    var label=""
    let hint:String
    let run:()->Void
    @Environment(\.isEnabled) private var enabled
    @State private var over=false
    var body:some View {
        Button(action:run){
            HStack(spacing:6){
                Image(systemName:symbol).frame(width:16)
                if !label.isEmpty {Text(label)}
            }.font(.system(size:13,weight:.medium)).foregroundStyle(over ? accent:ink)
             .padding(.horizontal,6).frame(height:28)
             .background(over ? accent.opacity(0.09):Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
        }.buttonStyle(TouchStyle()).opacity(enabled ? 1:0.32).respond(to:over).onHover{over=$0}.help(hint).accessibilityLabel(hint)
    }
}
struct ReaderBar:View {
    @ObservedObject var s:Store
    @State var chapters=false
    @State var number=""
    @FocusState var editing:Bool
    @State var find=false
    @State var query=""
    var body:some View {
        GeometryReader { geo in
        HStack(spacing:0) {
            if geo.size.width<505 { CompanionPortrait(.reader,size:26) } else {ColumnHeading(.reader)}
            ToolbarRule().padding(.horizontal,geo.size.width<580 ? 7:13)
            HStack(spacing:2){
            Tool(symbol:"list.bullet.indent",label:geo.size.width<580 ? "":"目录",hint:"章节目录"){chapters=true}
                .popover(isPresented:$chapters,arrowEdge:.bottom){
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:2){
                            ForEach(Array(s.index.toc.enumerated()),id:\.offset){_,c in
                                Button {
                                    chapters=false
                                    let q=c.title.lowercased().filter{$0.isLetter}
                                    if let t=s.index.blocks.first(where:{abs($0.page-c.page)<=1 && $0.text.count<c.title.count+22 && $0.text.lowercased().filter{$0.isLetter}==q}),
                                       let k=s.index.blocks.firstIndex(where:{$0.id==t.id}), k+1<s.index.blocks.count {
                                        s.select(s.index.blocks[k+1],reveal:true)
                                    } else {s.go(c.page)}
                                } label:{
                                    HStack{Text(c.title).fontWeight(c.level==1 ? .semibold:.regular).multilineTextAlignment(.leading)
                                        Spacer();Text("\(c.page)").monospacedDigit().foregroundStyle(muted)}
                                    .padding(.leading,CGFloat(max(c.level-1,0))*14).padding(.vertical,5).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            }
                        }.padding()
                    }.frame(width:390,height:440)
                }.disabled(s.index.toc.isEmpty)
            Tool(symbol:"magnifyingglass",hint:"搜索原文"){find=true}
                .keyboardShortcut("f").popover(isPresented:$find){
                    VStack{
                        TextField("搜索论文中的文字",text:$query).textFieldStyle(.roundedBorder)
                        let hits=s.index.blocks.filter{!query.isEmpty && $0.text.localizedCaseInsensitiveContains(query)}
                        List(hits.prefix(120)){t in
                            Button{find=false;s.select(t,reveal:true)} label:{
                                VStack(alignment:.leading){Text("第 \(t.page) 页").foregroundStyle(accent)
                                    Text(t.text).lineLimit(3).multilineTextAlignment(.leading)}
                            }.buttonStyle(.plain)
                        }
                        if !query.isEmpty {Text("找到 \(hits.count) 处").foregroundStyle(.secondary)}
                    }.padding().frame(width:380,height:370)
                }
            Button{s.cropping.toggle()}label:{
                HStack(spacing:5){
                    Image(systemName:s.cropping ? "xmark":"viewfinder").frame(width:16)
                    if geo.size.width>=580 {Text(s.cropping ? "取消":"框选")}
                }.font(.system(size:13,weight:.medium)).padding(.horizontal,7).frame(height:28)
                    .foregroundStyle(s.cropping ? Color.white:ink)
                    .background(s.cropping ? accent:Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
            }.buttonStyle(TouchStyle()).respond(to:s.cropping).help("在原文上拖动选取图表或公式").accessibilityLabel(s.cropping ? "取消框选":"框选图表或公式")
            }
            Spacer(minLength:2)
            HStack(spacing:2) {
            Tool(symbol:"chevron.left",hint:"上一页"){s.go(s.page-1)}.disabled(s.page<=1)
            TextField("页",text:$number).frame(width:(s.book?.pages ?? 0)>999 ? 44:35,height:25).multilineTextAlignment(.center)
                .textFieldStyle(.plain).font(.system(size:13,weight:.semibold)).monospacedDigit()
                .foregroundStyle(accent).background(selectedTint.opacity(editing ? 1:0.57),in:RoundedRectangle(cornerRadius:7))
                .accessibilityLabel("当前页码")
                .focused($editing).onSubmit{
                    if let n=Int(number.trimmingCharacters(in:.whitespacesAndNewlines)),n>0,n<=(s.book?.pages ?? 0){s.go(n)}
                    editing=false; number=String(s.page)
                }.onAppear{number=String(s.page)}.onChange(of:s.page){_,p in number=String(p)}
                .onChange(of:s.book?.id){_,_ in editing=false;number=String(s.page)}
                .onChange(of:editing){_,yes in if !yes{number=String(s.page)}}
            if let book=s.book,book.pages>1 {
                PageScrubber(page:s.page,total:book.pages,chapters:s.index.toc) {n in
                    editing=false
                    s.go(n)
                }.id(book.id).padding(.horizontal,4)
            } else {Text("/").foregroundStyle(muted)}
            Text("\(s.book?.pages ?? 0)").foregroundStyle(muted).monospacedDigit().fixedSize()
            Tool(symbol:"chevron.right",hint:"下一页"){s.go(s.page+1)}.disabled(s.page>=(s.book?.pages ?? 0))
            }
            Spacer(minLength:2)
            ButtonCluster {
            Tool(symbol:"minus",hint:"缩小原文"){s.magnify(-0.15)}
            Button(s.zoom==1 ? "适宽":"\(Int((s.zoom*100).rounded()))%"){s.magnify(0)}.font(.system(size:12,weight:.medium)).buttonStyle(.plain).frame(width:38,height:28).help("适应栏宽")
            Tool(symbol:"plus",hint:"放大原文"){s.magnify(0.15)}
            }
        }.padding(.horizontal,geo.size.width<580 ? 10:16).frame(height:51).background(card)
        }.frame(height:51)
    }
}
private struct ReadingStart:View {
    @ObservedObject var s:Store
    var body:some View {
        let working=s.isGenerating
        let excerpt=s.showExcerpt ? s.selection:nil
        GeometryReader { space in
            ScrollView {
                VStack(spacing:14) {
                    if s.index.blocks.isEmpty {
                        Label("这份 PDF 没有可选文字，请在左侧框选。",systemImage:"viewfinder")
                            .foregroundStyle(muted)
                    } else if working {
                        ProgressView().controlSize(.small)
                        Text("正在生成逐段伴读…").foregroundStyle(muted)
                    } else if s.canStartReading && excerpt==nil {
                        ReadingOpening()
                    } else if !s.active.isEmpty,s.visuals.contains(where:{$0.kind=="algorithm"}) {
                        Text("本版的算法讲解在「图表与公式」中。").foregroundStyle(muted)
                    } else if !s.active.isEmpty {
                        Text("本版尚无段落讲解，可从右上角查看进度。").foregroundStyle(muted)
                    }
                    if let block=excerpt {
                        VStack(alignment:.leading,spacing:11){
                            HStack{
                                Button{s.select(block,reveal:true)}label:{
                                    Label("第 \(block.page) 页",systemImage:"arrow.up.left")
                                        .font(.system(size:12,weight:.medium)).foregroundStyle(accent)
                                }.buttonStyle(.plain).help("定位到左侧原文")
                                Spacer()
                                AskButton(label:"追问这段"){s.ask(block)}
                                Tool(symbol:"xmark",hint:"收起选段"){s.showExcerpt=false}
                            }
                            Text(block.text).font(.system(size:15,design:.serif)).lineSpacing(4).lineLimit(6)
                                .frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
                        }.padding(16).background(card,in:RoundedRectangle(cornerRadius:15))
                         .overlay(RoundedRectangle(cornerRadius:15).stroke(ink.opacity(0.065)).allowsHitTesting(false))
                         .contextMenu{Button("复制原文 ID"){copy(block.id)}}.padding(.top,8)
                    }
                }.foregroundStyle(ink).frame(maxWidth:460).padding(24)
                 .frame(maxWidth:.infinity,minHeight:space.size.height * (excerpt==nil ? 0.84:0.74))
            }
        }.background {if excerpt==nil && !working {ReadingGlow()}}
    }
}
struct Reading:View {
    @ObservedObject var s:Store
    var body:some View {
        VStack(spacing:0){
            InsightBar(s:s).disabled(s.book==nil)
            Divider()
            if s.book==nil {
                VStack(spacing:14){
                    Tutor(size:90)
                    Text("打开一篇论文开始阅读").font(.headline).foregroundStyle(ink)
                    Text("点击左上角「论文库」，或把 PDF、Word 文档拖到窗口里。").font(.callout).foregroundStyle(muted)
                }.frame(maxWidth:.infinity,maxHeight:.infinity).background(ReadingGlow())
            } else if s.historyOpen,let book=s.book {
                FollowUps(s:s,book:book,index:s.discussions).id(book.id)
            } else if s.visualsOpen {
                VisualSequence(s:s)
            } else if s.insightOpen {
                InsightPanel(s:s)
            } else if s.showsReadingStart {
                ReadingStart(s:s)
            } else {
                Passages(s:s).id(s.book?.id)
            }
        }.background(paper)
    }
}
struct BookInfo:View {
    let book:Book
    @ObservedObject var s:Store
    @State var copied:String=""
    @Environment(\.dismiss) var dismiss
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack{
                Text("论文详情").foregroundStyle(accent).fontWeight(.semibold)
                Spacer()
                PaperActions(book:book,s:s)
                Tool(symbol:"xmark",hint:"关闭详情"){dismiss()}
            }
            Text(book.title).font(.title2.bold()).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            if let original=book.originalTitle {
                Text("原名  "+original).font(.callout).foregroundStyle(muted).textSelection(.enabled).lineLimit(3)
            }
            Text((book.category ?? "未分类")+"   ·   \(book.pages) 页   ·   "+book.id).foregroundStyle(muted).textSelection(.enabled)
            if let added=book.addedDate {
                Text((book.addedAt==nil ? "加入时间（估计）  ":"加入时间  ")+stamp(added.timeIntervalSince1970))
                    .font(.callout).foregroundStyle(muted)
            }
            if !book.author.isEmpty{Text(book.author).lineLimit(3).foregroundStyle(muted)}
            Divider()
            Text("文件路径").fontWeight(.medium)
            ScrollView {
                VStack(alignment:.leading,spacing:15){
                    ForEach([book.path]+book.paths.filter{$0 != book.path},id:\.self){path in
                        VStack(alignment:.leading,spacing:8){
                            Text(path).font(.system(size:13,design:.monospaced)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading)
                            HStack{
                                Button(copied==path ? "已复制":"复制路径"){copy(path);copied=path}
                                Button("在访达中显示"){NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:path)])}
                            }.controlSize(.small)
                        }
                    }
                }
            }.frame(height:book.paths.count>1 ? 205:105)
        }.padding(22).frame(width:520)
    }
}
struct BookLine:View {
    let b:Book
    @ObservedObject var s:Store
    let mark:PaperMark
    let rename:()->Void
    let comment:()->Void
    @State var hover=false
    @State var info=false
    var body:some View{
        let commentHint=mark.hasComment ? "查看或编辑备注":"添加备注"
        HStack(spacing:7){
            Button{s.openBook(b)}label:{
                HStack(spacing:13){
                    PaperCover(book:b).modifier(CoverLift(hover:hover))
                    VStack(alignment:.leading,spacing:4) {
                        Text(b.title).lineLimit(2).font(.system(size:14,weight:.semibold)).multilineTextAlignment(.leading).foregroundStyle(b.id==s.book?.id ? night:ink)
                        HStack(spacing:7){
                            if s.hasNotes.contains(b.id){Image(systemName:"book.fill").foregroundStyle(detailInk).help("已伴读")}
                            Text("\(b.pages) 页").fixedSize()
                            Text("·")
                            Text(mark.hasComment ? mark.comment.trimmingCharacters(in:.whitespacesAndNewlines):b.category ?? "未分类").lineLimit(1)
                        }.font(.system(size:12)).foregroundStyle(muted)
                    }
                    Spacer(minLength:4)
                    VStack(alignment:.trailing,spacing:4) {
                        Text(b.addedLabel).foregroundStyle(muted).font(.caption).monospacedDigit().fixedSize()
                            .help(b.addedAt==nil ? "旧版未记录加入时间，按本机索引或文件创建时间估计":"加入论文库的日期")
                        if let task=s.readings[b.id],task.running || task.report {
                            ReadingStatusText(run:task.run,problem:task.problem)
                        }
                    }
                }.padding(.vertical,10).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help(b.title)
            PaperStar(book:b,s:s)
            Button(action:rename){
                Image(systemName:"pencil").foregroundStyle(muted).frame(width:22,height:27).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("重命名论文").help("重命名论文")
            Button(action:comment) {
                Image(systemName:mark.hasComment ? "note.text":"note.text.badge.plus")
                    .font(.system(size:13,weight:.medium))
                    .foregroundStyle(mark.hasComment ? accent:muted)
                    .frame(width:24,height:27)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).help(commentHint).accessibilityLabel(commentHint)
            Button{info=true} label:{Image(systemName:"info.circle").foregroundStyle(muted).frame(width:22,height:25).contentShape(Rectangle())}.buttonStyle(.plain).help("论文详情与文件路径")
                .popover(isPresented:$info){BookInfo(book:b,s:s)}
        }.padding(.horizontal,9)
            .background(selectionWash.opacity(b.id==s.book?.id ? 1:hover ? 0.50:0),in:RoundedRectangle(cornerRadius:10))
            .overlay(alignment:.bottom){if b.id != s.book?.id {Divider().padding(.leading,60).opacity(0.55)}}
            .respond(to:hover).onHover{hover=$0}.contextMenu{
                Button("重命名…",action:rename)
                Button(commentHint,action:comment)
                Button("论文详情"){info=true}
                Button("在访达中显示"){NSWorkspace.shared.activateFileViewerSelecting([b.url])}
                Button("复制路径"){copy(b.path)}
                Button("复制论文 ID"){copy(b.id)}
            }
    }
}
private enum LibraryGroup:Hashable {
    case all,starred,commented,read,topic(String)
    static let shortcuts:[LibraryGroup]=[.all,.starred,.commented,.read]
    var name:String {
        switch self{
        case .all:return "全部"
        case .starred:return "我的收藏"
        case .commented:return "有备注"
        case .read:return "已伴读"
        case .topic(let topic):return topic
        }
    }
    var icon:String? {
        switch self {
        case .all:return "books.vertical"
        case .starred:return "star.fill"
        case .commented:return "note.text"
        case .read:return "book.fill"
        case .topic:return nil
        }
    }
}
struct Library:View {
    @ObservedObject var s:Store
    @ObservedObject private var marks=PaperMarks.shared
    @State var filter=""
    @State private var group=LibraryGroup.all
    @State private var commenting:Book?
    @State private var renaming:Book?
    @State private var folders=false
    @AppStorage("library.sort.v2") private var order=LibraryOrder.newest
    @State private var hovering=false
    private var categories:[LibraryGroup] {
        let topics=Set(s.books.map{$0.category ?? "未分类"})
        return LibraryGroup.shortcuts+topics.sorted().map(LibraryGroup.topic)
    }
    private func matches(_ b:Book)->Bool {
        switch group {
        case .all:return true
        case .starred:return marks[b.id].starred
        case .commented:return marks[b.id].hasComment
        case .read:return s.hasNotes.contains(b.id)
        case .topic(let name):return name==(b.category ?? "未分类")
        }
    }
    private var results:[Book] {
        let query=filter.trimmingCharacters(in:.whitespacesAndNewlines)
        return s.books.filter{b in
            guard matches(b) else{return false}
            if query.isEmpty{return true}
            let fields=[b.title,b.originalTitle ?? "",b.id,b.author,b.category ?? "",marks[b.id].comment]+b.paths
            return fields.contains{$0.localizedCaseInsensitiveContains(query)}
        }.sorted(by:order.precedes)
    }
    var body:some View {
        let rows=results
        let groups=categories
        let counts=s.books.reduce(into:[LibraryGroup:Int]()){ totals,b in
            totals[.all,default:0]+=1
            totals[.topic(b.category ?? "未分类"),default:0]+=1
            if s.hasNotes.contains(b.id){totals[.read,default:0]+=1}
            if marks[b.id].starred {totals[.starred,default:0]+=1}
            if marks[b.id].hasComment {totals[.commented,default:0]+=1}
        }
        VStack(spacing:0){
            HStack(spacing:8){
                Tutor(size:52)
                VStack(alignment:.leading,spacing:2){
                    Text(Brand.title).font(.system(size:18,weight:.bold)).foregroundStyle(night).lineLimit(1).fixedSize()
                    Text(Brand.slogan).font(.system(size:12.5,weight:.medium,design:.serif)).italic()
                        .foregroundStyle(detailInk).fixedSize()
                }.fixedSize()
                Spacer()
                HStack(spacing:6){
                    Image(systemName:"magnifyingglass").foregroundStyle(muted)
                    TextField("搜索论文、作者或备注",text:$filter).textFieldStyle(.plain)
                    if !filter.isEmpty {
                        Button{filter=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(muted)}.buttonStyle(.plain).help("清空搜索")
                    }
                }.padding(.horizontal,10).frame(width:192,height:32).background(card.opacity(0.8),in:Capsule())
                    .overlay(Capsule().strokeBorder(ink.opacity(0.10)).allowsHitTesting(false))
                Tool(symbol:"folder",label:"文件夹",hint:"主文件夹、同步与整理"){folders=true}
                    .popover(isPresented:$folders){FolderBar(s:s).frame(width:590).padding(.vertical,5)}
                Button{s.choose()}label:{
                    Label("导入论文",systemImage:"plus").font(.system(size:13,weight:.semibold))
                        .padding(.horizontal,14).frame(height:32)
                }.buttonStyle(CompanionButtonStyle()).help("导入 PDF、Word 文档或文件夹")
                Button{s.library=false}label:{
                    Image(systemName:"xmark").font(.system(size:12,weight:.semibold)).foregroundStyle(muted)
                        .frame(width:28,height:28).background(ink.opacity(0.05),in:Circle()).contentShape(Rectangle())
                }.buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("关闭论文库").help("关闭")
            }.padding(.horizontal,17).frame(height:75).background(WindowWash()).disabled(!s.busy.isEmpty)
            HStack(spacing:0){
                VStack(spacing:6){
                    ScrollView {
                        VStack(alignment:.leading,spacing:4){
                            Text("论文库").font(.system(size:12,weight:.semibold)).foregroundStyle(muted).padding(.horizontal,10).padding(.vertical,5)
                            ForEach(groups,id:\.self){cat in
                                if cat==groups.dropFirst(LibraryGroup.shortcuts.count).first {
                                    Text("研究主题").font(.system(size:12,weight:.semibold)).foregroundStyle(muted)
                                        .padding(.horizontal,10).padding(.top,14).padding(.bottom,4)
                                }
                                Button {group=cat} label:{
                                    HStack {
                                        if let icon=cat.icon {Image(systemName:icon).font(.callout).frame(width:16).foregroundStyle(cat == .starred ? starInk:accent)}
                                        else {Image(systemName:"folder").font(.callout).frame(width:16).foregroundStyle(muted)}
                                        Text(cat.name).lineLimit(2).multilineTextAlignment(.leading)
                                        Spacer(minLength:2)
                                        Text("\(counts[cat] ?? 0)").font(.caption).monospacedDigit()
                                    }.padding(.horizontal,9).frame(minHeight:31).foregroundStyle(group==cat ? accent:ink)
                                        .fontWeight(group==cat ? .semibold:.regular)
                                        .background(markerColor.opacity(group==cat ? 0.22:0),in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }.padding(10).frame(width:178).background(LinearGradient(colors:[panelTint,selectedTint.opacity(0.64)],startPoint:.top,endPoint:.bottom))
                VStack(spacing:0){
                HStack(spacing:7){
                    Text(group == .all ? "全部论文":group.name).font(.system(size:18,weight:.bold)).lineLimit(1).foregroundStyle(ink)
                    Text("\(rows.count) 篇").foregroundStyle(muted).font(.callout).monospacedDigit()
                    Spacer()
                    AIOrganizationButton(s:s)
                    Menu {
                        Picker("排序方式",selection:$order){
                            ForEach(LibraryOrder.allCases,id:\.self){item in Text(item.rawValue).tag(item)}
                        }.pickerStyle(.inline).labelsHidden()
                    }label:{
                        Label(order.rawValue,systemImage:"arrow.up.arrow.down").font(.callout.weight(.medium))
                    }.menuStyle(.borderlessButton).fixedSize().foregroundStyle(accent).help("论文排序")
                }.padding(.horizontal,20).frame(height:49).background(card)
                Divider().padding(.horizontal,14)
                ScrollView{
                    LazyVStack(alignment:.leading,spacing:1){
                        ForEach(rows){b in BookLine(b:b,s:s,mark:marks[b.id],rename:{renaming=b}){commenting=b}}
                        if rows.isEmpty {
                            VStack(spacing:12){
                                if s.books.isEmpty {LeafCompanions(width:112)}
                                else {Image(systemName:"magnifyingglass").font(.title).foregroundStyle(accent)}
                                Text(s.books.isEmpty ? "导入第一篇论文":emptyTitle).font(.headline)
                                if s.books.isEmpty {
                                    Text("拖入 PDF、Word 文档或文件夹，或在下方粘贴 arXiv 链接").foregroundStyle(muted)
                                } else {
                                    Button("查看全部论文"){filter="";group = .all}
                                }
                            }.frame(maxWidth:.infinity).padding(.top,83)
                        }
                    }.padding(.horizontal,10).padding(.vertical,4)
                }.id(group.name+"."+filter+order.rawValue).frame(maxWidth:.infinity).background(card)
                }.background(card).clipShape(RoundedRectangle(cornerRadius:14))
                    .shadow(color:ink.opacity(0.055),radius:7,y:2).padding([.trailing,.bottom],10)
            }
            .background(panelTint).disabled(!s.busy.isEmpty)
            Divider()
            HStack{
                if !s.busy.isEmpty {
                    ProgressView().controlSize(.small)
                    Text(s.busy).monospacedDigit().lineLimit(1).foregroundStyle(accent)
                    LibraryCancel(s:s)
                }
                else {
                    Text(s.scanInfo.isEmpty ? "拖入 PDF、Word 文档或文件夹即可加入论文库":s.scanInfo).foregroundStyle(muted).lineLimit(1)
                }
                Spacer()
                TextField("粘贴 arXiv 链接或编号",text:$s.arxiv).textFieldStyle(.roundedBorder).frame(width:220).onSubmit{addLink()}.disabled(!s.busy.isEmpty)
                Button("添加论文"){addLink()}.buttonStyle(PrimaryAction()).disabled(!s.busy.isEmpty || s.arxiv.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }.padding(.horizontal,19).frame(height:51).background(paper)
        }.frame(width:805,height:565).foregroundStyle(ink).background(card).tint(accent).interactiveDismissDisabled(!s.busy.isEmpty)
        .tourOverlay(s,library:true)
        .paperDrop(s,hovering:$hovering)
        .sheet(item:$commenting){book in PaperComment(book:book)}
        .sheet(item:$renaming){book in RenamePaper(s:s,book:book)}
        .onAppear{if s.busy.isEmpty && s.folderPath.isEmpty {s.setFolder()}}
        .onChange(of:s.busy){_,new in if new.isEmpty && s.folderPath.isEmpty && s.error.isEmpty {s.setFolder()}}
        .sheet(item:$s.proposal){plan in OrganizationPreview(s:s,plan:plan)}
        .sheet(isPresented:$s.libraryAdvanced){AdvancedOptions(s:s,initial:"classify")}
        .onChange(of:groups){_,cats in if !cats.contains(group){group = .all}}
    }
    private var emptyTitle:String {
        if filter.isEmpty {
            switch group {
            case .starred:return "点击论文旁的星号，或在阅读页点「收藏」"
            case .commented:return "在论文库或阅读页点「备注」，写下你的想法"
            case .read:return "还没有生成伴读的论文"
            default:break
            }
        }
        return "没有匹配的论文"
    }
    func addLink(){
        let v=s.arxiv.trimmingCharacters(in:.whitespacesAndNewlines)
        if !v.isEmpty {s.scan([v])}
    }
}
struct Reader:View {
    @State private var renaming:Book?
    @ObservedObject var s:Store
    @State private var hovering=false
    var body:some View {
        VStack(spacing:0) {
            GeometryReader { top in
            let compact=top.size.width < 1050
            HStack(spacing:compact ? 6:10){
                Button{s.library=true}label:{
                    HStack(spacing:5){
                        Tutor(size:37)
                        Text("论文库").font(.system(size:13,weight:.semibold))
                    }.padding(.trailing,8).frame(height:38).contentShape(Rectangle())
                }.buttonStyle(TouchStyle()).foregroundStyle(ink).fixedSize()
                    .help("打开论文库  ⌘L")
                ToolbarRule()
                if let book=s.book {
                    Button{renaming=book}label:{
                            VStack(alignment:.leading,spacing:2){
                                Text(book.title).font(.system(size:14,weight:.semibold))
                                    .lineLimit(1).truncationMode(.tail).foregroundStyle(night)
                                Text([book.category,"\(book.pages) 页",book.author.isEmpty ? nil:book.author].compactMap{$0}.joined(separator:"  ·  "))
                                    .lineLimit(1).font(.system(size:11.5)).foregroundStyle(muted)
                            }.padding(.leading,4).frame(height:42).contentShape(Rectangle())
                    }.buttonStyle(TouchStyle(scale:0.993)).help(book.title+"\n点击重命名")
                        .accessibilityLabel(book.title+"，重命名论文").disabled(!s.busy.isEmpty)
                    Button{s.detailBook=book}label:{
                        Image(systemName:"info.circle").foregroundStyle(muted).frame(width:22,height:28)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).help("查看论文详情与文件路径")
                        .accessibilityLabel("查看论文详情与文件路径")
                        .popover(item:$s.detailBook){b in BookInfo(book:b,s:s)}
                } else {
                    Text(Brand.title).font(.headline).foregroundStyle(ink)
                }
                if let book=s.book {PaperActions(book:book,s:s,compact:true).id(book.id)}
                Spacer(minLength:0)
                if let b=s.book {
                    ReadingBar(s:s,narrow:top.size.width<1130,compact:compact).id(b.id).fixedSize().layoutPriority(1)
                }
            }.padding(.horizontal,compact ? 9:16).frame(height:60).background(WindowWash())
            }.frame(height:60)
            Divider()
            HSplitView {
                VStack(spacing:0){
                    ReaderBar(s:s).zIndex(1)
                    Divider()
                    DocumentPane(pdf:s.pdf,palette:Brand.theme).frame(maxWidth:.infinity,maxHeight:.infinity)
                        .overlay(alignment:.top){
                            if s.cropping {
                                Text("拖动框选图表或公式 · Esc 取消").font(.callout).padding(.horizontal,15).padding(.vertical,8)
                                    .background(.regularMaterial,in:Capsule()).padding(.top,8).allowsHitTesting(false)
                                    .transition(.opacity.combined(with:.offset(y:-6)))
                            }
                        }.respond(to:s.cropping,with:Motion.slide)
                }.frame(minWidth:450,idealWidth:760,maxWidth:.infinity)
                VStack(spacing:0) {
                    Reading(s:s).frame(maxHeight:.infinity)
                    BackgroundReadings(s:s)
                }.frame(minWidth:374,idealWidth:468,maxWidth:.infinity)
            }
        }.frame(minWidth:865,minHeight:570)
        .overlay(alignment:.bottom){
            ZStack {
                if !s.message.isEmpty || !s.busy.isEmpty {
                    HStack(spacing:9){
                        if !s.busy.isEmpty {ProgressView().controlSize(.small)}
                        Text(s.busy.isEmpty ? s.message:s.busy).contentTransition(.opacity)
                        LibraryCancel(s:s)
                    }.padding(.horizontal,20).padding(.vertical,10).background(.regularMaterial,in:Capsule())
                        .overlay(Capsule().stroke(ink.opacity(0.12)))
                        .shadow(color:ink.opacity(0.09),radius:6,y:3)
                        .transition(.opacity.combined(with:.offset(y:9)))
                }
            }.padding(.bottom,30).allowsHitTesting(s.libraryJob != nil)
                .respond(to:s.message.isEmpty && s.busy.isEmpty,with:Motion.settle)
        }.tourOverlay(s)
        .paperDrop(s,hovering:$hovering)
        .sheet(isPresented:$s.library){Library(s:s)}
        .sheet(item:$renaming){book in RenamePaper(s:s,book:book)}
        .sheet(isPresented:$s.advanced){AdvancedOptions(s:s,initial:s.visualsOpen ? "visual":s.guideOpen ? "guide":"reading")}
        .onChange(of:s.error){_,err in
            if !err.isEmpty {DispatchQueue.main.async{let alert=NSAlert();alert.messageText=Brand.title;alert.informativeText=err;alert.runModal();s.error=""}}
        }
        .tint(accent)
    }
}
