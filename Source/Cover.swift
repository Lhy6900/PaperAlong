import SwiftUI
import CoreGraphics

// A separate PDF context keeps scrolling independent of the open document.
private actor Covers {
    static let shared=Covers()
    private let cache=NSCache<NSString,CGImage>()
    private init(){cache.countLimit=96}

    func thumbnail(_ book:Book)->CGImage? {
        if let hit=cache.object(forKey:book.id as NSString){return hit}
        guard !Task.isCancelled,let pdf=CGPDFDocument(book.url as CFURL),let p=pdf.page(at:1) else{return nil}
        let rect=p.getBoxRect(.cropBox)
        guard rect.width>0 && rect.height>0 else{return nil}
        let ratio=p.rotationAngle%180==0 ? rect.width/rect.height:rect.height/rect.width
        let w=Int(176*min(1,ratio)),h=Int(176*min(1,1/ratio))
        guard let g=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,
             space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else{return nil}
        let frame=CGRect(x:0,y:0,width:w,height:h)
        g.setFillColor(gray:1,alpha:1);g.fill(frame)
        g.concatenate(p.getDrawingTransform(.cropBox,rect:frame,rotate:0,preserveAspectRatio:true))
        g.drawPDFPage(p)
        guard let image=g.makeImage() else{return nil}
        cache.setObject(image,forKey:book.id as NSString)
        return image
    }
}

struct CoverLift:ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let hover:Bool
    func body(content:Content)->some View {
        let up=hover && !reduced
        content.rotationEffect(.degrees(up ? -4:0),anchor:.bottomLeading)
            .scaleEffect(up ? 1.065:1)
            .shadow(color:ink.opacity(up ? 0.14:0),radius:4,y:3)
            .respond(to:up,with:Motion.settle)
    }
}

struct PaperCover:View {
    let book:Book
    @State private var image:CGImage?
    var body:some View {
        Group{
            if let image {
                Image(decorative:image,scale:2).resizable().interpolation(.high).scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius:2.5))
                    .overlay(RoundedRectangle(cornerRadius:2.5).stroke(ink.opacity(0.12),lineWidth:0.6))
                    .shadow(color:ink.opacity(0.14),radius:2,y:1)
            } else {
                Image(systemName:"doc.richtext").font(.title2).foregroundStyle(muted)
            }
        }.frame(width:39,height:48).accessibilityHidden(true)
         .task(id:book.id){
            let result=await Covers.shared.thumbnail(book)
            if !Task.isCancelled {image=result}
         }
    }
}
