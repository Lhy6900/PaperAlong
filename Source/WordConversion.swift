import AppKit

// Runs in an isolated, cancellable child. AppKit's document importer can block
// its main thread on large Word documents. No other office app is launched.
enum WordConversion {
    static func run() -> Never {
        let args=CommandLine.arguments
        guard args.count==4 || args.count==5 else {exit(2)}
        do {
            try convert(URL(fileURLWithPath:args[2]),to:URL(fileURLWithPath:args[3]),manifest:args.count==5 ? URL(fileURLWithPath:args[4]):nil)
            exit(0)
        } catch {exit(1)}
    }

    private static func convert(_ source:URL,to output:URL,manifest:URL?) throws {
        let type:NSAttributedString.DocumentType = source.pathExtension.lowercased()=="docx" ? .officeOpenXML:.docFormat
        var attributes:NSDictionary?
        let text=try NSMutableAttributedString(url:source,options:[.documentType:type],documentAttributes:&attributes)
        guard !text.string.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {throw CocoaError(.fileReadCorruptFile)}
        var page=CGRect(x:0,y:0,width:595,height:842)
        if let size=(attributes?[NSAttributedString.DocumentAttributeKey.paperSize] as? NSValue)?.sizeValue,
           (200...2600).contains(size.width),(200...2600).contains(size.height) {
            page.size=size
        }
        let body=page.insetBy(dx:44,dy:48)
        if let manifest {
            struct Picture:Decodable {let token:String;let width:CGFloat}
            let images=try JSONDecoder().decode([Picture].self,from:Data(contentsOf:manifest))
            for entry in images {
                let range=(text.string as NSString).range(of:entry.token)
                guard range.location != NSNotFound else{continue}
                let url=manifest.deletingLastPathComponent().appendingPathComponent(entry.token)
                guard entry.token.allSatisfy({$0.isLetter || $0.isNumber}),
                      let image=NSImage(contentsOf:url),image.size.width>0,image.size.height>0 else{
                    text.replaceCharacters(in:range,with:"[请在 Word 原件中查看此图]")
                    continue
                }
                let width=entry.width>0 ? entry.width:image.size.width
                let scale=min(width/image.size.width,body.width/image.size.width,(body.height-16)/image.size.height)
                image.size=NSSize(width:image.size.width*scale,height:image.size.height*scale)
                let attachment=NSTextAttachment()
                attachment.attachmentCell=NSTextAttachmentCell(imageCell:image)
                text.replaceCharacters(in:range,with:NSAttributedString(attachment:attachment))
            }
        }
        let storage=NSTextStorage(attributedString:text)
        let layout=NSLayoutManager()
        storage.addLayoutManager(layout)
        guard let pdf=CGContext(output as CFURL,mediaBox:&page,nil) else {throw CocoaError(.fileWriteUnknown)}
        defer {pdf.closePDF()}
        var end=0
        while end<layout.numberOfGlyphs {
            let box=NSTextContainer(size:body.size)
            box.lineFragmentPadding=0
            layout.addTextContainer(box)
            let range=layout.glyphRange(for:box)
            guard NSMaxRange(range)>end else {throw CocoaError(.fileReadCorruptFile)}
            end=NSMaxRange(range)
            pdf.beginPDFPage(nil)
            pdf.saveGState()
            pdf.translateBy(x:body.minX,y:page.height-body.minY)
            pdf.scaleBy(x:1,y:-1)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current=NSGraphicsContext(cgContext:pdf,flipped:true)
            layout.drawBackground(forGlyphRange:range,at:.zero)
            layout.drawGlyphs(forGlyphRange:range,at:.zero)
            NSGraphicsContext.restoreGraphicsState()
            pdf.restoreGState()
            pdf.endPDFPage()
        }
    }
}
