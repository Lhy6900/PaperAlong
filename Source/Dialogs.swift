import SwiftUI
import AppKit

struct ChatView:View {
    @ObservedObject var chat:Chat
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
                        let unread=thread.turns.first{$0.unread==true}
                        DispatchQueue.main.async{chat.store?.openChat(chat.book,thread,at:unread?.id)}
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
            QuestionTimeline(chat:chat,covered:showingHistory) {
                VStack(alignment:.leading,spacing:12){
                    HStack(spacing:8){RoleMark(.tutor,size:25);Text("从哪里讲起？").font(.title3.weight(.semibold))}.padding(.bottom,3)
                    ForEach(t.suggestions,id:\.self){q in
                        Button{chat.draft=q;editing=true}label:{
                            HStack{Text(q);Image(systemName:"arrow.down.left").font(.caption)}.foregroundStyle(accent).padding(.vertical,7).padding(.horizontal,12).background(accent.opacity(0.06),in:Capsule())
                        }.buttonStyle(TouchStyle(scale:0.98))
                    }
                }.padding(.top,20)
            } row: { turn,height in
                VStack(alignment:.leading,spacing:12){
                    HStack(alignment:.top,spacing:9) {
                        Spacer(minLength:8)
                        FormulaText(content:turn.q,size:15)
                            .padding(12).background(selectionWash,in:RoundedRectangle(cornerRadius:13))
                        RoleMark(.reader,size:25).padding(.top,5)
                    }
                    if turn.id==t.turns.last?.id && chat.job != nil {
                        StreamingReply(live:chat.live,agent:turn.agent)
                    } else {
                        reply(turn,height:height)
                    }
                }
            }
            if !chat.error.isEmpty {Text(chat.error).foregroundStyle(.red).font(.callout).lineLimit(3).help(chat.error).padding(7).textSelection(.enabled)}
            if !chat.status.isEmpty {Text(chat.status).font(.callout).foregroundStyle(accent)}
            QuestionComposer(chat:chat,composer:chat.composer,editing:$editing)
        }.foregroundStyle(ink).background(paper).tint(accent).frame(minWidth:428,minHeight:410).onAppear{editing=true}
    }
    @ViewBuilder private func reply(_ turn:Turn,height:CGFloat)->some View {
        HStack(spacing:7) {
            RoleMark(.tutor,size:23)
            Text(turn.agent).fontWeight(.medium)
            Text(modelSummary(turn.model,turn.effort)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength:0)
            Text(stamp(turn.created).suffix(8))
        }.font(.system(size:12)).foregroundStyle(muted)
        if let commentary=turn.commentary {
            DisclosureGroup("查看进展"){
                Text(commentary).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
                    .fixedSize(horizontal:false,vertical:true).padding(.top,5)
            }.font(.system(size:13)).foregroundStyle(muted)
        }
        if !turn.a.isEmpty {
            FormulaText(content:turn.a,size:15)
                .background {
                    if turn.unread==true {ReplyVisibility(thread:t.id,turn:turn.id,height:height)}
                }
        }
        HStack(spacing:10) {
            if let usage=turn.usage {Text(usage).foregroundStyle(muted)}
            Spacer(minLength:0)
            if turn.complete {
                Button{copy(turn.a);copied=turn.id} label:{Image(systemName:copied==turn.id ? "checkmark":"doc.on.doc")}.help("复制回复")
                if t.paragraph {
                    Button(turn.savedVersion==nil ? "存为伴读新版":"已存为新版"){chat.save(turn)}.disabled(turn.savedVersion != nil || chat.saving)
                }
            } else {
                Text(turn.incomplete==true ? "回答未完成":"未收到回复").foregroundStyle(muted)
                if turn.id==t.turns.last?.id {
                    Button("重新发送"){chat.attach=turn.image;chat.send(retry:true)}
                }
            }
        }.font(.system(size:12)).foregroundStyle(accent).buttonStyle(.plain)
    }
}

// Keystrokes only invalidate the input bar. They never rebuild older answer views.
private struct QuestionComposer:View {
    @ObservedObject var chat:Chat
    @ObservedObject var composer:ChatDraft
    @ObservedObject var reader=ReadingAgent.shared
    let editing:FocusState<Bool>.Binding
    private var t:Conversation {chat.thread}
    var body:some View {
            VStack(spacing:11){
                TextField(t.whole ? "问问这篇论文…":"针对这里继续问…",text:$composer.text,axis:.vertical).textFieldStyle(.plain).lineLimit(1...6).font(.system(size:15)).focused(editing)
                    .background(ComposerReturn(focused:editing.wrappedValue){if chat.canSend {chat.send()}})
                    .accessibilityHint("回车发送，Shift + 回车换行")
                HStack(spacing:10){
                    AgentPicker(small:true)
                    if t.page>0 && reader.isCodex {Toggle(t.visualID==nil ? "附上原页图":"附图及原页",isOn:$chat.attach).toggleStyle(.checkbox).controlSize(.small).help("适合公式和图表，会附上所选内容对应的最多三页")}
                    Spacer(minLength:0)
                    if chat.job != nil {
                        Button("停止"){chat.stop()}
                    } else {
                        Button {chat.send()} label:{Label("发送",systemImage:"arrow.up").padding(.horizontal,3)}
                            .buttonStyle(PrimaryAction()).disabled(!chat.canSend).help("回车发送，Shift + 回车换行")
                    }
                }
            }.padding(13).background(card,in:RoundedRectangle(cornerRadius:13)).overlay(RoundedRectangle(cornerRadius:13).stroke(accent.opacity(editing.wrappedValue ? 0.46:0.16))).shadow(color:accent.opacity(editing.wrappedValue ? 0.08:0),radius:5,y:1).respond(to:editing.wrappedValue).padding(16)
    }
}

private struct StreamingReply:View {
    @ObservedObject var live:LiveReply
    let agent:String
    var body:some View {
        HStack(spacing:8){
            RoleMark(.tutor,size:23)
            ProgressView().controlSize(.small)
            if live.answer.isEmpty {
                Text(live.progress.isEmpty ? agent+" 正在阅读原文…":live.progress)
            } else {Text(agent+" 正在回答…")}
        }.foregroundStyle(muted)
        if !live.commentary.isEmpty {
            Text(live.commentary).font(.system(size:13)).foregroundStyle(muted)
                .lineLimit(5).truncationMode(.head).textSelection(.enabled)
                .padding(.leading,11).overlay(alignment:.leading){Capsule().fill(accent.opacity(0.4)).frame(width:2)}
        }
        if !live.answer.isEmpty {
            // Defer formula layout until the final response is available.
            IncomingText(text:live.answer,color:NSColor(ink))
                .frame(maxWidth:.infinity,alignment:.leading)
        }
    }
}

// A vertical SwiftUI TextField normally inserts a newline on Return. Limit the
// override to its own editor and let the input method commit marked text first.
private struct ComposerReturn:NSViewRepresentable {
    let focused:Bool
    let send:()->Void
    func makeNSView(context:Context)->Listener {Listener()}
    func updateNSView(_ view:Listener,context:Context){
        view.send=focused ? send:nil
    }
    final class Listener:NSView {
        var send:(()->Void)?
        private var observer:Any?
        override func viewDidMoveToWindow(){
            super.viewDidMoveToWindow()
            if let observer {NSEvent.removeMonitor(observer);self.observer=nil}
            guard window != nil else{return}
            observer=NSEvent.addLocalMonitorForEvents(matching:.keyDown){[weak self] event in
                self?.handle(event) == true ? nil:event
            }
        }
        func handle(_ event:NSEvent)->Bool {
            guard event.keyCode==36 || event.keyCode==76,
                  let send,let window,event.window===window,window.isKeyWindow,
                  let editor=window.firstResponder as? NSTextView,
                  convert(editor.visibleRect,from:editor).intersects(bounds),
                  !editor.hasMarkedText(),
                  event.modifierFlags.intersection([.control,.option]).isEmpty else{return false}
            if event.modifierFlags.contains(.shift) {editor.insertNewlineIgnoringFieldEditor(nil)}
            else if !event.isARepeat {send()}
            return true
        }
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
                                if t.hasUnread {UnreadReplyDot()}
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

// The stream is a cumulative snapshot. Append its suffix to one TextKit buffer,
// keeping layout and text selection for the paragraphs already on screen.
struct IncomingText:NSViewRepresentable {
    let text:String
    let color:NSColor
    var appendOnly=true
    final class BodyView:NSTextView {
        var lastValue:String?
        var byteCount=0
        var lastColor:NSColor?
        var cachedSize=CGSize.zero
        var lastLength = -1
        override func scrollWheel(with event:NSEvent) {
            if let enclosingScrollView {enclosingScrollView.scrollWheel(with:event)}
            else {super.scrollWheel(with:event)}
        }
    }
    func makeNSView(context:Context)->BodyView{
        let view=BodyView(frame:.zero)
        view.isEditable=false;view.isSelectable=true
        view.drawsBackground=false;view.textContainerInset = .zero
        view.textContainer?.widthTracksTextView=false
        view.textContainer?.lineFragmentPadding=0
        view.isVerticallyResizable=false
        return view
    }
    func updateNSView(_ view:BodyView,context:Context){
        guard let storage=view.textStorage else{return}
        let size=text.utf8.count
        if view.byteCount>size || (!appendOnly && view.lastValue != text) {
            storage.setAttributedString(NSAttributedString())
            view.byteCount=0;view.lastLength = -1
            if !appendOnly {view.lastValue=text}
        }
        if view.lastColor != color {
            view.textColor=color;view.lastColor=color
        }
        guard size>view.byteCount else{return}
        let start=text.utf8.index(text.utf8.startIndex,offsetBy:view.byteCount)
        let delta=String(decoding:text.utf8[start...],as:UTF8.self)
        let style=NSMutableParagraphStyle();style.lineSpacing=5
        storage.append(NSAttributedString(string:delta,attributes:[.font:NSFont.systemFont(ofSize:15),.foregroundColor:color,.paragraphStyle:style]))
        view.byteCount=size
        view.invalidateIntrinsicContentSize()
    }
    func sizeThatFits(_ proposal:ProposedViewSize,nsView view:BodyView,context:Context)->CGSize? {
        guard let width=proposal.width,width.isFinite,width>1,
              let box=view.textContainer,let layout=view.layoutManager else{return nil}
        if view.cachedSize.width==width && view.lastLength==view.byteCount {return view.cachedSize}
        if box.size.width != width {box.size=CGSize(width:width,height:CGFloat.greatestFiniteMagnitude)}
        layout.ensureLayout(for:box)
        view.cachedSize=CGSize(width:width,height:ceil(layout.usedRect(for:box).height)+3)
        view.lastLength=view.byteCount
        return view.cachedSize
    }
}
