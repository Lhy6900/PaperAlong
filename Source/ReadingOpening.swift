import SwiftUI

/// A quiet frontispiece. The only start control lives in the toolbar.
struct ReadingOpening:View {
    @State private var lit=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        VStack(spacing:0) {
            ZStack {
                Stars().frame(maxWidth:346).frame(height:137)
                    .scaleEffect(lit ? 1.10:1).opacity(lit ? 1:0.77)
                Ellipse().fill(RadialGradient(colors:[detailInk.opacity(lit ? 0.12:0.18),.clear],
                                               center:.center,startRadius:0,endRadius:55))
                    .frame(width:110,height:110).scaleEffect(x:lit ? 0.73:1,y:0.13).offset(y:49)
                LeafCompanions(width:138)
                    .shadow(color:night.opacity(0.11),radius:8,y:6)
                    .rotationEffect(.degrees(lit ? -3:0)).offset(y:lit ? -12:-6)
            }.contentShape(Rectangle()).onHover{lit=$0 && !reduced}
                .respond(to:lit,with:.spring(duration:0.46,bounce:0.21)).accessibilityHidden(true)
            Text("一起读这篇论文")
                .font(.custom("Songti SC Bold",size:25)).tracking(1.5).foregroundStyle(night)
            Text(Brand.slogan)
                .font(.custom("Georgia-Italic",size:15)).lineLimit(1).minimumScaleFactor(0.86).foregroundStyle(detailInk).padding(.top,5)
            Text("先看全局导读，再对照原文逐段细读。\n遇到想深究的地方，点选原文就能追问。")
                .font(.system(size:13)).lineSpacing(7).multilineTextAlignment(.center)
                .foregroundStyle(muted).fixedSize(horizontal:false,vertical:true).padding(.top,20)
        }.padding(.bottom,10)
    }
    private struct Stars:View {
        var body:some View {
            Canvas {context,size in
                for (x,y,r) in [(0.22,49.0,3.5),(0.29,31.0,1.6),(0.8,61.0,2.5),(0.76,43.0,1.4)] {
                    var star=Path()
                    let center=CGPoint(x:x*size.width,y:y)
                    star.move(to:CGPoint(x:center.x,y:y-r*1.3))
                    for point in [CGPoint(x:center.x+r,y:y),CGPoint(x:center.x,y:y+r*1.3),
                                  CGPoint(x:center.x-r,y:y),CGPoint(x:center.x,y:y-r*1.3)] {
                        star.addQuadCurve(to:point,control:center)
                    }
                    context.fill(star,with:.color(detailInk.opacity(0.5)))
                }
            }
        }
    }
}
