import SwiftUI
import UniformTypeIdentifiers

private let shortDate:DateFormatter = {
    let f=DateFormatter()
    f.dateFormat="yyyy-MM-dd"
    return f
}()
func stampForLibrary(_ date:Date)->String {shortDate.string(from:date)}

enum LibraryOrder:String,CaseIterable {
    case newest="加入时间 · 最新在前",oldest="加入时间 · 最早在前",az="名称 · A → Z",za="名称 · Z → A"
    func precedes(_ a:Book,_ b:Book)->Bool {
        if self == .newest || self == .oldest {
            if let x=a.addedDate,let y=b.addedDate,x != y {return self == .newest ? x>y:x<y}
            if (a.addedDate==nil) != (b.addedDate==nil) {return a.addedDate != nil}
        }
        let order=a.title.localizedStandardCompare(b.title)
        if order == .orderedSame {return a.id<b.id}
        return self == .za ? order == .orderedDescending:order == .orderedAscending
    }
}

struct RenamePaper:View {
    @ObservedObject var s:Store
    let book:Book
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused:Bool
    @State private var name:String
    init(s:Store,book:Book){
        self.s=s;self.book=book;_name=State(initialValue:book.title)
    }
    private var value:String {name.split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")}
    private func save(){
        guard !value.isEmpty,value != book.title,s.busy.isEmpty else{return}
        s.run(["rename",book.id,"--",value],status:"正在保存名称…"){_ in
            s.refresh()
            dismiss()
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            Label("重命名论文",systemImage:"pencil").font(.headline).foregroundStyle(accent)
            TextField("论文名称",text:$name).onSubmit{save()}
                .textFieldStyle(.roundedBorder).focused($focused)
            Text("仅更改论文库中的名称，原 PDF 文件和伴读记录保持不变。").foregroundStyle(muted).font(.callout)
            HStack {
                if let original=book.originalTitle {
                    Button("恢复原名"){name=original}.buttonStyle(.link).help(original)
                }
                Spacer()
                Button("取消"){dismiss()}.keyboardShortcut(.cancelAction)
                Button("保存"){save()}.keyboardShortcut(.defaultAction).buttonStyle(PrimaryAction())
                    .disabled(value.isEmpty || value==book.title)
            }
        }.padding(22).frame(width:450).background(paper).foregroundStyle(ink)
            .onAppear{focused=true}.disabled(!s.busy.isEmpty).interactiveDismissDisabled(!s.busy.isEmpty)
    }
}

// Personal annotations live outside the catalog and PDF tree. An index refresh,
// move, classification or new reading version cannot overwrite a reader's notes.
struct PaperMark:Codable,Equatable {
    var starred=false
    var comment=""
    var hasComment:Bool {!comment.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
}

final class PaperMarks:ObservableObject {
    static let shared=PaperMarks()
    private let folder:URL
    @Published private(set) var entries=[String:PaperMark]()
    init(folder:URL=home.appendingPathComponent("annotations",isDirectory:true)) {
        self.folder=folder
        let files=(try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? []
        for file in files where file.pathExtension=="json" {
            if let mark:PaperMark=decode(file) {entries[file.deletingPathExtension().lastPathComponent]=mark}
        }
    }
    subscript(id:String)->PaperMark {entries[id] ?? PaperMark()}
    func edit(_ id:String,change:(inout PaperMark)->Void) throws {
        guard id.count==16,id.allSatisfy({$0.isHexDigit}) else{throw CocoaError(.fileWriteInvalidFileName)}
        let file=folder.appendingPathComponent(id+".json")
        let fm=FileManager.default
        var mark=PaperMark()
        if fm.fileExists(atPath:file.path) {
            mark=try JSONDecoder().decode(PaperMark.self,from:Data(contentsOf:file))
        }
        change(&mark)
        if !mark.starred && mark.comment.isEmpty {
            if fm.fileExists(atPath:file.path){try fm.removeItem(at:file)}
            entries[id]=nil
        } else {
            try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try JSONEncoder().encode(mark).write(to:file,options:.atomic)
            entries[id]=mark
        }
    }
}

var starInk:Color {detailInk}
struct PaperStar:View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let book:Book
    let s:Store
    var showTitle=false
    @ObservedObject private var marks=PaperMarks.shared
    var body:some View {
        let active=marks[book.id].starred
        let label=active ? "取消收藏":"收藏论文"
        Button {
            do {try marks.edit(book.id){$0.starred.toggle()}}
            catch {s.error="未能保存收藏。"+error.localizedDescription}
        }label:{
            HStack(spacing:5){
                Image(systemName:active ? "star.fill":"star")
                    .foregroundStyle(active ? starInk:showTitle ? ink:muted)
                    .symbolEffect(.bounce,options:.speed(1.4),value:active && !reduced)
                if showTitle {Text(active ? "已收藏":"收藏").foregroundStyle(active ? starInk:ink)}
            }.font(.system(size:13,weight:.medium))
                .frame(width:showTitle ? 73:25,height:showTitle ? 32:28)
                .background(active && showTitle ? selectedTint:Color.clear)
                .contentShape(Rectangle())
        }.buttonStyle(TouchStyle()).help(label+" · 在论文库的「我的收藏」中查看").accessibilityLabel(label)
    }
}

struct PaperActions:View {
    let book:Book
    let s:Store
    var compact=false
    @ObservedObject private var marks=PaperMarks.shared
    @State private var editing=false
    var body:some View {
        let mark=marks[book.id]
        HStack(spacing:0) {
            PaperStar(book:book,s:s,showTitle:!compact).padding(.horizontal,compact ? 5:0)
            ToolbarRule()
            Button{editing=true}label:{
                HStack(spacing:5){
                    Image(systemName:mark.hasComment ? "note.text":"square.and.pencil")
                    if !compact {Text(mark.hasComment ? "有备注":"备注")}
                }.font(.system(size:13,weight:.medium)).foregroundStyle(mark.hasComment ? accent:ink)
                    .frame(width:compact ? 35:73,height:32)
                    .background(mark.hasComment ? accent.opacity(0.09):Color.clear)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .help(mark.hasComment ? String(mark.comment.prefix(180)):"为当前论文写备注，自动保存到本机")
                .accessibilityLabel(mark.hasComment ? "查看或编辑论文备注":"添加论文备注")
                .popover(isPresented:$editing,arrowEdge:.bottom){PaperComment(book:book)}
        }.background(card.opacity(0.8)).clipShape(Capsule())
            .overlay(Capsule().strokeBorder(ink.opacity(0.10)).allowsHitTesting(false))
            .fixedSize()
    }
}

struct PaperComment:View {
    let book:Book
    @Environment(\.dismiss) private var dismiss
    @State private var text:String
    @State private var failure=""
    @FocusState private var focused:Bool
    init(book:Book){
        self.book=book
        _text=State(initialValue:PaperMarks.shared[book.id].comment)
    }
    private func save(_ value:String){
        text=value
        do {try PaperMarks.shared.edit(book.id){$0.comment=value};failure=""}
        catch {failure="未保存。"+error.localizedDescription}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            Label("论文备注",systemImage:"note.text").font(.headline).foregroundStyle(accent)
            Text(book.title).font(.system(size:14,weight:.medium)).lineLimit(2).help(book.title)
            TextEditor(text:Binding(get:{text},set:save)).focused($focused)
                .font(.system(size:14)).lineSpacing(4).scrollContentBackground(.hidden)
                .accessibilityLabel("写下这篇论文的备注")
                .overlay(alignment:.topLeading){
                    if text.isEmpty {
                        Text("记下想法、疑问，或下次要回看的内容…")
                            .font(.system(size:14)).foregroundStyle(muted).padding(.horizontal,5)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .padding(8).frame(height:155).background(card,in:RoundedRectangle(cornerRadius:9))
                .overlay(RoundedRectangle(cornerRadius:9).stroke(accent.opacity(0.24)))
            HStack{
                if failure.isEmpty {
                    Label("自动保存到本机",systemImage:"checkmark.circle").foregroundStyle(muted)
                } else {
                    Text(failure).foregroundStyle(.red).lineLimit(2).help(failure)
                    Button("重试"){save(text)}
                }
                Spacer()
                Button("完成"){dismiss()}.keyboardShortcut(.return,modifiers:.command)
                    .buttonStyle(PrimaryAction()).disabled(!failure.isEmpty)
            }.font(.callout)
        }.padding(20).frame(width:425).foregroundStyle(ink).background(paper)
            .interactiveDismissDisabled(!failure.isEmpty).onAppear{focused=true}
    }
}

enum PaperInput {
    static let extensions=["pdf","doc","docx"]
    static let types=extensions.compactMap{UTType(filenameExtension:$0)}
    static func accepts(_ url:URL)->Bool {extensions.contains(url.pathExtension.lowercased())}
}

// Providers can revoke a temporary attachment as soon as their callback returns.
final class DropStaging {
    let folder:URL
    init() throws {
        folder=FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("PaperAlong-"+UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
    }
    deinit {try? FileManager.default.removeItem(at:folder)}
    func contains(_ url:URL)->Bool {url.resolvingSymlinksInPath().path.hasPrefix(folder.path+"/")}
    func destination(_ name:String?,ext:String)throws->URL {
        let dir=folder.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
        let raw=((name ?? "") as NSString).lastPathComponent
        let base=String((raw as NSString).deletingPathExtension.prefix(60)).trimmingCharacters(in:CharacterSet(charactersIn:". "))
        return dir.appendingPathComponent(base.isEmpty ? "附件":base).appendingPathExtension(ext)
    }
    func load(_ provider:NSItemProvider,reply:@escaping (URL?)->Void){
        func attachment(){
            guard let type=PaperInput.types.first(where:{provider.hasItemConformingToTypeIdentifier($0.identifier)}),
                  let ext=type.preferredFilenameExtension else{reply(nil);return}
            provider.loadFileRepresentation(forTypeIdentifier:type.identifier){url,_ in
                do {
                    let file=try self.destination(provider.suggestedName ?? url?.lastPathComponent,ext:ext)
                    if let url,let _=try? FileManager.default.copyItem(at:url,to:file){reply(file);return}
                    provider.loadDataRepresentation(forTypeIdentifier:type.identifier){data,_ in
                        guard let data,!data.isEmpty,(try? data.write(to:file,options:.atomic)) != nil else{reply(nil);return}
                        reply(file)
                    }
                } catch {reply(nil)}
            }
        }
        guard provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else{attachment();return}
        provider.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier){data,_ in
            if let data,let url=URL(dataRepresentation:data,relativeTo:nil),!Store.droppedPaths([url]).isEmpty {
                reply(url)
            } else {attachment()}
        }
    }
}

struct LibraryDrop:DropDelegate {
    let s:Store
    @Binding var hovering:Bool
    static let types=[UTType.fileURL.identifier]+PaperInput.types.map{$0.identifier}+NSFilePromiseReceiver.readableDraggedTypes
    func validateDrop(info:DropInfo)->Bool {info.hasItemsConforming(to:Self.types)}
    func dropEntered(info:DropInfo){hovering=true}
    func dropExited(info:DropInfo){hovering=false}
    func dropUpdated(info:DropInfo)->DropProposal? {DropProposal(operation:.copy)}
    func performDrop(info:DropInfo)->Bool {
        hovering=false
        let stage:DropStaging
        do {stage=try DropStaging()} catch {s.error=error.localizedDescription;return false}
        let board=NSPasteboard(name:.drag)
        if !info.hasItemsConforming(to:[UTType.fileURL]),
           let promises=board.readObjects(forClasses:[NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],!promises.isEmpty {
            for item in promises {
                item.receivePromisedFiles(atDestination:stage.folder,options:[:],operationQueue:.main){url,error in
                    if let error {s.error=error.localizedDescription;return}
                    guard stage.contains(url),PaperInput.accepts(url),
                          (try? url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile)==true else {
                        s.error="请拖入 PDF 或 Word 附件。";return
                    }
                    s.acceptDrop([url],staging:stage)
                }
            }
            return true
        }
        let providers=info.itemProviders(for:[UTType.fileURL]+PaperInput.types)
        guard !providers.isEmpty else{return false}
        s.acceptProviders(providers,staging:stage)
        return true
    }
}
extension Store {
    func acceptProviders(_ providers:[NSItemProvider],staging:DropStaging){
        let group=DispatchGroup()
        var urls=Array<URL?>(repeating:nil,count:providers.count)
        for (i,provider) in providers.enumerated() {
            group.enter()
            staging.load(provider){url in
                DispatchQueue.main.async {
                    urls[i]=url
                    group.leave()
                }
            }
        }
        group.notify(queue:.main){
            let valid=urls.compactMap{$0}
            self.acceptDrop(valid,staging:staging)
            if !valid.isEmpty && valid.count<urls.count {self.error="有 \(urls.count-valid.count) 个附件未能读取，其他论文会继续导入。"}
        }
    }
    static func droppedPaths(_ urls:[URL])->[String] {
        var seen=Set<String>()
        return urls.compactMap{file in
            guard file.isFileURL else{return nil}
            let path=file.standardizedFileURL.path
            var directory:ObjCBool=false
            guard FileManager.default.fileExists(atPath:path,isDirectory:&directory),
                directory.boolValue || PaperInput.accepts(file),
                seen.insert(path).inserted else{return nil}
            return path
        }
    }
    func acceptDrop(_ urls:[URL],staging:DropStaging?=nil){
        let paths=Self.droppedPaths(urls)
        guard !paths.isEmpty else {error="请拖入本地 PDF、Word 文档或文件夹。";return}
        pendingDrops.append((paths,staging))
        importNextDrop()
    }
    func importNextDrop(){
        guard busy.isEmpty,!pendingDrops.isEmpty else{return}
        let (paths,stage)=pendingDrops.removeFirst()
        scan(paths,staging:stage)
    }
}
struct DropNotice:View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var spread=false

    private func sheet(_ side:CGFloat)->some View {
        RoundedRectangle(cornerRadius:9).fill(card)
            .overlay {
                VStack(alignment:.leading,spacing:6){
                    Capsule().fill(markerColor.opacity(0.55)).frame(width:27,height:5)
                    ForEach(0..<5,id:\.self){_ in
                        Capsule().fill(detailInk.opacity(0.16)).frame(height:3)
                    }
                }.padding(10)
            }
            .frame(width:64,height:86)
            .rotationEffect(.degrees(spread ? Double(side)*15:0),anchor:.bottom)
            .offset(x:spread ? side*13:0,y:spread ? 0:9)
            .shadow(color:night.opacity(0.12),radius:6,y:3)
    }
    var body:some View {
        ZStack {
            RoundedRectangle(cornerRadius:20).fill(.regularMaterial)
            RoundedRectangle(cornerRadius:20).fill(selectionWash.opacity(0.75))
            RoundedRectangle(cornerRadius:20).strokeBorder(accent.opacity(0.65),style:StrokeStyle(lineWidth:1.6,dash:[7,5]))
            VStack(spacing:10){
                ZStack {
                    sheet(-1)
                    sheet(1)
                    LeafCompanions(width:88).shadow(color:ink.opacity(0.16),radius:3,y:2)
                        .offset(y:spread ? 20:27)
                }.frame(height:118).accessibilityHidden(true)
                Text("松开以加入论文库").font(.system(size:21,weight:.semibold)).foregroundStyle(night)
                Text("保留原件，自动跳过重复论文。").foregroundStyle(muted)
            }
        }.padding(10).allowsHitTesting(false)
            .onAppear {
                if reduced {spread=true}
                else {withAnimation(.spring(duration:0.4,bounce:0.24)){spread=true}}
            }
    }
}

extension View {
    func paperDrop(_ store:Store,hovering:Binding<Bool>)->some View {
        overlay {
            ZStack {
                if hovering.wrappedValue {
                    DropNotice().transition(.opacity.combined(with:.scale(scale:0.985)))
                }
            }.respond(to:hovering.wrappedValue,with:Motion.slide).allowsHitTesting(false)
        }.onDrop(of:LibraryDrop.types,delegate:LibraryDrop(s:store,hovering:hovering))
    }
}
