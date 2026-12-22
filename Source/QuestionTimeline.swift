import SwiftUI

// Publish only changes of question or visibility, not every pixel scrolled.
private struct QuestionAtTop:PreferenceKey {
    static let defaultValue:String?=nil
    static func reduce(value:inout String?,nextValue:()->String?) {value=value ?? nextValue()}
}
private struct VisibleReplies:PreferenceKey {
    static let defaultValue=Set<String>()
    static func reduce(value:inout Set<String>,nextValue:()->Set<String>) {value.formUnion(nextValue())}
}

struct ReplyVisibility:View {
    let thread:String
    let turn:String
    let height:CGFloat
    var body:some View {
        GeometryReader {area in
            let rect=area.frame(in:.named(thread))
            let visible=min(rect.maxY,height)-max(rect.minY,0)
            Color.clear.preference(key:VisibleReplies.self,value:visible>=min(14,max(1,rect.height)) ? [turn]:[])
        }
    }
}

struct QuestionTimeline<Empty:View,Row:View>:View {
    @ObservedObject var chat:Chat
    let covered:Bool
    @ViewBuilder let empty:()->Empty
    @ViewBuilder let row:(Turn,CGFloat)->Row
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var current:String?
    @State private var seekTarget:String?
    @State private var visible=Set<String>()
    private var turns:[Turn] {chat.thread.turns}
    private var readable:Set<String> {chat.isKey && !covered ? visible:[]}
    var body:some View {
        GeometryReader {area in
            let height=area.size.height
            let multiple=turns.count>1
            ScrollViewReader {proxy in
                HStack(spacing:0) {
                    if multiple {
                        QuestionScale(turns:turns,current:current) {id in
                            seekTarget=id
                            let a=turns.firstIndex{$0.id==id} ?? 0
                            let b=turns.firstIndex{$0.id==current} ?? 0
                            withAnimation(!reduced && abs(a-b)==1 ? Motion.slide:nil){proxy.scrollTo(id,anchor:.top)}
                        }.zIndex(1)
                    }
                    ScrollView {
                        VStack(alignment:.leading,spacing:0){
                            if turns.isEmpty {empty()}
                            ForEach(turns){turn in
                                row(turn,height)
                                    .environment(\.replyViewport,ReplyViewport(name:chat.thread.id,height:height,seekingElsewhere:seekTarget != nil && seekTarget != turn.id))
                                    .padding(.vertical,11)
                                    .frame(maxWidth:.infinity,minHeight:multiple && turn.id==turns.last?.id ? height:0,alignment:.topLeading)
                                    .background {
                                        GeometryReader {block in
                                            let rect=block.frame(in:.named(chat.thread.id))
                                            Color.clear.preference(key:QuestionAtTop.self,value:rect.minY<=12 && rect.maxY>12 ? turn.id:nil)
                                        }
                                    }
                                    .id(turn.id)
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading)
                            .padding(.leading,multiple ? 4:22).padding(.trailing,22)
                    }.coordinateSpace(name:chat.thread.id)
                        .onPreferenceChange(QuestionAtTop.self){if let id=$0 {current=id}}
                        .onPreferenceChange(VisibleReplies.self){visible=$0}
                        .task(id:readable){
                            let ids=readable
                            guard !ids.isEmpty else{return}
                            // A reply briefly passing through the viewport during a jump stays unread.
                            do {try await Task.sleep(for:.milliseconds(320))} catch {return}
                            chat.markRead(ids)
                        }
                        .onReceive(NotificationCenter.default.publisher(for:NSScrollView.willStartLiveScrollNotification)){note in
                            if seekTarget != nil,(note.object as? NSScrollView)?.window===chat.window {seekTarget=nil}
                        }
                        .onChange(of:turns.last?.id,initial:true){_,id in
                            // Sending a new question can move the window. Receiving text never does.
                            if let id,chat.jumpID==nil {
                                seekTarget=id
                                let token=chat.jumpToken
                                DispatchQueue.main.async{
                                    guard chat.jumpID==nil,chat.jumpToken==token,chat.thread.turns.last?.id==id else{return}
                                    proxy.scrollTo(id,anchor:.top)
                                }
                            }
                        }
                        .task(id:seekTarget){
                            // A preceding 5000pt answer may still be resizing when SwiftUI
                            // first computes the appended row's position. Retry briefly, cancelling on user scroll.
                            guard let id=seekTarget else{return}
                            for delay in [125,245] {
                                do {try await Task.sleep(for:.milliseconds(delay))} catch{return}
                                guard seekTarget==id else{return}
                                if current != id {proxy.scrollTo(id,anchor:.top)}
                            }
                            seekTarget=nil
                        }
                        .onChange(of:chat.jumpToken,initial:true){_,token in
                            if let id=chat.jumpID {
                                seekTarget=id
                                DispatchQueue.main.async{
                                    guard token==chat.jumpToken else{return}
                                    proxy.scrollTo(id,anchor:.top)
                                    chat.jumpID=nil
                                }
                            }
                        }
                }
            }
        }
    }
}

private struct QuestionScale:View {
    let turns:[Turn]
    let current:String?
    let seek:(String)->Void
    @State private var preview:Int?
    @Environment(\.controlActiveState) private var windowState
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var scale:PageScale {PageScale(pages:turns.count)}
    private var index:Int {(turns.firstIndex{$0.id==current} ?? 0)+1}
    private func jump(_ n:Int){
        guard turns.indices.contains(n-1) else{return}
        preview=nil
        seek(turns[n-1].id)
    }
    private func step(_ delta:Int)->some View {
        let label=delta<0 ? "上一问":"下一问"
        return Button{jump(index+delta)}label:{
            Image(systemName:delta<0 ? "chevron.up":"chevron.down")
                .font(.system(size:11,weight:.semibold)).frame(width:28,height:22).contentShape(Rectangle())
        }.buttonStyle(TouchStyle()).disabled(!turns.indices.contains(index+delta-1))
            .accessibilityLabel(label).help(label)
    }
    var body:some View {
        GeometryReader {space in
            let tall=space.size.height>138
            VStack(spacing:4) {
                if space.size.height>82 {step(-1)}
                if tall {
                    Text(String(index)).fontWeight(.semibold).foregroundStyle(accent).countChanges(index)
                        .frame(width:27,height:20).background(selectedTint,in:RoundedRectangle(cornerRadius:6))
                }
                ticks.frame(maxHeight:max(40,min(360,CGFloat(turns.count)*13)))
                if tall {Text(String(turns.count)).foregroundStyle(muted)}
                if space.size.height>82 {step(1)}
            }.font(.system(size:12,design:.rounded)).monospacedDigit()
                .frame(width:30,height:space.size.height)
        }.frame(width:30).padding(.leading,6)
            .onChange(of:windowState){_,state in if state == .inactive {preview=nil}}
    }
    private var ticks:some View {
        GeometryReader {area in
            let length=max(1,area.size.height-6)
            let value=min(preview ?? index,turns.count)
            let y=3+length*scale.position(value)
            ZStack(alignment:.topLeading) {
                ForEach(1...turns.count,id:\.self){n in
                    let selected=n==index
                    let position=3+length*scale.position(n)
                    let swell=preview==nil || reduced ? 0:max(0,1-abs(position-y)/22)
                    Capsule().fill(selected ? accent:n<index ? accent.opacity(0.62):muted.opacity(0.34))
                        .frame(width:selected ? 17:7+swell*7,height:selected ? 3:2)
                        .position(x:15,y:position)
                }
            }.frame(width:30,height:area.size.height)
                .respond(to:value,with:Motion.touch)
                .overlay {
                    ScrubSurface(axis:.vertical){fraction in
                        let next=fraction.map(scale.index)
                        if next != preview {preview=next}
                    }commit:{jump(scale.index($0))}
                }
                .overlay(alignment:.topLeading) {
                    if preview != nil {
                        HStack(spacing:8){
                            Text("第 \(value) 问").fontWeight(.semibold).foregroundStyle(accent).fixedSize()
                            Divider().frame(height:13)
                            Text(turns[value-1].q).lineLimit(1).foregroundStyle(ink).frame(maxWidth:178,alignment:.leading)
                        }.fixedSize(horizontal:true,vertical:false)
                            .padding(.horizontal,12).frame(height:32)
                            .background(card,in:Capsule()).overlay(Capsule().strokeBorder(ink.opacity(0.1)))
                            .shadow(color:Color.black.opacity(0.13),radius:8,y:3)
                            .offset(x:32,y:max(0,min(y-16,area.size.height-32)))
                            .allowsHitTesting(false)
                    }
                }
        }.focusable()
            .onKeyPress(.upArrow){jump(index-1);return .handled}
            .onKeyPress(.downArrow){jump(index+1);return .handled}
            .accessibilityElement(children:.ignore)
            .accessibilityLabel("提问导航")
            .accessibilityValue("第 \(index) 问，共 \(turns.count) 问")
            .accessibilityAdjustableAction{direction in
                switch direction {
                case .increment:jump(index+1)
                case .decrement:jump(index-1)
                @unknown default:break
                }
            }
    }
}
