import Foundation
import CryptoKit

// swiftc -o /tmp/check-update Source/ReleasePackage.swift Tests/Updates.swift
@main enum UpdateTests {
    static func reject(_ action:()throws->Void){
        do {try action();fatalError("An invalid update was accepted")} catch {}
    }
    static func main()throws {
        let fm=FileManager.default
        let dir=ReleasePackage.work(UUID()).resolvingSymlinksInPath()
        try fm.createDirectory(at:dir,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:dir)}
        for (a,b,want) in [("1.10","1.9",true),("1.1","1.1.0",false),("1.0","1.1",false),("1.1.1","1.1",true)]{
            let result=try PublishedRelease.newer(a,than:b)
            precondition(result==want)
        }
        reject {_=try PublishedRelease.newer("1.2-beta",than:"1.1")}
        let assets=[PublishedRelease.Asset(name:"PaperAlong-1.2.dmg",size:61234567),PublishedRelease.Asset(name:"PaperAlong-1.2.dmg.sig",size:64)]
        let release=PublishedRelease(tag_name:"v1.2",body:"Release notes",prerelease:false,draft:false,assets:assets)
        let (url,_)=try release.download()
        precondition(url.absoluteString=="https://github.com/Zian-0427/PaperAlong/releases/download/v1.2/PaperAlong-1.2.dmg")
        reject {_=try PublishedRelease(tag_name:"v1.2",body:nil,prerelease:true,draft:false,assets:assets).download()}
        reject {_=try PublishedRelease(tag_name:"v1.2",body:nil,prerelease:false,draft:false,assets:[assets[0]]).download()}
        let a=dir.appendingPathComponent("old.app"),b=dir.appendingPathComponent("candidate.app")
        try Data("old".utf8).write(to:a)
        try Data("new".utf8).write(to:b)
        reject {try ReleasePackage.replace(a,with:b){_ in false}}
        var content=try String(contentsOf:a,encoding:.utf8)
        precondition(content=="old")
        reject {try ReleasePackage.replace(a,with:dir.appendingPathComponent("missing")){_ in true}}
        try ReleasePackage.replace(a,with:b){url in try String(contentsOf:url,encoding:.utf8)=="new"}
        content=try String(contentsOf:a,encoding:.utf8)
        precondition(content=="new")
        reject {try ReleasePackage.verify(a,signature:Data(repeating:0,count:64))}
        print("Pass: version checks, release and signature requirements, atomic replacement and rollback")
        if CommandLine.arguments.count==3 {
            let source=URL(fileURLWithPath:CommandLine.arguments[1]),version=CommandLine.arguments[2]
            let disk=dir.appendingPathComponent("update.dmg"),sig=try Data(contentsOf:source.appendingPathExtension("sig"))
            try sig.write(to:dir.appendingPathComponent("signature"))
            try fm.copyItem(at:source,to:disk)
            let installed=dir.appendingPathComponent("update.app")
            try ReleasePackage.unpack(dir,version:version,to:installed)
            reject {try ReleasePackage.validateApp(installed,version:"100.0")}
            let f=try FileHandle(forWritingTo:disk)
            try f.seekToEnd()
            try f.write(contentsOf:Data([1]))
            try f.close()
            reject {try ReleasePackage.verify(disk,signature:sig)}
            print("Pass: signed DMG unpack, codesign and identifier, expected version, modified DMG rejected")
        }
    }
}
