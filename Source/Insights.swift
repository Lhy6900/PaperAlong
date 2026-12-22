import SwiftUI
import PDFKit

struct Visual:Decodable,Identifiable {
    let id,kind,label,caption,anchor:String
    let page:Int
    let rect:[Double]
    var members:[String]?
    var raster:Bool?
    func needsTranslation(_ previous:Visual?)->Bool {
        guard raster==true,let old=previous?.rect,old.count==4,rect.count==4 else{return false}
        let width=max(0,min(rect[2],old[2])-max(rect[0],old[0]))
        let height=max(0,min(rect[3],old[3])-max(rect[1],old[1]))
        return width*height<0.8*(rect[2]-rect[0])*(rect[3]-rect[1])
    }
    var block:Block {Block(id:id,text:caption,page:page,rect:rect,lines:nil)}
    var icon:String {
        switch kind {case "algorithm":return "chevron.left.forwardslash.chevron.right";case "table": return "tablecells";case "equation":return "function";case "crop":return "viewfinder";default:return "photo"}
    }
    var title:String {label+" · 第 \(page) 页"}
}
struct Insight:Decodable,Identifiable {
    struct Part:Decodable,Equatable {let title,text:String}
    struct Link:Decodable {let target,reason:String;let page:Int}
    let id,target,agent,model,effort:String
    let item:Visual?
    let created:Double
    let sections:[Part]
    let links:[Link]
    var author:String {[agent,modelSummary(model,effort)].filter{!$0.isEmpty}.joined(separator:" · ")}
}
struct InsightArchive:Decodable {let paper:String;let records:[Insight]}
extension Store {
    var visualList:[Visual]{
        var seen=Set<String>()
        return (visuals + insights.compactMap(\.item)).filter{$0.rect.count==4 && seen.insert($0.id).inserted}.sorted{
            ($0.page,$0.rect[1],$0.rect[0],$0.id) < ($1.page,$1.rect[1],$1.rect[0],$1.id)
        }
    }
    var currentVisual:Visual? {guidePreview ?? shownVisual}
    var insightKey:String {shownVisual?.id ?? "guide"}
    var insightHistory:[Insight] {insights.filter{$0.target==insightKey}}
    var shownInsight:Insight? {insight(for:insightKey)}
    // Project a paragraph-based edition into one card without rewriting the original notes.
    func earlierAlgorithmText(_ item:Visual)->String? {
        guard item.kind=="algorithm",let ids=item.members else{return nil}
        let parts=ids.compactMap{key->String? in
            guard let note=notes[key],note.id==key,note.ids.allSatisfy({algorithmByBlock[$0]?.id==item.id}) else{return nil}
            return note.claim+note.detail
        }.filter{!$0.isEmpty}
        return parts.isEmpty ? nil:parts.joined(separator:" ")
    }
    func insight(for key:String)->Insight? {
        if key=="guide",isGenerating,currentReading?.replacingGuideFor==active {return nil}
        let items=insights.filter{$0.target==key}
        if let chosen=insightVersion[key] {return items.first{$0.id==chosen}}
        if let picked=edition?.insightIds {return items.first{$0.id==picked[key]}}
        return items.last
    }
    var insightOpen:Bool {historyOpen || guideOpen || visualsOpen}
    func resetInsights(_ b:Book){
        closeInsight();detection?.stop();visuals=[];insights=[];insightVersion=[:];detectionIssue=""
        refreshInsights(b,force:true)
        let task=Job();detection=task
        task.run(["visuals",b.id]){[weak self] r,err in
            guard let self,self.book?.id==b.id,self.detection===task else{return}
            self.detection=nil;self.visuals=(r?.items ?? [])+self.visuals.filter{$0.kind=="crop"};self.detectionIssue=err ?? ""
            if let shown=self.shownVisual,let updated=self.visuals.first(where:{$0.id==shown.id}) {
                self.shownVisual=updated
            }
            if !self.insightOpen,self.showExcerpt,let v=self.algorithmByBlock[self.selected] {self.showVisual(v,reveal:false)}
            if self.visualsOpen,self.shownVisual==nil,let first=self.visualList.first {self.showVisual(first,reveal:true)}
        }
    }
    func refreshInsights(_ b:Book,force:Bool=false) {
        let path=b.dir.appendingPathComponent("insights.json")
        let stamp=changed(path)
        if force || stamp != insightDate {
            insightDate=stamp
            let a:InsightArchive?=decode(path)
            if a?.paper==b.id {insights=a?.records ?? []}
            else if stamp==nil {insights=[]}
        }
    }
    func closeInsight(){
        historyOpen=false;guideOpen=false;visualsOpen=false;guidePreview=nil;shownVisual=nil;cropping=false;pdf.highlight(selection)
    }
    func showGuide(){
        closeInsight();guideOpen=true
    }
    func showVisuals(){
        guard !visualsOpen else{return}
        closeInsight();visualsOpen=true
        if let first=visualList.first {showVisual(first,reveal:true)}
    }
    func moveVisual(_ dir:Int){
        let rows=visualList
        guard !rows.isEmpty else{return}
        let idx=rows.firstIndex{$0.id==shownVisual?.id} ?? 0
        showVisual(rows[max(0,min(rows.count-1,idx+dir))],reveal:true)
    }
    func showVisual(_ v:Visual,reveal:Bool,scroll:Bool=true){
        pdf.clearPreview()
        historyOpen=false;visualsOpen=true;guidePreview=nil;shownVisual=v;cropping=false
        if scroll {visualJump+=1}
        if reveal {pdf.reveal(v.block)}
        pdf.highlight(nil)
        if reveal {pdf.acknowledge()}
    }
    func follow(_ l:Insight.Link){
        if let v=visualList.first(where:{$0.id==l.target}){
            guidePreview=v;pdf.reveal(v.block);pdf.highlight(nil);pdf.acknowledge()
        } else if let block=byID[l.target]{
            guidePreview=nil;select(block,reveal:true,keepPanel:true)
        } else {go(l.page,selectFirst:false)}
    }
    func inspectSelection(_ start:CGPoint,_ end:CGPoint){
        cropping=false
        guard let pg=pdf.page(for:start,nearest:false),let doc=pdf.document else{toast("请从原文页内开始框选");return}
        let b=pdf.convert(pg.bounds(for:.cropBox),from:pg)
        let r=CGRect(x:min(start.x,end.x),y:min(start.y,end.y),width:abs(start.x-end.x),height:abs(start.y-end.y)).intersection(b)
        guard r.width>9,r.height>7 else{toast("选区太小，请重新框选");return}
        let y=pdf.isFlipped ? r.minY-b.minY:b.maxY-r.maxY
        let raw=[(r.minX-b.minX)/b.width,y/b.height,(r.maxX-b.minX)/b.width,(y+r.height)/b.height]
        let coords=raw.map{max(0,min(10000,Int(($0*10000).rounded())))}
        let n=doc.index(for:pg)+1
        let key="crop-\(n)-"+coords.map{String($0)}.joined(separator:"-")
        let crop=Visual(id:key,kind:"crop",label:"自选区域",caption:"",anchor:"",page:n,rect:coords.map{Double($0)/10000})
        if !visuals.contains(where:{$0.id==key}) {visuals.append(crop)}
        showVisual(crop,reveal:false)
    }

}

struct VisualIndex:View {
    @ObservedObject var s:Store
    @Environment(\.dismiss) var dismiss
    @State var kind="all"
    var body:some View {
        let all=s.visualList
        let rows=all.filter{kind=="all" || $0.kind==kind}
        let saved=Set(s.edition?.insightIds.map{Array($0.keys)} ?? s.insights.map(\.target))
        VStack(alignment:.leading,spacing:10){
            HStack{
                Text("图表与公式").font(.headline)
                Text("\(rows.count)").font(.callout).foregroundStyle(muted)
                Spacer()
            }
            Picker("筛选",selection:$kind){
                Text("全部").tag("all");Text("图").tag("figure");Text("表").tag("table");Text("公式").tag("equation")
                if all.contains(where:{$0.kind=="algorithm"}) {Text("算法").tag("algorithm")}
                Text("框选").tag("crop")
            }.pickerStyle(.segmented).labelsHidden()
            if s.detection != nil {ProgressView("正在定位…").controlSize(.small)}
            else if !s.detectionIssue.isEmpty {Text(s.detectionIssue).font(.caption).foregroundStyle(.orange)}
            if rows.isEmpty {Text("未找到对应内容，可在左栏框选。").foregroundStyle(muted).padding(.vertical,15)}
            else {
                ScrollViewReader{proxy in
                    ScrollView{
                        LazyVStack(spacing:1){
                            ForEach(rows){v in
                                Button{
                                    dismiss();s.showVisual(v,reveal:true)
                                }label:{
                                    HStack(spacing:10){
                                        Image(systemName:v.icon).frame(width:20).foregroundStyle(accent)
                                        VStack(alignment:.leading,spacing:3){
                                            Text(v.label).fontWeight(.medium)
                                            if !v.caption.isEmpty {Text(v.caption).lineLimit(1).font(.caption).foregroundStyle(muted)}
                                        }
                                        Spacer(minLength:2)
                                        if saved.contains(v.id),!v.needsTranslation(s.insight(for:v.id)?.item){Image(systemName:"checkmark.circle.fill").foregroundStyle(accent)}
                                        Text("第 \(v.page) 页").foregroundStyle(muted).fixedSize()
                                    }.padding(9).background(v.page==s.page ? selectedTint:Color.clear,in:RoundedRectangle(cornerRadius:8)).contentShape(Rectangle())
                                }.buttonStyle(.plain).id(v.id).help(v.caption.isEmpty ? v.title:v.caption)
                            }
                        }
                    }.frame(maxHeight:345).onAppear{
                        if let id=rows.first(where:{$0.page>=s.page})?.id {DispatchQueue.main.async{proxy.scrollTo(id,anchor:.top)}}
                    }
                }
            }
        }.padding(16).frame(width:348).foregroundStyle(ink)
    }
}

private struct ReadingDisplay:View {
    @State private var hover=false
    @ObservedObject var s:Store
    @State private var open=false
    let sizes=[14,15,16,17,18,19,20,22,24]
    var body:some View {
        Button{open.toggle()}label:{
            Text("Aa").font(.system(size:15,weight:.medium))
                .frame(width:34,height:30).contentShape(Rectangle())
                .foregroundStyle(s.compact ? accent:ink)
                .background(s.compact || open ? selectedTint:hover ? accent.opacity(0.07):Color.clear,in:RoundedRectangle(cornerRadius:8))
        }.buttonStyle(TouchStyle()).onHover{hover=$0}.respond(to:hover).respond(to:open).help("阅读显示 · 速读、完整与字号").accessibilityLabel("阅读显示")
        .popover(isPresented:$open,arrowEdge:.bottom){
            VStack(alignment:.leading,spacing:14){
                Text("阅读显示").font(.headline)
                Picker("阅读模式",selection:$s.compact){
                    Text("速读").tag(true)
                    Text("完整").tag(false)
                }.labelsHidden().pickerStyle(.segmented)
                HStack{
                    Text("字号")
                    Spacer()
                    Picker("字号",selection:Binding(get:{Int(s.textSize)},set:{s.textSize=CGFloat($0);prefs.set($0,forKey:"size")})){
                        ForEach(sizes,id:\.self){n in Text("\(n) 磅").tag(n)}
                    }.labelsHidden().fixedSize()
                }
            }.padding(16).frame(width:210).tint(accent)
        }
    }
}

private struct ReadingModes:View {
    @ObservedObject var s:Store
    let tight:Bool
    // Keep the moving pill behind the whole group so it never covers
    // a neighbouring label while crossing one or two tabs.
    private struct Selection:PreferenceKey {
        static var defaultValue:Anchor<CGRect>? {nil}
        static func reduce(value:inout Anchor<CGRect>?,nextValue:()->Anchor<CGRect>?) {
            if let next=nextValue() {value=next}
        }
    }
    @ViewBuilder private func tab(_ text:String, title:String, selected:Bool, action:@escaping ()->Void)->some View {
        Button(action:action){
            HStack(spacing:5){
                Text(text).font(.system(size:13,weight:selected ? .semibold:.medium))
            }.foregroundStyle(selected ? night:muted).padding(.horizontal,9).frame(height:28).fixedSize()
              .contentShape(Rectangle())
        }.buttonStyle(TouchStyle(scale:0.96)).accessibilityLabel(title)
            .anchorPreference(key:Selection.self,value:.bounds){selected ? $0:nil}
            .respond(to:selected)
            .accessibilityAddTraits(selected ? .isSelected:[]).help(title)
    }
    var body:some View {
        HStack(spacing:tight ? 0:3){
            tab("全局导读",title:"全局导读",selected:s.guideOpen && !s.visualsOpen){s.showGuide()}
            tab("逐段伴读",title:"逐段伴读",selected:!s.insightOpen){s.closeInsight()}
            tab("图表与公式",title:"按原文顺序阅读图、表、公式和算法",selected:s.visualsOpen){s.showVisuals()}
        }.backgroundPreferenceValue(Selection.self){anchor in
            GeometryReader {geo in
                if let anchor {
                    let rect=geo[anchor]
                    Capsule().fill(card).shadow(color:ink.opacity(0.12),radius:2,y:1)
                        .frame(width:rect.width,height:rect.height)
                        .position(x:rect.midX,y:rect.midY)
                        .respond(to:rect,with:Motion.settle)
                }
            }.allowsHitTesting(false)
        }.padding(3).background(selectedTint,in:Capsule())
    }
}

struct InsightBar:View {
    @ObservedObject var s:Store
    private func questions(_ tight:Bool)->some View {
        HStack(spacing:9){
            ConversationTab(s:s,slim:tight)
            AskButton(label:s.guideOpen || s.visualsOpen ? "问全文":"全局追问"){s.askPaper()}
        }
    }
    var body:some View {
        ViewThatFits(in:.horizontal){
            HStack(spacing:9){
                CompanionPortrait(.tutor,size:30)
                ReadingModes(s:s,tight:false)
                ReadingDisplay(s:s).disabled(s.historyOpen).opacity(s.historyOpen ? 0:1)
                Spacer(minLength:0)
                ToolbarRule()
                questions(false)
            }.padding(.horizontal,16).frame(height:51)
            HStack(spacing:6){
                CompanionPortrait(.tutor,size:26)
                ReadingModes(s:s,tight:true)
                ReadingDisplay(s:s).disabled(s.historyOpen).opacity(s.historyOpen ? 0:1)
                Spacer(minLength:0)
                ToolbarRule()
                questions(true)
            }.padding(.horizontal,10).frame(height:51)
            VStack(spacing:0){
                HStack(spacing:0){
                    CompanionPortrait(.tutor,size:26).padding(.trailing,7)
                    ReadingModes(s:s,tight:true)
                    Spacer(minLength:0)
                    ReadingDisplay(s:s).disabled(s.historyOpen).opacity(s.historyOpen ? 0:1)
                }.padding(.horizontal,10).frame(height:49)
                Divider()
                HStack{
                    Spacer()
                    questions(false)
                }.frame(height:41).padding(.horizontal,13).background(accent.opacity(0.025))
            }
        }
    }
}

struct InsightActions:View {
    @ObservedObject var s:Store
    let item:Visual?
    let record:Insight?
    var body:some View {
        let key=item?.id ?? "guide"
        let versions=s.insights.filter{$0.target==key}
        HStack(spacing:8) {
            if !versions.isEmpty {
                Menu {
                    ForEach(versions.reversed()){e in
                        Button{ s.insightVersion[key]=e.id }label:{
                            let name=e.author+" · "+stamp(e.created)
                            if e.id==record?.id {Label(name,systemImage:"checkmark")}else{Text(name)}
                        }
                    }
                    if let record {
                        Divider()
                        Button("复制内容"){copy(record.sections.map{$0.title+"\n"+$0.text}.joined(separator:"\n\n"))}
                    }
                }label:{
                    if let idx=versions.firstIndex(where:{$0.id==record?.id}) {Text("版本 \(idx+1)")}
                    else {Text("其他版本")}
                }.menuStyle(.borderlessButton).fixedSize().font(.callout).help("选择版本或复制内容")
            }
            AskButton(label:item==nil ? "追问导读":"追问"){
                if let item {s.showVisual(item,reveal:true,scroll:false)}
                s.askInsight()
            }
        }
    }
}

private struct InsightContent:View {
    @ObservedObject var s:Store
    let record:Insight
    let item:Visual?
    var body:some View {
        Typeset(parts:record.sections,font:s.textSize,mode:item==nil ? "guide":"visual",
                label:item?.label ?? "",refs:s.visualList,compact:s.compact,source:item==nil ? s.book:nil){id in
            guard let target=s.visualList.first(where:{$0.id==id}) else{return}
            s.guidePreview=target;s.pdf.reveal(target.block);s.pdf.highlight(nil)
        }
    }
}

struct InsightPanel:View {
    @ObservedObject var s:Store
    var body:some View {
        let record=s.insight(for:"guide")
        let working=s.isGenerating
        VStack(spacing:0){
            HStack(spacing:9){
                Text("全局导读").font(.headline).fixedSize()
                Spacer()
                InsightActions(s:s,item:nil,record:record)
            }.foregroundStyle(accent).padding(.horizontal,17).frame(height:44)
            Divider().padding(.horizontal,18)
            ScrollView{
                VStack(alignment:.leading,spacing:16){
                    if let record {
                        InsightContent(s:s,record:record,item:nil)
                        Divider()
                        Text(record.author+"  ·  "+stamp(record.created)).font(.caption).foregroundStyle(muted)
                        if !record.links.isEmpty{
                            Divider()
                            Text("值得阅读").font(.headline)
                            ForEach(record.links,id:\.target){link in
                                let visual=s.visualList.first{$0.id==link.target}
                                VStack(alignment:.leading,spacing:5){
                                    Button{s.follow(link)}label:{
                                        HStack(alignment:.top,spacing:9){
                                            Text("第 \(link.page) 页").font(.callout).fixedSize().foregroundStyle(accent)
                                            Text(link.reason).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
                                            Spacer(minLength:0);Image(systemName:"arrow.up.left").font(.caption).foregroundStyle(accent)
                                        }.contentShape(Rectangle())
                                    }.buttonStyle(.plain).help("在左侧查看原文")
                                    if let visual {Button("查看"+visual.label+"解读"){s.showVisual(visual,reveal:true)}.buttonStyle(.link).foregroundStyle(accent)}
                                }
                            }
                        }
                        Button{s.closeInsight()}label:{Label("开始逐段阅读",systemImage:"text.alignleft")}.buttonStyle(PrimaryAction())
                    } else if working {
                        HStack(spacing:13){
                            ProgressView().controlSize(.small)
                            VStack(alignment:.leading,spacing:6) {
                                Text("正在生成全局导读").font(.headline)
                                Text(s.generating).foregroundStyle(accent).font(.callout)
                                Text("导读完成后，逐段伴读和图表解读会在后台继续生成。")
                                    .font(.callout).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                            }
                        }.padding(18).frame(maxWidth:.infinity,alignment:.leading)
                            .background(selectedTint,in:RoundedRectangle(cornerRadius:13))
                    } else {
                        Text("作者想解决什么问题？证据够不够？").fontWeight(.medium)
                        Text("从右上角开始伴读，先看全局导读，再点链接查看原文。").foregroundStyle(muted)
                    }
                }.foregroundStyle(ink).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,21).padding(.top,15).padding(.bottom,24)
            }.id(record?.id ?? "guide")
        }
    }
}

private struct AlgorithmSource:View {
    let book:Book
    let item:Visual
    @State private var image:NSImage?
    var body:some View {
        let r=item.rect
        Group {
            if let image {
                Image(nsImage:image).resizable().interpolation(.high).scaledToFit()
                    .padding(7).background(Color.white,in:RoundedRectangle(cornerRadius:7))
                    .overlay(RoundedRectangle(cornerRadius:7).stroke(ink.opacity(0.09)))
                    .accessibilityLabel(item.caption)
            } else {
                Text(item.caption).font(.callout).foregroundStyle(muted)
            }
        }.task(id:book.id+item.id){
            guard r.count==4,let encoded=await GuideFigures.shared.image(book:book,item:item),
                  !Task.isCancelled,let data=Data(base64Encoded:encoded) else{return}
            image=NSImage(data:data)
        }
    }
}

// Keep work alive while scrolling a lazy list or reading a different paper.
private final class FigureTranslations:ObservableObject {
    static let shared=FigureTranslations()
    @Published var jobs=[String:Job]()
    @Published var summaries=[String:String]()
    func start(_ store:Store,_ item:Visual,key:String){
        guard jobs[key]==nil,let book=store.book,!store.isGenerating else{return}
        let agent=ReadingAgent.shared
        guard agent.ready && agent.isCodex else {
            store.toast("补译需要读取原图，请在伴读设置中选择 Codex。")
            return
        }
        let edition=store.active
        let job=Job()
        jobs[key]=job;summaries[key]=nil
        let args=["explain",book.id,item.id]+agent.flags
        job.run(args,usage:{[weak self] text in self?.summaries[key]=text}){[weak self,weak store] result,error in
            guard let self else{return}
            self.jobs[key]=nil
            let cost=self.summaries[key] ?? "用量未返回"
            self.summaries[key]=error.map{$0+" · "+cost} ?? cost
            guard let store,store.book?.id==book.id else{return}
            store.refreshInsights(book,force:true)
            if let version=result?.version,store.active==edition {
                store.loadNotes(book)
                store.insightVersion[item.id]=version
            }
        }
    }
}

private struct FigureAction:View {
    @ObservedObject var store:Store
    @ObservedObject private var translations=FigureTranslations.shared
    let item:Visual
    let record:Insight?
    var body:some View {
        let key=(store.book?.id ?? "")+"|"+item.id
        HStack(spacing:8) {
            if let job=translations.jobs[key] {
                ProgressView().controlSize(.small)
                Text("正在读取原图…").foregroundStyle(muted)
                Button("停止"){job.cancel()}.buttonStyle(.link)
            } else {
                Button{translations.start(store,item,key:key)}label:{
                    Label(record==nil ? "解读此图":"补译此图",systemImage:"character.book.closed")
                }.buttonStyle(.plain).foregroundStyle(accent).fixedSize()
                    .disabled(store.isGenerating || store.detection != nil)
                    .help("用 Codex 单独读取高清原图，翻译图题、坐标轴和图例。保留原解读。")
                if item.needsTranslation(record?.item) {
                    Text("已扩大选区，旧解读可能漏图").foregroundStyle(muted)
                } else if let summary=translations.summaries[key] {
                    Text(summary).foregroundStyle(muted).lineLimit(2).help(summary)
                }
            }
        }.font(.caption)
    }
}

private struct VisualRow:View {
    @ObservedObject var s:Store
    let v:Visual
    @State private var hover=false
    var body:some View {
        let current=s.shownVisual?.id==v.id
        let record=s.insight(for:v.id)
        let earlier=record==nil ? s.earlierAlgorithmText(v):nil
        VStack(alignment:.leading,spacing:10){
            HStack(spacing:7){
                Button{s.showVisual(v,reveal:true,scroll:false)}label:{
                    HStack(spacing:7){
                        Image(systemName:v.icon)
                        Text(v.label).fontWeight(.semibold)
                        Text("第 \(v.page) 页").font(.callout)
                    }.frame(height:28).contentShape(Rectangle())
                }.help("在左侧定位"+v.title)
                if v.kind != "algorithm",let block=s.byID[v.anchor] {
                    Button{s.select(block,reveal:true)}label:{Image(systemName:"text.alignleft")}
                        .help("查看该处的段落伴读").accessibilityLabel("查看段落伴读")
                }
                Spacer(minLength:1)
                InsightActions(s:s,item:v,record:record)
            }.font(.system(size:14,weight:.medium)).foregroundStyle(accent).buttonStyle(.plain)
            if ["figure","table","crop"].contains(v.kind) {FigureAction(store:s,item:v,record:record)}
            if v.kind=="algorithm",let book=s.book {AlgorithmSource(book:book,item:v)}
            if let record {
                InsightContent(s:s,record:record,item:v)
                    .id(record.id).help(record.author+" · "+stamp(record.created))
            } else if let earlier {
                Text("已合并本版的逐段讲解").font(.caption).foregroundStyle(muted)
                Typeset(parts:[.init(title:"",text:earlier)],font:s.textSize,mode:"visual",label:v.label,compact:s.compact)
            } else {
                if v.kind != "algorithm" && !v.caption.isEmpty {
                    Text(v.caption).font(.system(size:14)).lineSpacing(3).lineLimit(3)
                        .fixedSize(horizontal:false,vertical:true).help(v.caption)
                }
                Group {
                    if !s.inReadingScope(v.page,v.anchor,bottom:v.rect[3]) {
                        Text(s.activeSpan.restriction+"，可在右上角的「伴读范围」中更改。")
                    } else if s.isGenerating {
                        Text("等待解读 · "+s.generating)
                    } else {
                        Text(v.kind=="crop" ? "已加入下次伴读。":"尚无解读，可在右上角查看伴读范围。")
                    }
                }.font(.callout).foregroundStyle(muted)
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,15).padding(.vertical,13)
            .foregroundStyle(ink).contentShape(Rectangle())
            .background {
                let shape=RoundedRectangle(cornerRadius:16,style:.continuous)
                shape.fill(card).overlay(shape.fill(selectionWash.opacity(0.5)))
                    .overlay(shape.strokeBorder(accent.opacity(0.12)))
                    .opacity(current ? 1:hover ? 0.44:0)
            }
            .overlay(alignment:.leading){
                Capsule().fill(Brand.theme.button).frame(width:2.5).padding(.vertical,15)
                    .scaleEffect(y:current ? 1:0,anchor:.top).respond(to:current,with:Motion.slide)
            }
            .respond(to:hover).respond(to:current).onHover{hover=$0}
            .onTapGesture{s.showVisual(v,reveal:true,scroll:false)}
            .contextMenu{
                Button("定位原文"){s.showVisual(v,reveal:true,scroll:false)}
                Button("追问"+v.label){s.showVisual(v,reveal:true,scroll:false);s.askInsight()}
                if let record {Button("复制解读"){copy(record.sections.map(\.text).joined(separator:"\n\n"))}}
                else if let earlier {Button("复制解读"){copy(earlier)}}
            }
    }
}

struct VisualSequence:View {
    @State private var targets=ReadingTargets()
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ObservedObject var s:Store
    @State private var indexOpen=false
    var body:some View {
        let rows=s.visualList
        let pos=rows.firstIndex(where:{$0.id==s.shownVisual?.id}) ?? 0
        VStack(spacing:0){
            HStack(spacing:9){
                if s.guideOpen {
                    Tool(symbol:"chevron.left",hint:"回到全局导读"){s.showGuide()}
                }
                Button{indexOpen=true}label:{
                    Label("图表目录",systemImage:"list.bullet").font(.system(size:13,weight:.medium))
                }.buttonStyle(.plain).foregroundStyle(accent)
                    .popover(isPresented:$indexOpen,arrowEdge:.bottom){VisualIndex(s:s)}
                Text("\(rows.count) 项").font(.callout).foregroundStyle(muted)
                Spacer()
            }.padding(.horizontal,16).frame(height:40)
            Divider()
            if s.detection != nil {
                ProgressView("正在定位图表与公式…").controlSize(.small).padding()
            } else if !s.detectionIssue.isEmpty {
                Text(s.detectionIssue).font(.callout).foregroundStyle(.orange).padding()
            }
            if rows.isEmpty {
                if s.detection==nil {
                    ContentUnavailableView("没有识别到图表或公式",systemImage:"viewfinder",
                        description:Text("在左侧原文框选需要解读的内容。"))
                } else {Spacer()}
            } else {
                ScrollViewReader{scroll in
                    ScrollView{
                        LazyVStack(alignment:.leading,spacing:6){
                            ForEach(rows){v in
                                VisualRow(s:s,v:v).id(v.id)
                                    .onAppear{targets.nearby.insert(v.id)}
                                    .onDisappear{targets.nearby.remove(v.id)}
                            }
                        }.padding(12)
                    }.onChange(of:s.visualJump,initial:true){old,new in
                        guard let id=s.shownVisual?.id else{return}
                        DispatchQueue.main.async{
                            if s.shownVisual?.id==id {targets.reveal(id,in:scroll,animated:old != new && !reduced)}
                        }
                    }
                }
                Divider()
                HStack(spacing:5){
                    Text("\(pos+1) / \(rows.count)").countChanges(pos+1).foregroundStyle(muted)
                    if let v=s.shownVisual {
                        Button(v.title){s.showVisual(v,reveal:true)}.buttonStyle(.plain).foregroundStyle(accent)
                    }
                    Spacer()
                    Tool(symbol:"chevron.up",hint:"上一项  ⌘["){s.moveVisual(-1)}.disabled(pos==0)
                    Tool(symbol:"chevron.down",hint:"下一项  ⌘]"){s.moveVisual(1)}.disabled(pos+1>=rows.count)
                }.font(.system(size:12)).padding(.horizontal,14).frame(height:38)
            }
        }
    }
}
