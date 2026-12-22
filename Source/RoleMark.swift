import SwiftUI

// Small toolbar symbols are drawn directly at the display's backing scale.
enum ReaderRole { case reader, tutor }
struct ColumnHeading:View {
    let role:ReaderRole
    init(_ role:ReaderRole){self.role=role}
    var body:some View {
        HStack(spacing:8){
            CompanionPortrait(role,size:30)
            Text(role == .reader ? "论文原文":"中文伴读")
                .font(.system(size:15,weight:.semibold)).foregroundStyle(night)
        }.fixedSize()
    }
}
struct ToolbarRule:View {
    var body:some View{Rectangle().fill(ink.opacity(0.14)).frame(width:1,height:16)}
}
struct ButtonCluster<Content:View>:View {
    @ViewBuilder var content:()->Content
    var body:some View{
        HStack(spacing:1){content()}.padding(.horizontal,2).frame(height:31)
            .background(ink.opacity(0.042),in:RoundedRectangle(cornerRadius:9))
    }
}

struct WindowWash:View {
    var body:some View {
        LinearGradient(colors:[selectedTint,paper,card,panelTint,paint(Brand.theme.last).opacity(0.11)],
                       startPoint:.leading,endPoint:.trailing)
            .background(card).allowsHitTesting(false)
    }
}

// Only the two column portraits are interactive. Message avatars, app icon and
// the companions inside other buttons use the still artwork.
private struct Face:View,Animatable {
    let role:ReaderRole
    let theme:Palette
    var gaze:CGPoint
    var blink:CGFloat
    var light:CGFloat
    var animatableData:AnimatablePair<CGPoint.AnimatableData,AnimatablePair<CGFloat,CGFloat>> {
        get { .init(gaze.animatableData,.init(blink,light)) }
        set { gaze.animatableData=newValue.first;blink=newValue.second.first;light=newValue.second.second }
    }
    var body:some View {
        Canvas {context,bounds in
            context.scaleBy(x:bounds.width/72,y:bounds.height/72)
            context.withCGContext {
                Companions(g:$0,palette:theme,small:false).portrait(role,gaze:gaze,blink:blink,light:light)
            }
        }.allowsHitTesting(false)
    }
}

struct CompanionPortrait:View {
    let role:ReaderRole
    let size:CGFloat
    init(_ role:ReaderRole,size:CGFloat) {self.role=role;self.size=size}
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var aim:CGPoint?
    @State private var greeting=0
    @State private var nod=false
    @State private var sparkle=false
    @State private var blink=false

    var body:some View {
        let active=aim != nil || sparkle
        let human=role == .reader
        let gaze:CGPoint=reduced ? .zero:nod ? CGPoint(x:0.55,y:0.88):
            sparkle ? CGPoint(x:0.7,y:-0.92):aim ?? .zero
        Button {greeting += 1} label:{
            Face(role:role,theme:Brand.theme,gaze:gaze,blink:blink && !reduced ? 1:0,light:active ? 1:0)
                .frame(width:size,height:size)
                .overlay(Circle().strokeBorder(night.opacity(0.1),lineWidth:0.7))
                .overlay(Circle().strokeBorder(markerColor.opacity(active ? 0.88:0),lineWidth:1.4))
                .shadow(color:accent.opacity(active ? 0.23:0),radius:4,y:2)
                .scaleEffect(reduced ? 1:nod ? 0.97:active ? 1.095:1)
                .overlay(alignment:.topTrailing) {
                    let theme=Brand.theme
                    Canvas {ctx,bounds in
                        ctx.scaleBy(x:bounds.width/36,y:bounds.height/36)
                        ctx.translateBy(x:-136,y:2)
                        ctx.withCGContext {Companions(g:$0,palette:theme,small:true).star(lift:0)}
                    }.frame(width:size*0.47,height:size*0.47)
                        .scaleEffect(reduced || sparkle ? 1:0.24)
                        .rotationEffect(.degrees(reduced || sparkle ? 0:-48))
                        .offset(x:size*0.22,y:size*(reduced || sparkle ? -0.19:-0.1))
                        .opacity(sparkle ? 1:0).allowsHitTesting(false)
                }
                .respond(to:aim,with:.smooth(duration:0.17))
                .respond(to:aim != nil,with:Motion.settle)
                .respond(to:blink,with:.easeInOut(duration:0.085))
                .respond(to:nod,with:.spring(duration:0.25,bounce:0.15))
                .respond(to:sparkle,with:.spring(duration:0.34,bounce:0.24))
                .contentShape(Circle())
        }.buttonStyle(TouchStyle())
        .accessibilityLabel(human ? "论文原文，和读者打招呼":"中文伴读，和机器人打招呼")
        .onContinuousHover { phase in
            switch phase {
            case .active(let p):
                func axis(_ v:CGFloat)->CGFloat {min(1,max(-1,v*2/size-1))}
                aim=reduced ? .zero:CGPoint(x:0.48+axis(p.x)*0.52,y:axis(p.y)*0.7-0.35)
            case .ended:aim=nil
            }
        }
        .task(id:greeting){
            guard greeting>0 else{return}
            nod=true;blink = !human;sparkle=false
            do {
                try await Task.sleep(for:.milliseconds(115))
                blink=false;nod=false;sparkle=true
                try await Task.sleep(for:.milliseconds(510))
                sparkle=false
            } catch {return}
        }
        .onDisappear {aim=nil;nod=false;sparkle=false;blink=false;greeting=0}
    }
}
