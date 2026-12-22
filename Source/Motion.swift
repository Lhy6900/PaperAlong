import SwiftUI

// Scope animation to the control that changed. Never put the PDF, the reading
// store or a stream of incoming notes inside an animated transaction.
enum Motion {
    static let touch=Animation.easeOut(duration:0.12)
    static let settle=Animation.spring(duration:0.28,bounce:0.14)
    static let slide=Animation.smooth(duration:0.22)
}

private struct Response<Value:Equatable>:ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let value:Value
    let animation:Animation
    func body(content:Content)->some View {
        content.animation(reduced ? nil:animation,value:value)
    }
}

extension View {
    func respond<Value:Equatable>(to value:Value,with animation:Animation=Motion.touch)->some View {
        modifier(Response(value:value,animation:animation))
    }
    func countChanges(_ number:Int)->some View {
        monospacedDigit().contentTransition(.numericText(value:Double(number)))
            .respond(to:number,with:Motion.slide)
    }
}

struct TouchStyle:ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    var scale:CGFloat=0.94
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? scale:1)
            .opacity(configuration.isPressed ? 0.76:1)
            .respond(to:configuration.isPressed,with:configuration.isPressed ? .easeOut(duration:0.075):Motion.settle)
    }
}

// The pointer illuminates just one part of the rim. Its updates stay local
// to the button and stop entirely when the pointer leaves.
struct CompanionButtonStyle:ButtonStyle {
    func makeBody(configuration:Configuration)->some View {
        CompanionCapsule(label:configuration.label,pressed:configuration.isPressed)
    }
}
private struct CompanionCapsule<Label:View>:View {
    let label:Label
    let pressed:Bool
    @State private var point:CGPoint?
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        let hot=point != nil && enabled
        let shape=Capsule()
        label.foregroundStyle(paint(Brand.theme.buttonLabel))
            .background {
                shape.fill(Brand.theme.button)
                    .shadow(color:paint(Brand.theme.last).opacity(pressed ? 0.12:hot ? 0.33:0.19),
                            radius:pressed ? 2:hot ? 7:4,y:pressed ? 1:hot ? 3:2)
                    .overlay {
                        GeometryReader {proxy in
                            let spot=point ?? .zero
                            let center=UnitPoint(x:spot.x/max(1,proxy.size.width),y:spot.y/max(1,proxy.size.height))
                            let glow=RadialGradient(colors:[Color.white,Color.white.opacity(0.38),.clear],
                                                    center:center,startRadius:0,endRadius:59)
                            ZStack {
                                shape.fill(glow).opacity(hot ? 0.14:0)
                                shape.strokeBorder(glow,lineWidth:1.6).opacity(hot ? 0.85:0)
                            }
                        }.allowsHitTesting(false)
                    }
                    .overlay(shape.strokeBorder(.white.opacity(0.22)))
            }
            .brightness(pressed ? -0.06:0)
            .scaleEffect(reduced ? 1:pressed ? 0.965:hot ? 1.018:1)
            .respond(to:pressed,with:pressed ? .easeOut(duration:0.075):Motion.settle)
            .respond(to:hot,with:Motion.settle)
            .contentShape(shape)
            .onContinuousHover { phase in
                switch phase {
                case .active(let p):if enabled {point=reduced ? CGPoint(x:42,y:4):p}
                case .ended:point=nil
                }
            }
    }
}

// A LazyVStack reports rows near the viewport. Animate a short local step,
// never a journey across a paper. This set doesn't publish scroll events.
final class ReadingTargets {
    var nearby=Set<String>()
    func reveal(_ id:String,in scroll:ScrollViewProxy,animated:Bool) {
        guard !id.isEmpty else{return}
        let step=animated && nearby.contains(id)
        withAnimation(step ? .smooth(duration:0.235):nil) {
            scroll.scrollTo(id,anchor:.top)
        }
    }
}
