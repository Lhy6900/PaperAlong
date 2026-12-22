import SwiftUI
import WebKit

/// Only bundled files run. Paper text is passed as data and inserted into text nodes.
private final class ArticleWebView:WKWebView {
    override func scrollWheel(with event:NSEvent){
        if abs(event.scrollingDeltaY)>=abs(event.scrollingDeltaX),let enclosingScrollView {
            enclosingScrollView.scrollWheel(with:event)
        } else {super.scrollWheel(with:event)}
    }
}
private struct ArticleContent:Equatable {
    let parts:[Insight.Part]
    let font:CGFloat
    let mode,label:String
    let refs:[[String:String]]
    let compact:Bool
    var json:String {
        let data:[String:Any]=["parts":parts.map{["title":$0.title,"text":$0.text]},
            "font":font,"mode":mode,"label":label,"compact":compact,
            "refs":refs]
        guard let bytes=try? JSONSerialization.data(withJSONObject:data,options:[]) else{return "{}"}
        return String(decoding:bytes,as:UTF8.self)
    }
}

private struct LocalArticle:NSViewRepresentable {
    static let dataStore=WKWebsiteDataStore.nonPersistent()
    let palette:Palette
    let content:ArticleContent
    let source:Book?
    let visuals:[Visual]
    @Binding var height:CGFloat
    @Binding var failed:Bool
    let onReference:(String)->Void
    final class Bridge:NSObject,WKNavigationDelegate,WKScriptMessageHandler,WKScriptMessageHandlerWithReply {
        var owner:LocalArticle
        var loaded=false
        var last:ArticleContent?
        var lastPalette:String?
        init(_ owner:LocalArticle){self.owner=owner}
        func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){loaded=true;update(webView)}
        func webViewWebContentProcessDidTerminate(_ webView:WKWebView){owner.failed=true}
        func webView(_ webView:WKWebView,didFail navigation:WKNavigation!,withError error:Error){owner.failed=true}
        func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){owner.failed=true}
        func update(_ web:WKWebView){
            guard loaded else{return}
            // Change CSS in place without re-typesetting or losing a text selection.
            if lastPalette != owner.palette.id {
                lastPalette=owner.palette.id
                web.callAsyncJavaScript("""
                    for (const [name, value] of Object.entries(colors))
                        document.documentElement.style.setProperty('--'+name,value)
                    """,arguments:["colors":owner.palette.article],in:nil,in:.page,completionHandler:nil)
            }
            guard last != owner.content else{return}
            last=owner.content
            web.evaluateJavaScript("present("+owner.content.json+")"){[weak self] _,error in
                if error != nil {self?.owner.failed=true}
            }
        }
        func userContentController(_ u:WKUserContentController,didReceive msg:WKScriptMessage,
                replyHandler:@escaping (Any?,String?)->Void){
            guard msg.frameInfo.isMainFrame,owner.content.mode=="guide",let book=owner.source,
                  let id=msg.body as? String,let item=owner.visuals.first(where:{$0.id==id}) else{
                replyHandler(nil,"无对应插图");return
            }
            Task { @MainActor in
                let data=await GuideFigures.shared.image(book:book,item:item)
                replyHandler(data,nil)
            }
        }
        func userContentController(_ u:WKUserContentController,didReceive msg:WKScriptMessage){
            guard msg.frameInfo.isMainFrame else{return}
            if msg.name=="size",let n=msg.body as? NSNumber,n.doubleValue>0 {
                let h=CGFloat(n.doubleValue)
                if abs(owner.height-h)>0.5 {owner.height=h}
            } else if msg.name=="jump",let id=msg.body as? String {owner.onReference(id)}
        }
    }
    func makeCoordinator()->Bridge{Bridge(self)}
    func makeNSView(context:Context)->WKWebView {
        let config=WKWebViewConfiguration()
        config.websiteDataStore = Self.dataStore
        config.userContentController.add(context.coordinator,name:"size")
        config.userContentController.add(context.coordinator,name:"jump")
        if source != nil {config.userContentController.addScriptMessageHandler(context.coordinator,contentWorld:.page,name:"figure")}
        let web=ArticleWebView(frame:.zero,configuration:config)
        web.navigationDelegate=context.coordinator
        web.setValue(false,forKey:"drawsBackground")
        let dir=resources.appendingPathComponent("Math")
        web.loadFileURL(dir.appendingPathComponent("index.html"),allowingReadAccessTo:dir)
        return web
    }
    func updateNSView(_ web:WKWebView,context:Context){
        context.coordinator.owner=self
        context.coordinator.update(web)
    }
    static func dismantleNSView(_ web:WKWebView,coordinator:Bridge){
        web.configuration.userContentController.removeAllScriptMessageHandlers()
        web.navigationDelegate=nil;web.stopLoading()
    }
}

struct Typeset:View {
    var parts:[Insight.Part]
    var font:CGFloat
    var mode:String
    var label=""
    var refs=[Visual]()
    var compact=false
    var source:Book?=nil
    var onReference:(String)->Void={_ in}
    @State private var height:CGFloat=0
    @State private var failed=false
    @State private var visible=false
    private var raw:String {parts.map{$0.text}.joined(separator:"\n\n")}
    var body:some View {
        if failed {
            Text(raw).font(.system(size:font)).lineSpacing(5).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
        } else {
            Color.clear.frame(maxWidth:.infinity).frame(height:height>0 ? height:font*2)
                .overlay{
                    if visible {LocalArticle(palette:Brand.theme,content:ArticleContent(parts:parts,font:font,mode:mode,label:label,
                        refs:refs.map{["label":$0.label,"id":$0.id,"page":String($0.page),"kind":$0.kind]},compact:compact),source:source,visuals:refs,height:$height,failed:$failed,onReference:onReference)}
                    if height==0 {ProgressView().controlSize(.small)}
                }.onAppear{visible=true}.onDisappear{visible=false}
        }
    }
}
struct FormulaText:View {
    let content:String
    let size:CGFloat
    var inline=false
    static func needsTypesetting(_ s:String)->Bool {
        if s.contains("|"),s.contains("--"),s.contains("\n") {return true}
        return needsMath(s)
    }
    static func needsMath(_ s:String)->Bool {
        s.contains("\\(") || s.contains("\\[") || s.contains("\\begin{") ||
            (s.firstIndex(of:"$") != s.lastIndex(of:"$"))
    }
    var body:some View {
        if Self.needsTypesetting(content){
            Typeset(parts:[.init(title:"",text:content)],font:size,mode:inline ? "inline":"chat")
        } else {
            Text(content).font(.system(size:size)).lineSpacing(size*0.34).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
        }
    }
}
