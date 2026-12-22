import AppKit

// The installer carries the original amber ICNS. Finder and the live Dock
// tile use the same per-theme artwork as the reading and library windows.
enum CompanionIcon {
    private static let cache:NSCache<NSString,NSImage> = {
        let cache=NSCache<NSString,NSImage>()
        cache.countLimit=5
        return cache
    }()

    static func image(for palette:Palette)->NSImage {
        let key=palette.id as NSString
        if let hit=cache.object(forKey:key){return hit}
        let image=NSImage(size:NSSize(width:512,height:512))
        for px in [32,64,128,512] {
            let rep=NSBitmapImageRep(cgImage:render(palette,pixels:px))
            rep.size=image.size
            image.addRepresentation(rep)
        }
        cache.setObject(image,forKey:key)
        return image
    }
    static func updateAppearance(_ palette:Palette) {
        let art=image(for:palette)
        NSApp.applicationIconImage=art
        let tile=NSApp.dockTile
        let view=tile.contentView as? NSImageView ?? NSImageView(frame:NSRect(origin:.zero,size:tile.size))
        view.imageScaling = .scaleProportionallyUpOrDown
        view.image=art
        if tile.contentView !== view {tile.contentView=view}
        tile.display()
        FinderIcon.schedule(palette)
    }

    static func render(_ palette:Palette,pixels:Int)->CGImage {
        func bitmap(_ n:Int)->CGContext {
            CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:0,
                      space:CGColorSpace(name:CGColorSpace.sRGB)!,
                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        }
        let n=max(192,pixels)
        let g=bitmap(n)
        let scale=CGFloat(n)/1024
        g.translateBy(x:0,y:CGFloat(n))
        g.scaleBy(x:scale,y:-scale)
        // The tile occupies the central 824 px of the 1024 px macOS canvas.
        g.translateBy(x:100,y:100)
        g.scaleBy(x:4.12,y:4.12)
        IconScene(g:g,p:palette,small:pixels<=64,unit:scale*4.12).draw()
        let master=g.makeImage()!
        if n==pixels {return master}
        let target=bitmap(pixels)
        target.interpolationQuality = .high
        target.draw(master,in:CGRect(x:0,y:0,width:pixels,height:pixels))
        return target.makeImage()!
    }
}

// 200 × 200, with the origin at the top left of the rounded tile.
private struct IconScene {
    let g:CGContext
    let p:Palette
    let small:Bool
    let unit:CGFloat
    private var amber:Bool {p == .amber}
    private var tile:CGPath {
        let path=CGMutablePath()
        path.move(to:CGPoint(x:64,y:0))
        var turn=CGAffineTransform.identity
        let rotate=CGAffineTransform(a:0,b:1,c:-1,d:0,tx:200,ty:0)
        for _ in 0..<4 {
            path.addLine(to:CGPoint(x:136,y:0),transform:turn)
            path.addCurve(to:CGPoint(x:186,y:14),control1:CGPoint(x:163,y:0),control2:CGPoint(x:175,y:3),transform:turn)
            path.addCurve(to:CGPoint(x:200,y:64),control1:CGPoint(x:197,y:25),control2:CGPoint(x:200,y:37),transform:turn)
            turn=turn.concatenating(rotate)
        }
        path.closeSubpath()
        return path
    }
    private func color(_ hex:Int,_ alpha:CGFloat=1)->CGColor {
        Brand.swatch(hex).copy(alpha:alpha)!
    }
    private func wash(_ stops:[CGColor],_ a:CGPoint,_ b:CGPoint) {
        let gradient=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:stops as CFArray,locations:nil)!
        g.drawLinearGradient(gradient,start:a,end:b,options:[.drawsAfterEndLocation,.drawsBeforeStartLocation])
    }
    private func light(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ hex:Int,_ alpha:CGFloat) {
        g.saveGState()
        g.translateBy(x:x,y:y)
        g.scaleBy(x:w,y:h)
        let stops=[color(hex,alpha),color(hex,alpha*0.5),color(hex,0)]
        let gradient=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:stops as CFArray,locations:nil)!
        g.drawRadialGradient(gradient,startCenter:.zero,startRadius:0,endCenter:.zero,endRadius:1,options:[])
        g.restoreGState()
    }
    private func sky() {
        let tones=amber ? [0x13194F,0x43377D,0xAE6092,0xFF9C64,0x742D56] :
            [p.mix(0x101633,p.heading,0.5),p.mix(0x353972,p.link,0.7),
             p.mix(p.marker,p.link,0.4),p.mix(p.marker,0xFFF1CB,0.43),p.mix(p.link,p.heading,0.58)]
        wash(tones.map{color($0)},CGPoint(x:88,y:0),CGPoint(x:115,y:202))
        light(47,113,125,80,amber ? 0xFF965A:p.marker,0.85)
        light(26,100,71,67,0xFFF4C6,0.54)
        light(156,79,91,85,amber ? 0xC879AB:p.marker,0.36)
        light(169,42,42,42,0xFFA844,0.35)
        light(169,42,25,25,0xFFBC51,0.6)
        if !small {
            for (x,y,r) in [(25.0,39.0,0.8),(88,23,0.55),(108,42,0.95),(122,21,0.5),(181,63,0.7),(15,85,0.55)] {
                g.setFillColor(color(0xFFF5D5,0.66))
                g.fillEllipse(in:CGRect(x:x-r,y:y-r,width:r*2,height:r*2))
            }
        }
    }
    func draw() {
        let outline=tile
        g.saveGState()
        g.setShadow(offset:CGSize(width:0,height:-3*unit),blur:5*unit,color:color(0x07051F,0.32))
        g.setFillColor(color(0x242754))
        g.addPath(outline)
        g.fillPath()
        g.restoreGState()
        g.addPath(outline)
        g.clip()
        sky()
        light(104,151,135,49,amber ? 0xFFD389:0xFFEECE,0.46)
        light(96,175,78,18,amber ? 0x60193E:p.heading,0.44)
        g.saveGState()
        g.translateBy(x:8,y:35)
        g.scaleBy(x:1.045,y:1.045)
        g.setShadow(offset:CGSize(width:0,height:-4*unit),blur:6*unit,color:color(0x33112F,0.38))
        g.beginTransparencyLayer(auxiliaryInfo:nil)
        Companions(g:g,palette:p,small:small).duo(starLift:9)
        g.endTransparencyLayer()
        g.restoreGState()

        // Soft edge highlights separate the tile from light and dark desktops.
        g.addPath(outline)
        g.setLineWidth(2.2)
        g.replacePathWithStrokedPath()
        g.clip()
        wash([color(0xFFFFFF,0.37),color(0xFFFFFF,0.05),color(0x1A072B,0.2)],
             CGPoint(x:100,y:0),CGPoint(x:100,y:200))
    }
}
