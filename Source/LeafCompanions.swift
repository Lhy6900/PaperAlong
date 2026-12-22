import SwiftUI

// One set of contours for the leaf, toolbar portraits and conversation avatars.
// Paths are specified in a 180 × 132 top-left coordinate system.
struct Companions {
    let g:CGContext
    let palette:Palette
    let small:Bool
    var amber:Bool {palette == .amber}
    let navy=0x1D2143,cream=0xFFF6DB,shadow=0x12172F
    var light:Int {amber ? 0xFFAB68:palette.marker}
    var middle:Int {amber ? 0xEC5A41:palette.pastel ? palette.last:palette.link}
    var deep:Int {amber ? 0x892438:palette.pastel ? palette.link:palette.heading}

    private func fill(_ path:CGPath,_ colors:[Int],across:Bool=false,rim:CGFloat=0) {
        g.saveGState()
        g.addPath(path)
        if colors.count==1 {
            g.setFillColor(Brand.swatch(colors[0]))
            g.fillPath()
        } else {
            g.clip()
            let b=path.boundingBoxOfPath
            let stops=colors.map(Brand.swatch) as CFArray
            let gradient=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:stops,locations:nil)!
            let start=CGPoint(x:across ? b.maxX:b.minX,y:b.minY)
            let end=CGPoint(x:across ? b.minX:b.maxX,y:b.maxY)
            g.drawLinearGradient(gradient,start:start,end:end,options:[])
        }
        if rim>0 {
            g.addPath(path)
            g.setLineWidth(rim)
            g.setStrokeColor(CGColor(gray:1,alpha:0.78))
            g.strokePath()
        }
        g.restoreGState()
    }
    // Point pairs are lines. Four and six coordinates specify Bézier curves.
    private func shape(_ points:[[CGFloat]],_ colors:[Int],across:Bool=false,rim:CGFloat=0) {
        let p=CGMutablePath()
        for a in points {
            let end=CGPoint(x:a[a.count-2],y:a[a.count-1])
            if p.isEmpty {p.move(to:end)}
            else if a.count==6 {p.addCurve(to:end,control1:.init(x:a[0],y:a[1]),control2:.init(x:a[2],y:a[3]))}
            else if a.count==4 {p.addQuadCurve(to:end,control:.init(x:a[0],y:a[1]))}
            else {p.addLine(to:end)}
        }
        p.closeSubpath()
        fill(p,colors,across:across,rim:rim)
    }
    private func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat,_ colors:[Int],rim:CGFloat=0) {
        fill(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil),colors,rim:rim)
    }
    private func disk(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ colors:[Int]) {
        fill(CGPath(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r),transform:nil),colors)
    }
    private func stroke(_ x:CGFloat,_ y:CGFloat,_ u:CGFloat,_ v:CGFloat,_ width:CGFloat,_ color:Int) {
        g.setStrokeColor(Brand.swatch(color))
        g.setLineWidth(width)
        g.setLineCap(.round)
        g.move(to:.init(x:x,y:y));g.addLine(to:.init(x:u,y:v));g.strokePath()
    }
    private func glow(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ tint:Int,_ alpha:CGFloat) {
        let c=Brand.swatch(tint)
        let stops=[c.copy(alpha:alpha)!,c.copy(alpha:0)!] as CFArray
        let gradient=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:stops,locations:nil)!
        let center=CGPoint(x:x,y:y)
        g.drawRadialGradient(gradient,startCenter:center,startRadius:0,endCenter:center,endRadius:radius,options:[])
    }
    func star(lift:CGFloat) {
        g.saveGState()
        g.translateBy(x:154,y:16-lift)
        if lift>0 {g.scaleBy(x:1.14,y:1.14)}
        glow(0,0,16,0xFFAC34,0.58)
        shape([[0,-15],[2,-4,3,-3,14,0],[3,2,2,3,0,15],
               [-2,3,-3,2,-14,0],[-3,-3,-2,-4,0,-15]],[0xFFEC93,0xFFB431,0xFF8529],rim:small ? 2:0.6)
        shape([[0,-10],[2,-2],[9,0],[2,2],[0,10],[-2,2],[-9,0],[-2,-2]],[0xFFFFE6])
        g.restoreGState()
    }

    // Both companions are seen from behind, turned towards the same light.
    private func reader(_ gaze:CGPoint = .zero) {
        g.saveGState()
        // Pivot at the collar. The hood and shoulders stay grounded.
        g.translateBy(x:55+gaze.x*2.1,y:49+gaze.y*2)
        g.rotate(by:gaze.y*0.17-gaze.x*0.055)
        g.translateBy(x:-55,y:-49)
        // A narrow lit profile, with the near ear tucked into the hair.
        shape([[44,53],[46,26],[64,16],[71,21],[73,25,72,28,77,30],
               [80,31,77,33,76,34],[77,40,79,43,76,44],[69,46.5],[69,57]],
              [0xFFD599,0xFFAC73,0xE77148],across:true)
        shape([[45,51],[43,47,35,46,34,40],[29,37,30,29,34,25],
               [34,21,37,18,40,17],[42,14,45,13,48,13],[53,8,60,8,64,11],
               [69,10,73,14,75,19],[77,23,76,27,76,28],[75,24,72,21,68,20],
               [70,24,68,28,65,30],[66,26,65,24,64,22],[63,28,58,29,59,35],
               [55,31,52,36,55,39],[56,41,58,41,59,41],[58,44,57,48,54,51]],
              [0x626187,0x24294D,shadow,0x252648],rim:small ? 1.6:0)
        if !small {
            shape([[32,36],[28,30,35,20,40,17],[43,14,45,13,48,13],
                   [53,8,61,8,64,11],[69,10,73,14,75,19],[71,13,66,12,63,13],
                   [56,11,51,20,46,24],[41,27,34,25,32,36]],[0xFFBE79,0x3F446C,navy])
            shape([[36,39],[32,30,50,30,56,18],[54,28,40,32,36,39]],[0x4E5279,navy])
            shape([[39,43],[39,35,55,36,59,23],[59,36,42,36,39,43]],[0x3F436C,shadow])
            shape([[32,31],[32,24,35,19,40,17],[42,14,45,13,48,13],[53,8,60,8,64,11],
                   [58,10,54,10,49,14],[44,14,42,17,40,18],[34,22,33,27,32,31]],[0xFFC380,0xFFEABE,0xFF8D49])
        }
        g.restoreGState()
        // Shoulders and relaxed folds at the back of the hood.
        shape([[16,97],[18,75,29,61,43,57],[55,51,80,52,89,68],
               [99,84,96,106,95,113],[40,107],[16,97]],
              [light,middle,deep],rim:small ? 2:0.85)
        shape([[34,66],[46,55,70,55,83,64],[72,67,65,77,56,86],
               [46,95,37,99,25,106],[29,84,31,74,34,66]],[deep,deep,middle])
        shape([[32,57],[35,45,73,43,84,65],[69,57,58,80,45,78],
               [35,77,30,68,32,57]],[light,middle,deep],rim:small ? 1:0)
        shape([[32,57],[35,45,73,43,84,65],[68,54,56,63,45,64],
               [37,65,32,61,32,57]],[cream,light,middle],rim:0.55)
        if !small {
            shape([[16,96],[18,82,23,69,32,64],[24,72,20,86,16,96]],[cream,light])
            shape([[83,65],[73,69,78,90,80,101],[84,83,88,71,83,65]],[middle,deep])
        }
    }
    private func arm() {
        // One continuous elbow silhouette, with a light cuff and a single fingertip.
        shape([[132,66],[135,60,137,54,141,50],[150,53],
               [149,61,146,72,140,75],[131,69]],[0xFFFAE2,cream,0xEC9363],rim:small ? 1.4:0.6)
        shape([[120,77],[132,66],[137,62,144,67,143,73],
               [142,77,136,81,128,86]],[0xF7F8ED,0xADC6D4,0x637B9A])
        stroke(145,52,150,38.5,6.5,navy)
        if !small {stroke(142,53,139,47.5,3.6,navy)}
        disk(150,38.5,3.25,[0xFFFFEA,0xFFC782])
        disk(145,52,7.5,[0x3E496B,navy,shadow])
        disk(145,52,4,[0xFFF2AC,0xFF9B2E])
    }
    private func robot(pointing:Bool,gaze:CGPoint = .zero,blink:CGFloat=0) {
        if pointing {arm()}
        box(94,62,23,17,5,[navy,shadow])
        // Ceramic body, shoulder bearing and backpack.
        shape([[82,111],[82,95,84,79,95,73],[103,69,122,69,128,80],
               [134,90,133,102,130,110],[82,111]],[0xADB7C8,0xFFFCED,0xFFDFB6,0xDE8D66],rim:1)
        disk(123,82,8.3,[navy,shadow])
        disk(123,82,5.7,[0xFFFFFA,0xFFCD94])
        shape([[79,109],[78,96,81,82,93,80],[102,77,110,82,110,91],
               [110,114],[84,115,79,109]],[0x505C83,navy,shadow])
        box(89,87,13,3.7,1.85,[0xAAFFFF,0x46BAD8])
        // The back of the head follows the upward tilt of the visor.
        g.saveGState()
        g.translateBy(x:105+gaze.x*2.4,y:51+gaze.y*2.6)
        g.rotate(by:-0.34+gaze.y*0.21+gaze.x*0.07)
        g.setShadow(offset:.zero,blur:small ? 2:4,color:Brand.swatch(0x60243B).copy(alpha:0.28))
        box(-26,-18,52,36,13,[0xFFFFF4,0xFFF2DD,0xEBA481],rim:small ? 2.6:1.3)
        g.setShadow(offset:.zero,blur:0,color:nil)
        box(9,-11.8,17,23.6,6.8,[0x323853,shadow])
        let eye=max(2,10.6-8.6*blink)
        box(19+gaze.x*1.4,-1.2-eye/2+gaze.y*2,4.4,eye,min(2.2,eye/2),[0xBDFFFA,0x45C3DC])
        disk(-10,3.5,9,[0xCAD6D8,0x839BB6])
        disk(-10,3.5,6,[0x4B5880,navy])
        g.restoreGState()
    }
    private func leaf() {
        // The near edge sweeps across both figures, curling up towards the star.
        let gold=amber ? 0xFFBF50:light
        let shade=amber ? 0xE97734:middle
        shape([[10,96],[35,80,64,100,87,99],[114,98,119,86,141,80],
               [156,75,168,69,174,58],[176,105,132,127,88,127],
               [52,127,27,110,10,96]],[amber ? 0xFFDC7F:palette.selection,gold,shade],across:true,rim:small ? 2.5:1.35)
        shape([[10,96],[45,97,113,127,168,71],[151,106,122,123,84,124],
               [52,124,24,106,10,96]],[gold,shade,deep],across:true)
        if !small {
            shape([[104,105],[116,103,125,93,130,86],[127,95,119,100,104,105]],[cream,gold])
            shape([[136,95],[151,90,158,86],[151,91,136,95]],[cream,gold])
            shape([[54,104],[43,101,35,95],[41,102,54,104]],[0xFFFAED,gold])
        }
        shape([[1,98],[4,96,7,95,10,95],[45,95,112,125,168,71],[114,130,45,99,10,98],[7,98,4,98,1,98]],[0xFFFAD7,0xFFFFEC])
    }
    func duo(starLift:CGFloat=0) {
        star(lift:starLift)
        reader()
        robot(pointing:true)
        leaf()
    }
    func portrait(_ role:ReaderRole,gaze:CGPoint = .zero,blink:CGFloat=0,light:CGFloat=0) {
        let human=role == .reader
        let circle=CGPath(ellipseIn:CGRect(x:0,y:0,width:72,height:72),transform:nil)
        g.addPath(circle);g.clip()
        fill(circle,human ? [palette.marker,palette.link,palette.heading]:[palette.heading,navy,palette.link])
        if light>0 {
            glow(45+gaze.x*19,20+gaze.y*12,38,0xFFF1C7,min(0.50,light*0.42))
        }
        if human {
            g.translateBy(x:-19,y:-3)
            reader(gaze)
        } else {
            g.translateBy(x:-69,y:-19)
            robot(pointing:false,gaze:gaze,blink:blink)
        }
    }
}

struct LeafCompanions:View {
    let width:CGFloat
    var body:some View {
        let theme=Brand.theme
        Canvas {context,bounds in
            context.scaleBy(x:bounds.width/180,y:bounds.height/132)
            context.withCGContext{Companions(g:$0,palette:theme,small:width<62).duo()}
        }.frame(width:width,height:width*132/180).accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct RoleMark:View {
    let role:ReaderRole
    let size:CGFloat
    init(_ role:ReaderRole,size:CGFloat=30){self.role=role;self.size=size}
    var body:some View {
        let theme=Brand.theme
        Canvas {context,bounds in
            context.scaleBy(x:bounds.width/72,y:bounds.height/72)
            context.withCGContext{Companions(g:$0,palette:theme,small:false).portrait(role)}
        }.frame(width:size,height:size).overlay(Circle().strokeBorder(night.opacity(0.10),lineWidth:0.7))
            .accessibilityHidden(true).allowsHitTesting(false)
    }
}
