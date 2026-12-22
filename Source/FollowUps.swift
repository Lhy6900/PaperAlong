import SwiftUI

struct AskButton:View {
    var label="追问"
    let action:()->Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover=false
    var body:some View {
        Button(action:action){
            HStack(spacing:6){
                Image(systemName:"bubble.left.and.text.bubble.right")
                    .offset(y:hover && !reduced ? -1.3:0)
                    .rotationEffect(.degrees(hover && !reduced ? -8:0))
                Text(label)
            }
                .font(.system(size:12.5,weight:.medium))
                .foregroundStyle(hover ? paint(Brand.theme.buttonLabel):accent).padding(.horizontal,9).frame(height:27)
                .background {
                    let shape=RoundedRectangle(cornerRadius:8,style:.continuous)
                    shape.fill(accent.opacity(0.065))
                        .overlay(shape.fill(Brand.theme.button).opacity(hover ? 1:0))
                }
                .fixedSize().contentShape(Rectangle())
        }.buttonStyle(TouchStyle()).respond(to:hover).onHover{hover=$0}
            .accessibilityLabel(label).help(label != "全局追问" && label != "问全文" ? "带着原文和伴读继续问  ⌘J":"针对整篇论文提问")
    }
}

// One instance per open paper. Chat windows retain their own paper's index across switches.
final class ConversationIndex:ObservableObject {
    @Published private(set) var rows=[Conversation]()
    private(set) var count=0
    private var ready=false
    private var stamp:Date?
    private var token=0
    private var loading=false
    private func publish(_ items:[Conversation],stamp:Date?) {
        token += 1
        ready=true;loading=false;self.stamp=stamp
        count=items.reduce(0){$0+$1.turns.count}
        rows=items
    }
    func refresh(_ book:Book) {
        let snapshot=changed(book.chatURL)
        guard !loading, !ready || stamp != snapshot else{return}
        if snapshot==nil {publish([],stamp:nil);return}
        loading=true
        let request=token
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let items=book.conversations.filter{!$0.turns.isEmpty}
            DispatchQueue.main.async {
                guard let self, self.token==request else{return}
                self.publish(items,stamp:snapshot)
            }
        }
    }
    // An immediate click before the initial scan finishes must still find the old thread.
    func current(_ book:Book)->[Conversation] {
        if !ready {
            let d=changed(book.chatURL)
            publish(book.conversations.filter{!$0.turns.isEmpty},stamp:d)
        }
        return rows
    }
    func saved(_ thread:Conversation,in book:Book) {
        var next=current(book).filter{$0.id != thread.id}
        if !thread.turns.isEmpty {
            // Reading a reply changes its badge, never its position in history.
            let position=next.firstIndex{$0.updated<thread.updated} ?? next.endIndex
            next.insert(thread,at:position)
        }
        publish(next,stamp:changed(book.chatURL))
    }
    func removed(_ id:String,in book:Book) {
        publish(current(book).filter{$0.id != id},stamp:changed(book.chatURL))
    }
}

struct UnreadReplyDot:View {
    var body:some View {
        Circle().fill(accent).frame(width:7,height:7).padding(2)
            .accessibilityElement(children:.ignore).accessibilityLabel("有未读回复").help("有未读回复")
    }
}

struct HistoryLabel:View {
    @ObservedObject var index:ConversationIndex
    let selected:Bool
    let slim:Bool
    var body:some View {
        HStack(spacing:5){
            if !slim {Image(systemName:"clock.arrow.circlepath").font(.system(size:12,weight:.medium))}
            Text("追问历史").font(.system(size:12,weight:.semibold))
            Text(String(index.count)).font(.system(size:11,weight:.bold,design:.rounded)).countChanges(index.count)
                .padding(.horizontal,5).frame(minWidth:18,minHeight:18)
                .foregroundStyle(accent).background(accent.opacity(0.11),in:Capsule())
        }.foregroundStyle(selected ? accent:ink).fixedSize()
            .accessibilityElement(children:.ignore).accessibilityLabel("追问历史，\(index.count) 次追问")
            .help("本篇共 \(index.count) 次追问，\(index.rows.count) 个对话")
    }
}

struct ConversationTab:View {
    @ObservedObject var s:Store
    let slim:Bool
    @State private var hover=false
    var body:some View {
        Button {
            let show = !s.historyOpen
            s.closeInsight()
            s.historyOpen=show
        }label:{
            HistoryLabel(index:s.discussions,selected:s.historyOpen,slim:slim)
                .padding(.horizontal,slim ? 7:10).frame(height:28)
                .background(s.historyOpen || hover ? accent.opacity(0.1):Color.clear,in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle()).fixedSize()
        }.buttonStyle(TouchStyle()).onHover{hover=$0}.respond(to:hover).respond(to:s.historyOpen).accessibilityAddTraits(s.historyOpen ? .isSelected:[])
    }
}

enum ConversationScope:Hashable { case all,paper,page }
struct HistoryHit:Identifiable {
    let thread:Conversation
    let turn:Turn
    let count:Int
    var id:String {thread.id}
    static func matches(_ items:[Conversation],scope:ConversationScope,page:Int,term:String)->[HistoryHit] {
        items.compactMap{t in
            if scope == .page && (t.page==0 || t.page != page) || scope == .paper && t.page != 0 {return nil}
            guard let last=t.turns.last else{return nil}
            if term.isEmpty {return HistoryHit(thread:t,turn:last,count:t.turns.count)}
            if t.location.localizedCaseInsensitiveContains(term) {return HistoryHit(thread:t,turn:last,count:t.turns.count)}
            var hit:Turn?,count=0
            for turn in t.turns where turn.q.localizedCaseInsensitiveContains(term) || turn.a.localizedCaseInsensitiveContains(term) {
                hit=turn;count+=1
            }
            guard let hit else{return nil}
            return HistoryHit(thread:t,turn:hit,count:count)
        }
    }
}

struct FollowUps:View {
    @ObservedObject var s:Store
    let book:Book
    @ObservedObject var index:ConversationIndex
    @State private var query=""
    @State private var scope=ConversationScope.all
    private func summary(_ count:Int,_ threads:Int)->some View {
        HStack(spacing:7){
            Text("\(count) 次追问").font(.system(size:17,weight:.semibold)).foregroundStyle(accent)
            Text("·  \(threads) 个对话").font(.callout).foregroundStyle(muted)
        }.fixedSize()
    }
    private var filters:some View {
        Picker("范围",selection:$scope){
            Text("全部").tag(ConversationScope.all)
            Text("全局").tag(ConversationScope.paper)
            Text("第 \(s.page) 页").tag(ConversationScope.page)
        }.labelsHidden().pickerStyle(.segmented).controlSize(.small).fixedSize()
    }
    var body:some View {
        let term=query.trimmingCharacters(in:.whitespacesAndNewlines)
        let rows=HistoryHit.matches(index.rows,scope:scope,page:s.page,term:term)
        let count=rows.reduce(0){$0+$1.count}
        VStack(spacing:0){
            VStack(alignment:.leading,spacing:12){
                ViewThatFits(in:.horizontal){
                    HStack{summary(count,rows.count);Spacer();filters}
                    VStack(alignment:.leading,spacing:9){summary(count,rows.count);filters}
                }.monospacedDigit()
                HStack(spacing:8){
                    Image(systemName:"magnifyingglass").foregroundStyle(muted)
                    TextField("搜索这篇论文里的问题和回答",text:$query).textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button{query=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(muted)}.buttonStyle(.plain).help("清空搜索")
                    }
                }.padding(.horizontal,11).frame(height:34).background(card,in:RoundedRectangle(cornerRadius:9))
                 .overlay(RoundedRectangle(cornerRadius:9).stroke(ink.opacity(0.11)))
            }.padding(18)
            if rows.isEmpty {
                VStack(spacing:10){
                    LeafCompanions(width:104)
                    Text(index.rows.isEmpty ? "还没有追问":"没有匹配的对话").font(.headline)
                    if index.rows.isEmpty {
                        Text("选中一段原文追问，或点「全局追问」问整篇。").font(.callout).foregroundStyle(muted)
                    } else {
                        Button("查看全部"){scope = .all;query=""}
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing:10){
                        ForEach(rows){hit in
                            FollowUpCard(s:s,book:book,thread:hit.thread,turn:hit.turn,term:term)
                        }
                    }.padding(.horizontal,16).padding(.bottom,14)
                }
            }
        }.foregroundStyle(ink).onAppear{index.refresh(book)}
    }
}

private struct FollowUpCard:View {
    @ObservedObject var s:Store
    let book:Book
    let thread:Conversation
    let turn:Turn
    let term:String
    @State private var hover=false
    var version:String {
        if let n=s.editions.firstIndex(where:{$0.id==thread.version}){return "v\(n+1)"}
        return thread.version.isEmpty ? "原文":"历史版本"
    }
    var date:String {
        let d=Date(timeIntervalSince1970:thread.updated)
        return Calendar.current.isDateInToday(d) ? "今天 "+String(stamp(thread.updated).suffix(8).prefix(5)):String(stamp(thread.updated).prefix(16))
    }
    // Cards stay native and lightweight. Opening the thread renders the original in full.
    private static let math=try! NSRegularExpression(pattern:#"(?s)\\\[.*?\\\]|\\\(.*?\\\)|\$\$.*?\$\$|(?<!\\)\$[^$\n]+?\$"#)
    func preview(_ v:String)->String {
        if term.isEmpty {
            let snippet=String(v.prefix(1200))
            let plain=Self.math.stringByReplacingMatches(in:snippet,range:NSRange(snippet.startIndex...,in:snippet),withTemplate:"〔公式〕")
            return String(plain.prefix(200)).split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")
        }
        let text=v.replacingOccurrences(of:"\n",with:" ")
        guard let hit=text.range(of:term,options:[.caseInsensitive,.diacriticInsensitive]),
              let start=text.index(hit.lowerBound,offsetBy:-16,limitedBy:text.startIndex) else{return String(text.prefix(200))}
        return (start==text.startIndex ? "":"…")+String(text[start...].prefix(200))
    }
    var body:some View {
        VStack(alignment:.leading,spacing:9){
            HStack(spacing:8){
                if thread.whole {
                    Label("全文",systemImage:"book.pages").foregroundStyle(accent)
                } else if !thread.paragraph {
                    Button{
                        if thread.guide {s.showGuide()}
                        else if let v=s.visualList.first(where:{$0.id==thread.visualID}) {s.showVisual(v,reveal:true)}
                        else {s.go(thread.page,selectFirst:false);return}
                        if let id=thread.insightID,s.insightHistory.contains(where:{$0.id==id}) {s.insightVersion[s.insightKey]=id}
                    }label:{Label(thread.location,systemImage:"arrow.up.left").foregroundStyle(accent)}
                        .buttonStyle(.plain).help("回到对应解读")
                } else {
                Button {
                    if let b=s.byID[thread.anchor] ?? s.index.blocks.first(where:{$0.text==thread.original}) {
                        s.select(b,reveal:true)
                    } else {s.go(thread.page,selectFirst:false)}
                }label:{
                    Label("第 \(thread.page) 页",systemImage:"arrow.up.left").foregroundStyle(accent)
                }.buttonStyle(.plain).help("定位到对应原文")
                }
                Text(version).padding(.horizontal,6).padding(.vertical,2).background(selectedTint,in:Capsule()).help(thread.versionLabel)
                Text("\(thread.turns.count) 轮")
                Spacer()
                if thread.hasUnread {UnreadReplyDot()}
                Text(date)
            }.font(.system(size:12)).foregroundStyle(muted)
            Button {
                let unread=term.isEmpty ? thread.turns.first{$0.unread==true}:nil
                s.openChat(book,thread,at:unread?.id ?? turn.id)
            }label:{
                VStack(alignment:.leading,spacing:7){
                    Text(preview(turn.q)).font(.system(size:15,weight:.semibold)).lineLimit(2).lineSpacing(3)
                    if !turn.a.isEmpty {
                        Text(preview(turn.a)).font(.system(size:13)).foregroundStyle(muted).lineLimit(2).lineSpacing(3)
                    }
                    HStack{
                        if turn.incomplete==true {Text("回答未完成").foregroundStyle(accent)}
                        Text(turn.model.isEmpty ? turn.agent:turn.model).lineLimit(1).truncationMode(.middle).foregroundStyle(muted)
                        Spacer()
                        Text("继续追问").foregroundStyle(accent)
                        Image(systemName:"arrow.up.right").foregroundStyle(accent)
                    }.font(.system(size:12,weight:.medium)).padding(.top,3)
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(TouchStyle(scale:0.988)).accessibilityLabel("继续追问，"+preview(turn.q))
        }.padding(15).background(card,in:RoundedRectangle(cornerRadius:12))
        .overlay(RoundedRectangle(cornerRadius:12).stroke(hover ? accent.opacity(0.38):ink.opacity(0.09)))
        .respond(to:hover).onHover{hover=$0}
    }
}
