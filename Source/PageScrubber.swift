import SwiftUI

// Only the tick marks are sampled for long PDFs. Dragging and text entry still
// address every page, and neither hover nor an unfinished drag moves the PDF.
struct PageScale {
    let pages:Int
    func index(_ fraction:CGFloat)->Int {
        1+Int((min(max(fraction,0),1)*CGFloat(max(0,pages-1))).rounded())
    }
    func position(_ page:Int)->CGFloat {
        CGFloat(page-1)/CGFloat(max(1,pages-1))
    }
    func chapter(at page:Int,in chapters:[Chapter])->String? {
        chapters.first(where:{$0.page==page})?.title
            ?? chapters.last(where:{$0.page<page && $0.page>0})?.title
    }
}

struct PageScrubber:View {
    let page:Int
    let total:Int
    let chapters:[Chapter]
    let seek:(Int)->Void
    @State private var preview:Int?
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlActiveState) private var windowState
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var scale:PageScale {PageScale(pages:total)}
    private func step(_ delta:Int) {
        let target=min(total,max(1,page+delta))
        if target != page {seek(target)}
    }
    var body:some View {
        GeometryReader {space in
            let width=max(1,space.size.width-6)
            let count=max(2,min(total,Int(width/4.6)+1))
            let marks=Set(chapters.filter{$0.level<=1 && $0.page>0 && $0.page<=total}
                .map{Int((scale.position($0.page)*CGFloat(count-1)).rounded())})
            let value=preview ?? page
            let position=scale.position(value)
            let nearest=Int((position*CGFloat(count-1)).rounded())
            ZStack(alignment:.leading) {
                ForEach(0..<count,id:\.self){i in
                    let x=width*CGFloat(i)/CGFloat(count-1)
                    let selected=i==nearest
                    let distance=abs(position*width-x)
                    let swell=(preview==nil || reduced) ? 0:max(0,1-distance/23)
                    let h:CGFloat=selected ? (preview==nil ? 15:22):(marks.contains(i) ? 11:7)+swell*9
                    Capsule()
                        .fill(selected ? accent:i<nearest ? accent.opacity(0.62):muted.opacity(0.34))
                        .frame(width:selected ? 3:2,height:h)
                        .position(x:3+x,y:space.size.height/2)
                }
            }
            .frame(width:space.size.width,height:space.size.height)
            .respond(to:value,with:Motion.touch)
            .respond(to:preview != nil,with:Motion.settle)
            .contentShape(Rectangle())
            .overlay {
                ScrubSurface {fraction in
                    let next=fraction.map(scale.index)
                    if preview != next {preview=next}
                } commit:{fraction in
                    let target=scale.index(fraction)
                    if target != page {seek(target)}
                }
            }
            .overlay {
                if preview != nil {
                    HStack(spacing:7){
                        Text("第 \(value) 页").fontWeight(.semibold).foregroundStyle(accent)
                            .fixedSize().countChanges(value)
                        if let title=scale.chapter(at:value,in:chapters) {
                            Divider().frame(height:12)
                            Text(title).lineLimit(1).truncationMode(.tail).foregroundStyle(ink).frame(maxWidth:148)
                        }
                    }.font(.system(size:12.5)).fixedSize(horizontal:true,vertical:false)
                        .padding(.horizontal,13).frame(height:34)
                        .background(card,in:Capsule()).overlay(Capsule().strokeBorder(ink.opacity(0.1)))
                        .shadow(color:Color.black.opacity(0.15),radius:9,y:4)
                        .offset(x:reduced ? 0:(position-0.5)*width*0.68,y:43)
                        .respond(to:value)
                        .transition(.opacity.combined(with:.offset(y:-4)))
                        .allowsHitTesting(false)
                }
            }.respond(to:preview != nil,with:Motion.touch)
        }.frame(minWidth:42,maxWidth:min(164,max(42,CGFloat(total)*10))).frame(height:32)
            .onChange(of:enabled){_,on in if !on {preview=nil}}
            .onChange(of:windowState){_,state in if state == .inactive {preview=nil}}
            .focusable()
            .onKeyPress(.leftArrow){step(-1);return .handled}
            .onKeyPress(.rightArrow){step(1);return .handled}
            .accessibilityElement(children:.ignore)
            .accessibilityLabel("翻页")
            .accessibilityValue("第 \(page) 页，共 \(total) 页")
            .accessibilityAdjustableAction{direction in
                switch direction {
                case .increment:step(1)
                case .decrement:step(-1)
                @unknown default:break
                }
            }
    }
}

// Keep the grab active outside the strip so the first and last pages are
// easy to reach. A cancelled drag never commits the preview to PDFKit.
struct ScrubSurface:NSViewRepresentable {
    var axis:Axis = .horizontal
    let preview:(CGFloat?)->Void
    let commit:(CGFloat)->Void
    func makeNSView(context:Context)->Track {Track()}
    func updateNSView(_ view:Track,context:Context) {
        view.axis=axis
        view.preview=context.environment.isEnabled ? preview:nil
        view.commit=context.environment.isEnabled ? commit:nil
    }
    final class Track:NSView {
        var axis:Axis = .horizontal
        var preview:((CGFloat?)->Void)?
        var commit:((CGFloat)->Void)?
        private var dragging=false
        override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
        override func updateTrackingAreas(){
            super.updateTrackingAreas()
            guard trackingAreas.isEmpty else{return}
            let area=NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.mouseMoved,.activeInKeyWindow,.inVisibleRect],
                                    owner:self,userInfo:nil)
            addTrackingArea(area)
        }
        private func fraction(_ event:NSEvent)->CGFloat {
            let point=convert(event.locationInWindow,from:nil)
            let distance=axis == .horizontal ? point.x-bounds.minX:bounds.maxY-point.y
            let length=axis == .horizontal ? bounds.width:bounds.height
            return min(1,max(0,(distance-3)/max(1,length-6)))
        }
        override func mouseEntered(with event:NSEvent){preview?(fraction(event))}
        override func mouseMoved(with event:NSEvent){preview?(fraction(event))}
        override func mouseExited(with event:NSEvent){if !dragging {preview?(nil)}}
        override func mouseDown(with event:NSEvent){
            guard commit != nil else{return}
            dragging=true
            preview?(fraction(event))
        }
        override func mouseDragged(with event:NSEvent){if dragging {preview?(fraction(event))}}
        override func mouseUp(with event:NSEvent){
            guard dragging else{return}
            dragging=false
            preview?(nil)
            commit?(fraction(event))
        }
        override func cancelOperation(_ sender:Any?) {
            dragging=false
            preview?(nil)
        }
    }
}
