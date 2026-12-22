import SwiftUI
import AppKit

struct ChatView:View {
    @ObservedObject var chat:Chat
    @ObservedObject var reader=ReadingAgent.shared
    @FocusState var editing:Bool
    @State var expanded=false
    @State var copied=""
    @State var showingHistory=false
    var t:Conversation {chat.thread}
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:10){
                LeafCompanions(width:43)
                Text(chat.book.title).lineLimit(1).font(.system(size:14,weight:.semibold)).help(chat.book.title)
                Spacer()
                Button{showingHistory=true}label:{HistoryLabel(index:chat.history,selected:false,slim:false)}.buttonStyle(.plain)
                    .popover(isPresented:$showingHistory){DialogList(book:chat.book,index:chat.history,open:{thread in
                        showingHistory=false
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.28){chat.store?.openChat(chat.book,thread)}
                    },store:chat.store).frame(width:390,height:350)}
                Button{chat.startNew()}label:{Image(systemName:"square.and.pencil")}.buttonStyle(.plain).disabled(chat.job != nil || t.turns.isEmpty || chat.saving).help("从这里发起新对话")
            }.padding(.horizontal,16).frame(height:43)
            if t.whole {
                HStack(spacing:8){
                    Label("全局追问",systemImage:"book.pages").fontWeight(.semibold).foregroundStyle(accent)
                    Text("全文 · \(chat.book.pages) 页").foregroundStyle(muted)
                    Spacer()
                }.font(.system(size:13)).padding(12).background(selectedTint,in:RoundedRectangle(cornerRadius:10))
                  .padding(.horizontal,17).padding(.vertical,7)
            } else if !t.paragraph {
                VStack(alignment:.leading,spacing:6){
                    Button{expanded.toggle()}label:{
                        HStack{
                            Label(t.location,systemImage:t.guide ? "book.pages":"viewfinder").fontWeight(.semibold).fixedSize()
                            Spacer()
                            Text(t.versionLabel).lineLimit(1).truncationMode(.middle)
                            Image(systemName:"chevron.down").rotationEffect(.degrees(expanded ? -180:0))
                        }.font(.system(size:12)).foregroundStyle(accent).contentShape(Rectangle())
                    }.buttonStyle(TouchStyle(scale:0.99)).disabled(t.detail.isEmpty && t.original.isEmpty)
                    if expanded {
                        ScrollView{
                            FormulaText(content:[t.detail,t.original].filter{!$0.isEmpty}.joined(separator:"\n\n"),size:13)
                                .frame(maxWidth:.infinity,alignment:.leading)
                        }.frame(height:108).transition(.opacity)
                    }
                }.padding(12).background(selectedTint,in:RoundedRectangle(cornerRadius:10)).padding(.horizontal,17).padding(.vertical,7).respond(to:expanded,with:Motion.slide)
            } else {
            VStack(alignment:.leading,spacing:7){
                Button {expanded.toggle()}label:{
                    HStack {
                        Image(systemName:"bookmark.fill").foregroundStyle(accent)
                        Text("第 \(t.page) 页 · \(t.ids.count) 处原文").fontWeight(.medium)
                        Spacer()
                        Text(t.versionLabel).lineLimit(1)
                        Image(systemName:"chevron.down").rotationEffect(.degrees(expanded ? -180:0))
                    }.font(.system(size:12)).foregroundStyle(accent).contentShape(Rectangle())
                }.buttonStyle(TouchStyle(scale:0.99))
                Text(t.claim.isEmpty ? t.original:t.claim).font(.system(size:14,weight:.medium)).lineLimit(expanded ? 3:2)
                if expanded {
                    ScrollView{
                        VStack(alignment:.leading,spacing:7){
                            if !t.detail.isEmpty {FormulaText(content:t.detail,size:13)}
                            if !t.claim.isEmpty {Divider()}
                            Text(t.original).foregroundStyle(muted)
                        }.font(.system(size:13)).lineSpacing(3).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                    }.frame(height:105).transition(.opacity)
                }
            }.padding(13).background(accent.opacity(0.065),in:RoundedRectangle(cornerRadius:10)).padding(.horizontal,17).padding(.vertical,7).respond(to:expanded,with:Motion.slide)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:19){
                        if t.turns.isEmpty {
                            VStack(alignment:.leading,spacing:12){
                                HStack(spacing:8){RoleMark(.tutor,size:25);Text("从哪里讲起？").font(.title3.weight(.semibold))}.padding(.bottom,3)
                                ForEach(t.suggestions,id:\.self){q in
                                    Button{chat.draft=q;editing=true}label:{
                                        HStack{Text(q);Image(systemName:"arrow.down.left").font(.caption)}.foregroundStyle(accent).padding(.vertical,7).padding(.horizontal,12).background(accent.opacity(0.06),in:Capsule())
                                    }.buttonStyle(TouchStyle(scale:0.98))
                                }
                            }.padding(.top,20)
                        }
                        ForEach(t.turns){turn in
                            VStack(alignment:.leading,spacing:12){
                                HStack(alignment:.top,spacing:9) {
                                    Spacer(minLength:8)
                                    FormulaText(content:turn.q,size:15)
                                        .padding(12).background(selectionWash,in:RoundedRectangle(cornerRadius:13))
                                    RoleMark(.reader,size:25).padding(.top,5)
                                }
                                if !turn.a.isEmpty {
                                    HStack{
                                        RoleMark(.tutor,size:23)
                                        Text(turn.agent).fontWeight(.medium)
                                        Text(modelSummary(turn.model,turn.effort)).lineLimit(1).truncationMode(.middle)
                                        Text(stamp(turn.created).suffix(8))
                                        Spacer()
                                        Button{copy(turn.a);copied=turn.id} label:{Image(systemName:copied==turn.id ? "checkmark":"doc.on.doc")}.help("复制回复")
                                        if t.paragraph {Button(turn.savedVersion==nil ? "存为伴读新版":"已存为新版"){chat.save(turn)}.disabled(turn.savedVersion != nil || chat.saving)}
                                    }.font(.system(size:12)).foregroundStyle(muted).buttonStyle(.plain)
                                    FormulaText(content:turn.a,size:15)
                                } else if turn.id==t.turns.last?.id && chat.job != nil {
                                    HStack {RoleMark(.tutor,size:23);ProgressView().controlSize(.small);Text(turn.agent+" 正在阅读原文…")}.foregroundStyle(muted)
                                } else {
                                    HStack {Text("未收到回复").foregroundStyle(muted)
                                        if turn.id==t.turns.last?.id{Button("重新发送"){chat.attach=turn.image;chat.send(retry:true)}}
                                    }
                                }
                            }.id(turn.id)
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,22).padding(.vertical,15)
                }.onChange(of:t.turns.count,initial:true){_,_ in
                    if chat.jumpID==nil,let id=t.turns.last?.id {DispatchQueue.main.async{proxy.scrollTo(id,anchor:.top)}}
                }.onChange(of:chat.jumpToken,initial:true){_,_ in
                    if let id=chat.jumpID {
                        DispatchQueue.main.async{proxy.scrollTo(id,anchor:.top);chat.jumpID=nil}
                    }
                }.onChange(of:t.turns.last?.a){_,_ in
                    if let id=t.turns.last?.id {DispatchQueue.main.async{proxy.scrollTo(id,anchor:.top)}}
                }
            }
            if !chat.error.isEmpty {Text(chat.error).foregroundStyle(.red).font(.callout).padding(7).textSelection(.enabled)}
            if !chat.status.isEmpty {Text(chat.status).font(.callout).foregroundStyle(accent)}
            VStack(spacing:11){
                TextField(t.whole ? "问问这篇论文…":"针对这里继续问…",text:$chat.draft,axis:.vertical).textFieldStyle(.plain).lineLimit(1...6).font(.system(size:15)).focused($editing)
                HStack(spacing:10){
                    AgentPicker(small:true)
                    if t.page>0 && reader.isCodex {Toggle(t.visualID==nil ? "附上原页图":"附图及原页",isOn:$chat.attach).toggleStyle(.checkbox).controlSize(.small).help("适合公式和图表，会附上所选内容对应的最多三页")}
                    Spacer(minLength:0)
                    if chat.job != nil {
                        Button("停止"){chat.job?.stop();chat.job=nil;chat.status=""}
                    } else {
                        Button {chat.send()} label:{Label("发送",systemImage:"arrow.up").padding(.horizontal,3)}
                            .keyboardShortcut(.return,modifiers:.command).buttonStyle(PrimaryAction())
                            .disabled(chat.draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).help("发送给所选 Agent  ⌘↩")
                    }
                }
            }.padding(13).background(card,in:RoundedRectangle(cornerRadius:13)).overlay(RoundedRectangle(cornerRadius:13).stroke(accent.opacity(editing ? 0.46:0.16))).shadow(color:accent.opacity(editing ? 0.08:0),radius:5,y:1).respond(to:editing).padding(16)
        }.foregroundStyle(ink).background(paper).tint(accent).frame(minWidth:428,minHeight:410).onAppear{editing=true}
    }
}

struct DialogList:View {
    let book:Book
    @ObservedObject var index:ConversationIndex
    let open:(Conversation)->Void
    let store:Store?
    var rows:[Conversation] {index.rows}
    @State var deleting:Conversation?
    @State var error=""
    var body:some View {
        VStack(spacing:0){
            if rows.isEmpty {Text("这篇论文还没有追问").foregroundStyle(muted).frame(maxWidth:.infinity,maxHeight:.infinity)}
            else {
                ScrollView{
                    LazyVStack(spacing:0) {
                        ForEach(rows){t in
                            HStack(spacing:10){
                                Button{open(t)}label:{
                                    VStack(alignment:.leading,spacing:5){
                                        Text(t.title).lineLimit(2).fontWeight(.medium)
                                        Text(t.location+"  ·  \(t.turns.count) 轮  ·  "+stamp(t.updated)).font(.caption).foregroundStyle(muted)
                                    }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                Button{deleting=t}label:{Image(systemName:"trash").foregroundStyle(muted)}.buttonStyle(.plain).help("删除对话")
                            }.padding(.horizontal,15).padding(.vertical,12)
                            Divider()
                        }
                    }
                }
            }
            if !error.isEmpty {Text(error).foregroundStyle(.red)}
        }.onAppear{index.refresh(book)}.alert("删除这条追问历史？",isPresented:Binding(get:{deleting != nil},set:{if !$0 {deleting=nil}}),presenting:deleting){t in
            Button("取消",role:.cancel){}
            Button("删除",role:.destructive){
                guard UUID(uuidString:t.id) != nil else{return}
                store?.chats[t.id]?.window?.close()
                do {try FileManager.default.removeItem(at:book.chatURL.appendingPathComponent(t.id+".json"));index.removed(t.id,in:book)}
                catch {self.error=error.localizedDescription}
            }
        }message:{_ in Text("只删除这条追问记录。已保存的伴读版本和 Agent 会话都会保留。")}
    }
}
struct HistoryPanel:View {
    @ObservedObject var s:Store
    @Environment(\.dismiss) var dismiss
    var body:some View {
        VStack(spacing:0) {
            ForEach(s.editions.reversed()){e in
                let current=s.active==e.id
                Button {
                    if !current {dismiss();s.switchTo(e.id)}
                } label:{
                    HStack(spacing:9){
                        Image(systemName:current ? "checkmark.circle.fill":"circle").foregroundStyle(current ? accent:muted)
                        VStack(alignment:.leading,spacing:4){
                            HStack {
                                Text("v\((s.editions.firstIndex(where:{$0.id==e.id}) ?? 0)+1)").fontWeight(.semibold)
                                Text(e.pageRange?.label ?? e.scope).lineLimit(1)
                                Spacer()
                                Text("\(e.units.filter(s.isParagraph).count) 段").foregroundStyle(muted)
                            }
                            HStack{
                                Text(e.label).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(String(stamp(e.created).prefix(16))).fixedSize()
                            }.font(.caption).foregroundStyle(muted)
                        }
                    }.padding(9).contentShape(Rectangle())
                        .background(current ? selectedTint:Color.clear,in:RoundedRectangle(cornerRadius:8))
                }.buttonStyle(.plain).disabled(!s.busy.isEmpty || s.isGenerating)
            }
        }
    }
}

struct ReadingAction:View {
    @ObservedObject var s:Store
    var narrow=false
    let settings:()->Void
    var body:some View {
        let primary=s.canStartReading
        let title=s.index.blocks.isEmpty ? "伴读设置":s.generateTitle
        let ready=s.book != nil && s.busy.isEmpty && !s.isGenerating
        Button {
            if primary {s.beginReading()} else {settings()}
        } label:{
            HStack(spacing:7){
                LeafCompanions(width:narrow ? 43:50)
                    .shadow(color:night.opacity(0.18),radius:1,y:1)
                Text(title).font(.system(size:narrow ? 14:15,weight:.semibold)).lineLimit(1)
                if !primary {Image(systemName:"chevron.down").font(.system(size:10,weight:.bold)).opacity(0.8)}
            }.padding(.leading,8).padding(.trailing,primary ? 19:15)
                .frame(height:40).fixedSize()
        }.buttonStyle(CompanionButtonStyle()).disabled(!ready).opacity(ready ? 1:0.55)
            .accessibilityLabel(title)
            .help(primary ? "先生成全局导读，再逐段讲解正文和图表公式。":"查看进度、选择伴读范围、设置模型与提示词。打开不会开始生成。")
    }
}

struct ReadingBar:View {
    @ObservedObject var s:Store
    var narrow=false
    var compact=false
    var body:some View {
        if let b=s.book {
            if let task=s.readings[b.id],task.running {
                RunStatus(run:task.run,compact:compact){s.cancelGeneration(b.id)}
            } else {
                let open={s.readingSettingsFor=b.id}
                let binding=Binding(get:{s.readingSettingsFor==b.id},set:{show in
                    if show {open()} else if s.readingSettingsFor==b.id {s.readingSettingsFor=nil}
                })
                HStack(spacing:9){
                    if s.canStartReading {
                        Button(action:open){
                            Image(systemName:"slider.horizontal.3").font(.system(size:15,weight:.medium))
                                .foregroundStyle(detailInk).frame(width:34,height:34)
                                .background(card.opacity(0.7),in:Circle())
                                .overlay(Circle().strokeBorder(detailInk.opacity(0.12))).contentShape(Circle())
                        }.buttonStyle(TouchStyle()).accessibilityLabel("伴读设置")
                            .help("伴读设置 · 范围、模型与提示词")
                    }
                    ReadingAction(s:s,narrow:narrow,settings:open)
                }.popover(isPresented:binding,arrowEdge:.bottom){
                    AdvancedOptions(s:s,initial:"reading",quick:true).id(b.id)
                }
            }
        }
    }
}
