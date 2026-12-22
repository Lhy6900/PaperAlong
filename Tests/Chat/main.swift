import AppKit
import SwiftUI
import CoreText
import PDFKit
import Combine

final class MemoryDefaults:UserDefaults {
    private var values=[String:Any]()
    override func set(_ value:Any?,forKey key:String){values[key]=value}
    override func set(_ value:Int,forKey key:String){values[key]=value}
    override func set(_ value:Bool,forKey key:String){values[key]=value}
    override func object(forKey key:String)->Any? {values[key]}
    override func bool(forKey key:String)->Bool {values[key] as? Bool ?? false}
    override func integer(forKey key:String)->Int {values[key] as? Int ?? 0}
    override func string(forKey key:String)->String? {values[key] as? String}
    override func stringArray(forKey key:String)->[String]? {values[key] as? [String]}
    override func dictionary(forKey key:String)->[String:Any]? {values[key] as? [String:Any]}
}
func now()->Double {ProcessInfo.processInfo.systemUptime}
let begin=now()
setbuf(stdout,nil)
let env=ProcessInfo.processInfo.environment
precondition(home.path.hasPrefix("/private/tmp/paperalong-stress-") && home.path==env["BANDU_HOME"]!)
precondition(resources.path==home.deletingLastPathComponent().path)
precondition(FileManager.default.isExecutableFile(atPath:resources.appendingPathComponent("bandu").path))
let layout=Int(env["LAYOUT"]!)!
let paragraphs=14
let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
func write(_ object:Any,_ path:URL){
    let data=try! JSONSerialization.data(withJSONObject:object)
    try! data.write(to:path,options:.atomic)
}
import WebKit
final class Bench {
    static var current=0,transitions=[Int]()
    static var alive=NSHashTable<WKWebView>.weakObjects()
    static var forceNative=env["BENCH_NATIVE"]=="1"
    static var created=0,removed=0,loaded=0,resizes=0,maxAlive=0
    static func create(_ web:WKWebView) {
        alive.add(web);created+=1;maxAlive=max(maxAlive,alive.allObjects.count)
    }
}
let blockCount=Int(env["BENCH_COUNT"]!)!
let latest=env["BENCH_LATEST"]=="1"
let ticks=env["BENCH_TICKS"]=="1"
let waitTime=Double(env["BENCH_WAIT"]!)!
let plain=env["BENCH_PLAIN"]=="1"
let ruler=String(repeating:String(Unicode.Scalar(96)!),count:3)
func answer(_ n:Int)->String {
   let prose="先看实验设计。作者想弄清楚两个不同条件下能观察到的差异，因此在原文中给出了对照。可以先把第一列当作参照，再沿着行的方向看余下的几个指标。"
   return (0..<blockCount).map{i in
       let text="## 第 \(n) 问 · 小节 \(i)\n\n**结论** \(prose)\n\n"+prose+"\n\n"+prose+"\n\n"+ruler+"python\nfor n in range(256):\n    print(sum(range(n)))\n"+ruler+"\n\n"
       if plain {return text+prose}
       return text+#"""
       左侧的 \(x + y\) 表示相加，右侧是归一化。公式中 \(x_i\) 与 \(y_i\) 是对应项。
       \[ f(x)=\frac{\sum_{i=1}^{N} x_i y_i}{\sqrt{1+\sum_i x_i^2}} \]

       | 项目 | 结果 | 备注 |
       | --- | --- | --- |
       | 合成测试 | 99 | 示例 |
       | 对照 | 10 | 示例 |
       """#
   }.joined(separator:"\n\n")
}
var timings=[String:[Double]]()
var phases=[String:Any]()
var phase="boot"
var errors=[String]()
func check(_ condition:Bool,_ why:String){if !condition {print("FAIL",why);errors.append(why)}}
func cpu()->Double {
    var m=rusage();getrusage(RUSAGE_SELF,&m)
    return Double(m.ru_utime.tv_sec+m.ru_stime.tv_sec)+Double(m.ru_utime.tv_usec+m.ru_stime.tv_usec)*0.000001
}
func rss()->Int {
    var m=mach_task_basic_info()
    var count=mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size/MemoryLayout<integer_t>.size)
    let result=withUnsafeMutablePointer(to:&m){ ptr in
        ptr.withMemoryRebound(to:integer_t.self,capacity:Int(count)){
            task_info(mach_task_self_,task_flavor_t(MACH_TASK_BASIC_INFO),$0,&count)
        }
    }
    return result==KERN_SUCCESS ? Int(m.resident_size)/1048576:0
}
let heartbeatURL=home.appendingPathComponent("heartbeat")
var sampleCPU=cpu(),sampleTime=now(),lastPulse=now(),lastBeat=0.0
var peakRSS=0
let pulse=Timer.scheduledTimer(withTimeInterval:0.010,repeats:true){_ in
    let current=now()
    let ms=(current-lastPulse)*1000
    timings[phase,default:[]].append(ms)
    if ms>350 {print("stall",phase,Int(ms))}
    if current-lastBeat>0.065 {
        try? Data(phase.utf8).write(to:heartbeatURL,options:.atomic)
        lastBeat=current;peakRSS=max(peakRSS,rss())
    }
    lastPulse=current
}
func stage(_ name:String){
    let duration=now()-sampleTime
    let values=timings[phase,default:[]].sorted()
    let data:[String:Any]=["elapsedMs":Int(duration*1000),"cpuPct":Int(100*(cpu()-sampleCPU)/max(0.001,duration)),"rssMB":rss(),
        "maxPulseMs":Int(values.last ?? 0),"p95PulseMs":values.isEmpty ? 0:Int(values[(values.count-1)*95/100]),
        "stalls":values.filter{$0>100}.count,"webCreated":Bench.created,"webRemoved":Bench.removed,"webLoaded":Bench.loaded,"webEvents":Bench.resizes,"webLive":Bench.alive.allObjects.count]
    phases[phase]=data
    print(phase,data,"QuestionAtTop",Bench.current,"changes",Bench.transitions);Bench.transitions=[]
    phase=name;sampleTime=now();sampleCPU=cpu()
}
let book=Book(id:"alpha",title:"Synthetic global discussion",path:home.appendingPathComponent("alpha.pdf").path,group:"",stamp:"",author:"Test",originalTitle:nil,addedAt:1,category:nil,paths:[],pages:84)
let store=Store()
store.book=book;store.active="v1"
store.books=[book]
let reader=ReadingAgent.shared
reader.path=resources.appendingPathComponent("bandu").path
func pump(_ seconds:Double){
    let end=now()+seconds
    repeat {
        autoreleasepool {
            if let view=store.chats.values.first?.window?.contentView {
                view.layoutSubtreeIfNeeded()
                view.displayIfNeeded()
            }
            RunLoop.main.run(until:Date().addingTimeInterval(0.007))
        }
    } while now()<end
}
func scrollView(_ parent:NSView)->NSScrollView? {
    if let v=parent as? NSScrollView,!(v.documentView is NSTextView){return v}
    for child in parent.subviews {if let v=scrollView(child){return v}}
    return nil
}
weak var observed:Chat?
let sample=answer(12)
try! sample.write(to:home.appendingPathComponent("expected.txt"),atomically:true,encoding:.utf8)
print("Build",layout==4 ? "1.0":"1.1","11 turns, characters each",sample.count,"native",Bench.forceNative,"plain",plain)
func runCase(){
    var thread=Conversation(version:"v1",versionLabel:"v1",anchor:"@paper",ids:[],page:0,claim:book.title,detail:"",original:"")
    thread.turns=(1...11).map {Turn(q:"第 \($0) 个问题，能否说明原文的表格和方法，并逐一解释公式中的变量？",a:answer($0),model:"local")}
    try! FileManager.default.createDirectory(at:book.chatURL,withIntermediateDirectories:true)
    try! JSONEncoder().encode(thread).write(to:book.chatURL.appendingPathComponent(thread.id+".json"))
    stage("open")
    store.askPaper()
    guard let chat=store.chats.values.first,let window=chat.window,let content=window.contentView else{check(false,"no chat window");return}
    observed=chat
    check(chat.thread.whole && chat.thread.turns.count==11,"wrong thread")
    pump(1.8)
    guard let scroll=scrollView(content) else {check(false,"no scroller");return}
    #if PAPER_ALONG_11
    func findScale(_ parent:NSView)->ScrubSurface.Track?{
        if let track=parent as? ScrubSurface.Track {return track}
        for child in parent.subviews {if let view=findScale(child) {return view}}
        return nil
    }
    #endif
    func target(_ index:Int) {
        if phase != "scroll" {print("Seek",index+1,"from",Bench.current,"y",Int(scroll.contentView.bounds.minY))}
        #if PAPER_ALONG_11
        if ticks,let track=findScale(content) {
            let scale=PageScale(pages:chat.thread.turns.count)
            func mouse(_ n:Int,_ kind:NSEvent.EventType)->NSEvent {
                let p=track.convert(CGPoint(x:15,y:track.bounds.height-3-scale.position(n)*(track.bounds.height-6)),to:nil)
                return NSEvent.mouseEvent(with:kind,location:p,modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
            }
            track.mouseDown(with:mouse(chat.thread.turns.count,.leftMouseDown))
            track.mouseDragged(with:mouse(index+1,.leftMouseDragged))
            track.mouseUp(with:mouse(index+1,.leftMouseUp))
            return
        }
        #endif
        chat.jumpID=thread.turns[index].id;chat.jumpToken+=1
    }
    func move(_ fraction:CGFloat) {
        NotificationCenter.default.post(name:NSScrollView.willStartLiveScrollNotification,object:scroll)
        let clip=scroll.contentView
        let y=max(0,(scroll.documentView?.bounds.height ?? 0)-clip.bounds.height)*fraction
        clip.scroll(to:NSPoint(x:0,y:y))
        scroll.reflectScrolledClipView(clip)
    }
    func verifyLayout(_ n:Int,_ label:String) {
        if Bench.forceNative {return}
        if plain {
            let end=now()+2.5
            var turns=[NSTextView]()
            var matches=false
            repeat {
                pump(0.09)
                turns=textViews(content).filter{$0.window===window && $0.convert($0.bounds,to:scroll).intersects(scroll.bounds)}
                matches=Bench.current==n && turns.contains{$0.string==answer(n) && $0.frame.height>200 && $0.frame.width>120 && !$0.isHiddenOrHasHiddenAncestor && $0.alphaValue>0}
            } while !matches && now()<end
            print("TextKit",label,n,"matched",matches,"visible",turns.map{String($0.string.prefix(22))+" "+String(describing:$0.frame)+" alpha="+String(describing:$0.alphaValue)})
            check(matches,"TextKit layout "+label)
            return
        }
        let end=now()+3.5
        var success=false
        var observed=[String]()
        while !success && now()<end {
            for web in Bench.alive.allObjects where web.window===window && web.bounds.height>200 && web.convert(web.bounds,to:scroll).intersects(scroll.bounds) {
                let js="""
                [document.querySelectorAll('.katex').length,document.querySelectorAll('pre').length,document.querySelectorAll('table').length,
                 document.querySelector('h1,h2')?.textContent || '',document.querySelector('#paper')?.getBoundingClientRect().height || 0]
                """
                web.evaluateJavaScript(js){value,error in
                    guard let v=value as? [Any],v.count==5 else{return}
                    observed.append(String(describing:v))
                    if (layout==4 || Bench.current==n),v[0] as? Int==4*blockCount && v[1] as? Int==blockCount && v[2] as? Int==blockCount,
                       let title=v[3] as? String,title.contains("第 "+String(n)+" 问"),
                       let h=v[4] as? Double,abs(h-web.bounds.height)<4 {
                        success=true
                    }
                }
            }
            pump(0.09)
        }
        print("layout",label,n,"success",success,"last",observed.last ?? "no visible WebView")
        check(success,"layout "+label)
    }
    if layout==5 {check(Bench.current==11,"reopening did not reach latest question: "+String(Bench.current))}
    print("scroll content px",Int(scroll.documentView?.bounds.height ?? 0))
    stage("scroll")
    for i in [0,3,10,1,5,9,2,7,4,0,9,10] {
        target(i);pump(0.09)
        for j in 0..<5 {move(CGFloat(i*5+j)/55);pump(0.012)}
    }
    stage("settle")
    target(4);pump(0.65);verifyLayout(5,"middle")
    target(10);pump(0.65);verifyLayout(11,"latest")
    stage("type")
    for i in 0..<42 {chat.draft+="问";if i%2==0 {pump(0.016)}}
    chat.draft="继续解释合成数据的对照。"
    chat.send();chat.send()
    check(chat.job != nil && chat.thread.turns.count==12,"duplicate send")
    stage("wait")
    pump(waitTime*0.6)
    stage("review")
    if latest {pump(waitTime*0.4)} else {for i in [7,2,9,2,6] {target(i);pump(waitTime*0.08)}}
    let before=scroll.contentView.bounds.minY
    stage("stream")
    let end=now()+15
    func textViews(_ v:NSView)->[NSTextView] {
        if let t=v as? NSTextView, !t.isEditable && t.string.count>120 {return [t]}
        if v is WKWebView {return []}
        return v.subviews.flatMap(textViews)
    }
    var seen=0,peakText=0,peakH=0
    while chat.job != nil && now()<end {
        pump(0.018)
        if latest,let t=textViews(content).first(where:{$0.window===window && !$0.visibleRect.isEmpty && $0.string.hasPrefix("## 第 12 问")}) {
            seen+=1
            peakText=max(peakText,t.string.count)
            peakH=max(peakH,Int(t.frame.height))
        }
    }
    if latest {print("Streaming TextKit passes",seen,"peakChars",peakText,"peakHeight",peakH)}
    pump(0.85)
    print("scroll y before / after",Int(before),Int(scroll.contentView.bounds.minY))
    check(chat.thread.turns.last?.a==sample && chat.error.isEmpty,"missing answer "+chat.error)
    if latest {verifyLayout(12,"finished")} else {verifyLayout(7,"review")}
    if layout==5 {check(Bench.current==(latest ? 12:7),"active turn mismatch "+String(Bench.current))}
    stage("resize")
    for n in [650.0,435.0,550.0] {window.setContentSize(NSSize(width:n,height:660));pump(0.20)}
    move(1);pump(0.45)
    stage("close")
    window.close()
}
autoreleasepool{runCase()}
pump(1.0)
pulse.invalidate()
stage("end")
let result:[String:Any]=["phases":phases,"errors":errors,"peakRSS":peakRSS,"openChats":store.chats.count,"retainedChat":observed != nil,"peakWeb":Bench.maxAlive,"webCreated":Bench.created,"webRemoved":Bench.removed,"webLoaded":Bench.loaded]
print("Result: peakRSS",peakRSS,"peakWeb",Bench.maxAlive,"webCreated",Bench.created,"webRemoved",Bench.removed,"webLoaded",Bench.loaded,"retainedChat",observed != nil,"openChats",store.chats.count,"errors",errors.count)
write(result,home.appendingPathComponent("result.json"))
exit(errors.isEmpty && store.chats.isEmpty ? 0:1)
