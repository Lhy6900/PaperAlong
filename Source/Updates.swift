import SwiftUI
import AppKit

private final class UpdateProgress:NSObject,URLSessionDownloadDelegate {
    let tick:(Double)->Void
    let total:Int64
    init(_ total:Int64,_ tick:@escaping(Double)->Void){self.total=total;self.tick=tick}
    func urlSession(_ session:URLSession,downloadTask:URLSessionDownloadTask,didFinishDownloadingTo location:URL){}
    func urlSession(_ session:URLSession,downloadTask:URLSessionDownloadTask,didWriteData n:Int64,totalBytesWritten bytes:Int64,totalBytesExpectedToWrite:Int64){
        if bytes>total {downloadTask.cancel();return}
        tick(Double(bytes)/Double(total))
    }
}

@MainActor final class UpdateCenter:NSObject,ObservableObject,NSWindowDelegate {
    @Published private(set) var status=""
    @Published private(set) var release:PublishedRelease?
    @Published private(set) var progress:Double?
    @Published private(set) var checking=false
    private var window:NSWindow?
    private var task:Task<Void,Never>?
    private weak var store:Store?
    private var generation=0
    func show(_ store:Store){
        self.store=store
        if window==nil {
            let w=NSWindow(contentViewController:NSHostingController(rootView:UpdatePanel(center:self)))
            w.styleMask=[.titled,.closable];w.title="检查更新";w.isReleasedWhenClosed=false;w.delegate=self
            w.center();window=w
        }
        window?.makeKeyAndOrderFront(nil)
        if !checking {start(nil)}
    }
    func windowWillClose(_ notification:Notification){stop()}
    func stop(){
        generation+=1;task?.cancel();task=nil;progress=nil;checking=false
        status="已取消，当前版本保持不变。"
    }
    func start(_ target:PublishedRelease?){
        guard !checking else{return}
        checking=true;generation+=1
        let serial=generation
        release=target
        status=target==nil ? "正在检查 GitHub 正式版本…":"正在下载更新…"
        task=Task {
            defer {if serial==generation {progress=nil;checking=false}}
            do {
                if let target {try await install(target,serial:serial);return}
                let next=try await PublishedRelease.latest(current:ReleasePackage.current)
                try Task.checkCancellation()
                guard !next.draft,!next.prerelease else{throw UpdateFailure("未找到正式版本。")}
                guard try PublishedRelease.newer(next.version,than:ReleasePackage.current) else{
                    status="当前已是最新版本。";return
                }
                release=next
                if !ReleasePackage.installed {
                    status="发现新版本 \(next.version)。仅安装在「应用程序」中的正式版可原位更新。"
                } else {
                    _=try next.download()
                    status="有新版本 \(next.version) 可用。更新后会重新打开伴读。"
                }
            } catch {
                if serial==generation {status=error.localizedDescription}
            }
        }
    }
    private static func requireSuccess(_ response:URLResponse)throws{
        guard let result=response as? HTTPURLResponse,result.statusCode==200,result.url?.scheme=="https" else{
            throw UpdateFailure("未能从 GitHub 获取更新，请稍后重试。")
        }
    }
    private func install(_ target:PublishedRelease,serial:Int) async throws{
        guard ReleasePackage.installed,try PublishedRelease.newer(target.version,than:ReleasePackage.current) else{return}
        let (url,total)=try target.download()
        let id=UUID(),base=ReleasePackage.work(id)
        try FileManager.default.createDirectory(at:base,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        var handedOff=false
        defer {if !handedOff {try? FileManager.default.removeItem(at:base)}}
        let (signature,response)=try await URLSession.shared.data(from:url.appendingPathExtension("sig"))
        try Self.requireSuccess(response)
        guard signature.count==64 else{throw UpdateFailure("更新签名不完整。")}
        try signature.write(to:base.appendingPathComponent("signature"))
        progress=0
        let delegate=UpdateProgress(total){[weak self] ratio in
            Task { @MainActor in
                guard let self,serial==self.generation,let last=self.progress,ratio-last>0.005 else{return}
                self.progress=ratio
            }
        }
        let (tmp,res)=try await URLSession.shared.download(from:url,delegate:delegate)
        try Self.requireSuccess(res)
        guard try tmp.resourceValues(forKeys:[.fileSizeKey]).fileSize==Int(total) else{throw UpdateFailure("更新包下载不完整。")}
        let image=base.appendingPathComponent("update.dmg")
        try FileManager.default.moveItem(at:tmp,to:image)
        try Task.checkCancellation()
        status="正在验证更新包签名…";progress=nil
        try await Task.detached{try ReleasePackage.verify(image,signature:signature)}.value
        try Task.checkCancellation()
        guard let store else{return}
        while Job.inFlight>0 || !store.busy.isEmpty || store.readings.values.contains(where:{$0.running}) ||
                store.chats.values.contains(where:{$0.job != nil || $0.saving}) || NSApp.modalWindow != nil {
            status="下载完成，等待当前任务结束后重新打开伴读…"
            try await Task.sleep(nanoseconds:500_000_000)
        }
        try Task.checkCancellation()
        _=try ReleasePackage.launch(Bundle.main.bundleURL,["--commit-update",id.uuidString,target.version,String(getpid())])
        handedOff=true
        NSApp.terminate(nil)
    }
    static func acknowledge(_ store:Store){
        let args=CommandLine.arguments
        guard args.count==3,let id=UUID(uuidString:args[2]) else{return}
        let work=ReleasePackage.work(id)
        if args[1]=="--updated" {
            try? Data().write(to:work.appendingPathComponent("ready"),options:.withoutOverwriting)
            store.toast("已更新到伴读 "+ReleasePackage.current)
        } else if args[1]=="--update-failed" {
            store.error=(try? String(contentsOf:work.appendingPathComponent("reason"),encoding:.utf8)) ?? "更新未完成。"
        }
    }
}

private struct UpdatePanel:View {
    @ObservedObject var center:UpdateCenter
    var body:some View {
        VStack(alignment:.leading,spacing:15) {
            HStack(spacing:12){
                LeafCompanions(width:62)
                VStack(alignment:.leading,spacing:5){
                    Text("伴读 · PaperAlong").font(.headline)
                    Text("当前版本 "+ReleasePackage.current+(Bundle.main.bundleIdentifier==ReleasePackage.bundleID ? "":" · 预览")).foregroundStyle(muted)
                }
            }
            Text(center.status).fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.updatesFrequently)
            if let value=center.progress {ProgressView(value:value).tint(accent)}
            if let release=center.release,let notes=release.body,!notes.isEmpty {
                ScrollView{Text(notes).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)}.frame(height:135)
            }
            HStack {
                if let r=center.release,let url=URL(string:"https://github.com/\(PublishedRelease.repository)/releases/tag/\(r.tag_name)"){
                    Link("查看发布页",destination:url)
                }
                Spacer()
                if center.checking {
                    if center.progress==nil {ProgressView().controlSize(.small)}
                    Button("取消"){center.stop()}.keyboardShortcut(.cancelAction)
                } else if let r=center.release,ReleasePackage.installed,(try? r.download()) != nil {
                    Button("立即更新"){center.start(r)}.buttonStyle(PrimaryAction())
                } else {Button("重新检查"){center.start(nil)}}
            }
        }.padding(22).frame(width:392).background(card).foregroundStyle(ink).tint(accent)
    }
}
