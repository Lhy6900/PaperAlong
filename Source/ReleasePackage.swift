import Foundation
import CryptoKit

struct UpdateFailure:LocalizedError {
    let message:String
    init(_ message:String){self.message=message}
    var errorDescription:String? {message}
}

struct PublishedRelease:Decodable {
    struct Asset:Decodable {let name:String;let size:Int64}
    let tag_name:String, body:String?, prerelease:Bool, draft:Bool, assets:[Asset]
    static let repository="Zian-0427/PaperAlong"
    static let api=URL(string:"https://api.github.com/repos/\(repository)/releases/latest")!
    var version:String {tag_name.hasPrefix("v") ? String(tag_name.dropFirst()):tag_name}
    static func components(_ text:String)->[Int]? {
        let fields=text.split(separator:".",omittingEmptySubsequences:false)
        guard (2...3).contains(fields.count),fields.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy{(48...57).contains($0)} }) else{return nil}
        let nums=fields.compactMap{Int($0)}
        guard nums.count==fields.count else{return nil}
        return nums.count==2 ? nums+[0]:nums
    }
    static func newer(_ candidate:String,than current:String)throws->Bool {
        guard let a=components(candidate),let b=components(current) else{throw UpdateFailure("版本号格式不正确。")}
        return b.lexicographicallyPrecedes(a)
    }
    static func latest(current:String) async throws->Self {
        var request=URLRequest(url:api,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:12)
        request.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
        request.setValue("PaperAlong/"+current,forHTTPHeaderField:"User-Agent")
        let (data,response)=try await URLSession.shared.data(for:request)
        let status=(response as? HTTPURLResponse)?.statusCode
        if status==200 {return try JSONDecoder().decode(Self.self,from:data)}
        guard status==403 || status==429 else{throw UpdateFailure("未能获取正式版本，请稍后再试。")}
        // Public users on a shared network can exhaust the anonymous API quota.
        // GitHub also redirects the public latest-release page to the stable tag.
        let page=URL(string:"https://github.com/\(repository)/releases/latest")!
        let (html,result)=try await URLSession.shared.data(for:URLRequest(url:page,timeoutInterval:12))
        let prefix="/\(repository)/releases/tag/"
        guard (result as? HTTPURLResponse)?.statusCode==200,let url=result.url,
              url.scheme=="https",url.host=="github.com",url.path.hasPrefix(prefix) else{
            throw UpdateFailure("GitHub 暂时限制了更新检查，请稍后重试。")
        }
        let tag=String(url.path.dropFirst(prefix.count))
        let version=tag.hasPrefix("v") ? String(tag.dropFirst()):tag
        var notes:String?
        let text=String(decoding:html.prefix(1_000_000),as:UTF8.self)
        if let start=text.range(of:"data-test-selector=\"body-content\""),
           let end=text[start.upperBound...].range(of:"</div>"),
           let body=text[start.upperBound..<end.lowerBound].firstIndex(of:">") {
            notes=String(text[text.index(after:body)..<end.lowerBound].prefix(12_000))
                .replacingOccurrences(of:"<[^>]*>",with:"",options:.regularExpression)
                .replacingOccurrences(of:"&amp;",with:"&").trimmingCharacters(in:.whitespacesAndNewlines)
        }
        var assets=[Asset]()
        if try newer(version,than:current) {
            for name in ["PaperAlong-\(version).dmg","PaperAlong-\(version).dmg.sig"] {
                let link=URL(string:"https://github.com/\(repository)/releases/download/\(tag)/\(name)")!
                var head=URLRequest(url:link,timeoutInterval:12);head.httpMethod="HEAD"
                let (_,res)=try await URLSession.shared.data(for:head)
                if (res as? HTTPURLResponse)?.statusCode==200 {assets.append(Asset(name:name,size:res.expectedContentLength))}
            }
        }
        return Self(tag_name:tag,body:notes,prerelease:false,draft:false,assets:assets)
    }
    func download()throws->(URL,Int64) {
        let name="PaperAlong-\(version).dmg"
        guard !draft,!prerelease,Self.components(version) != nil,
              let size=assets.first(where:{$0.name==name})?.size,(1...500_000_000).contains(size),
              assets.contains(where:{$0.name==name+".sig" && $0.size==64}),
              let url=URL(string:"https://github.com/\(Self.repository)/releases/download/\(tag_name)/\(name)") else{
            throw UpdateFailure("该版本尚未提供带签名的安装包，已保留当前版本。")
        }
        return (url,size)
    }
}

enum ReleasePackage {
    static let publicKey="46TBRlBBZp9RvEsyJ8UV7WKmshwrVrfOoigJpjeqlUw="
    static let bundleID="app.paperalong.reader"
    static let fm=FileManager.default
    static var current:String {Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""}
    static var installed:Bool {
        let app=Bundle.main.bundleURL.standardizedFileURL
        guard Bundle.main.bundleIdentifier==bundleID,app.lastPathComponent=="伴读.app" else{return false}
        let parent=app.deletingLastPathComponent()
        return ["/Applications",fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path].contains(parent.path)
            && app.resolvingSymlinksInPath().path==app.path && fm.isWritableFile(atPath:parent.path)
    }
    static func work(_ id:UUID)->URL {fm.temporaryDirectory.appendingPathComponent("PaperAlong-update-"+id.uuidString,isDirectory:true)}
    static func verify(_ image:URL,signature:Data)throws {
        let key=try Curve25519.Signing.PublicKey(rawRepresentation:Data(base64Encoded:publicKey)!)
        let bytes=try Data(contentsOf:image,options:.mappedIfSafe)
        guard key.isValidSignature(signature,for:bytes) else{throw UpdateFailure("更新包的签名无效或文件损坏，已取消更新。")}
    }
    private static func command(_ executable:String,_ args:[String])throws{
        let p=Process()
        p.executableURL=URL(fileURLWithPath:executable);p.arguments=args
        p.standardInput=FileHandle.nullDevice;p.standardOutput=FileHandle.nullDevice;p.standardError=FileHandle.nullDevice
        try p.run();p.waitUntilExit()
        guard p.terminationStatus==0 else{throw UpdateFailure("无法打开或验证更新包。")}
    }
    static func validateApp(_ app:URL,version:String)throws{
        let file=app.appendingPathComponent("Contents/Info.plist")
        guard app.resolvingSymlinksInPath().standardizedFileURL.path==app.standardizedFileURL.path,
              let info=try PropertyListSerialization.propertyList(from:Data(contentsOf:file),format:nil) as? [String:Any],
              info["CFBundleIdentifier"] as? String==bundleID,
              info["CFBundleExecutable"] as? String=="Bandu",
              info["CFBundleShortVersionString"] as? String==version,
              fm.isExecutableFile(atPath:app.appendingPathComponent("Contents/MacOS/Bandu").path) else{
            throw UpdateFailure("安装包的应用标识或版本不匹配。")
        }
        try command("/usr/bin/codesign",["--verify","--deep","--strict",app.path])
    }
    static func unpack(_ work:URL,version:String,to candidate:URL)throws{
        let image=work.appendingPathComponent("update.dmg")
        try verify(image,signature:Data(contentsOf:work.appendingPathComponent("signature")))
        let mount=work.appendingPathComponent("volume",isDirectory:true)
        try fm.createDirectory(at:mount,withIntermediateDirectories:false)
        try command("/usr/bin/hdiutil",["attach","-readonly","-nobrowse","-noautoopen","-mountpoint",mount.path,image.path])
        defer {try? command("/usr/bin/hdiutil",["detach",mount.path])}
        let app=mount.appendingPathComponent("伴读.app")
        try validateApp(app,version:version)
        try fm.copyItem(at:app,to:candidate)
        try validateApp(candidate,version:version)
    }

    // Both bundles stay on the same volume. A failed swap leaves both untouched.
    static func replace(_ app:URL,with candidate:URL,start:(URL)throws->Bool)throws {
        func exchange()throws{
            guard renamex_np(app.path,candidate.path,UInt32(RENAME_SWAP))==0 else{
                throw UpdateFailure("无法替换应用。请检查应用程序文件夹的权限。")
            }
        }
        try exchange()
        guard (try? start(app))==true else{
            try exchange()
            throw UpdateFailure("新版启动失败，已恢复原版本。")
        }
    }
    static func launch(_ app:URL,_ args:[String])throws->Process{
        let p=Process()
        p.executableURL=app.appendingPathComponent("Contents/MacOS/Bandu");p.arguments=args
        p.currentDirectoryURL=URL(fileURLWithPath:"/")
        try p.run()
        return p
    }
    // The running copy starts a second instance of its own binary before quitting.
    // No caller can supply a destination path or shell command.
    static func install(_ args:[String])->Never {
        guard args.count==5,let id=UUID(uuidString:args[2]),let pid=Int32(args[4]),pid>1,
              installed,(try? PublishedRelease.newer(args[3],than:current))==true else{exit(2)}
        let base=work(id),app=Bundle.main.bundleURL
        let backup=app.deletingLastPathComponent().appendingPathComponent(".PaperAlong-"+id.uuidString+".app")
        let ready=base.appendingPathComponent("ready")
        for _ in 0..<300 where kill(pid,0)==0 {usleep(100_000)}
        guard kill(pid,0) != 0 else{exit(3)}
        do {
            try unpack(base,version:args[3],to:backup)
            try replace(app,with:backup){new in
                let child=try launch(new,["--updated",id.uuidString])
                for _ in 0..<300 {
                    if !child.isRunning {return false}
                    if fm.fileExists(atPath:ready.path) {return true}
                    usleep(100_000)
                }
                child.terminate()
                return false
            }
            try? fm.removeItem(at:backup)
        } catch {
            // Never delete a potential backup if the filesystem refused a rollback.
            try? error.localizedDescription.write(to:base.appendingPathComponent("reason"),atomically:true,encoding:.utf8)
            _=try? launch(app,["--update-failed",id.uuidString])
            exit(1)
        }
        try? fm.removeItem(at:base)
        exit(0)
    }
}
