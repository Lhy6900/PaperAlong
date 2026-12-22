import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Render only requested figures, in a separate PDF context away from the reader's main thread.
actor GuideFigures {
    static let shared=GuideFigures()
    private let cache=NSCache<NSString, NSData>()
    private init(){cache.totalCostLimit=16*1024*1024}
    func image(book:Book,item:Visual)->String? {
        guard ["figure","table","algorithm"].contains(item.kind),item.page>0,item.page<=book.pages,
              item.rect.count==4,item.rect.allSatisfy({(0...1).contains($0)}),!Task.isCancelled else{return nil}
        let key="\(book.id):\(item.page):\(item.rect)" as NSString
        if let stored=cache.object(forKey:key){return (stored as Data).base64EncodedString()}
        guard let doc=CGPDFDocument(book.url as CFURL),let page=doc.page(at:item.page) else{return nil}
        let bounds=page.getBoxRect(.cropBox)
        let rotate=page.rotationAngle%180 != 0
        let w=rotate ? bounds.height:bounds.width,h=rotate ? bounds.width:bounds.height
        guard w>0,h>0,w.isFinite,h.isFinite else{return nil}
        let r=item.rect
        guard r[2]>r[0],r[3]>r[1] else{return nil}
        // The catalog uses top-left fractions of the rotated crop box. Quartz uses bottom-left.
        let frame=CGRect(x:0,y:0,width:w,height:h)
        let rect=CGRect(x:r[0]*w,y:(1-r[3])*h,width:(r[2]-r[0])*w,height:(r[3]-r[1])*h)
            .insetBy(dx:-2,dy:-2).intersection(frame)
        guard rect.width>2,rect.height>2 else{return nil}
        let scale=min(4,1500/max(rect.width,rect.height))
        guard let ctx=CGContext(data:nil,width:Int(ceil(rect.width*scale)),height:Int(ceil(rect.height*scale)),
            bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,
            bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else{return nil}
        ctx.setFillColor(gray:1,alpha:1);ctx.fill(CGRect(x:0,y:0,width:ctx.width,height:ctx.height))
        ctx.scaleBy(x:scale,y:scale);ctx.translateBy(x:-rect.minX,y:-rect.minY)
        ctx.concatenate(page.getDrawingTransform(.cropBox,rect:frame,rotate:0,preserveAspectRatio:true))
        ctx.drawPDFPage(page)
        let data=NSMutableData()
        guard let image=ctx.makeImage(),let out=CGImageDestinationCreateWithData(data,UTType.png.identifier as CFString,1,nil) else{return nil}
        CGImageDestinationAddImage(out,image,nil)
        guard CGImageDestinationFinalize(out) else{return nil}
        cache.setObject(data,forKey:key,cost:data.length)
        return (data as Data).base64EncodedString()
    }
}
