import SwiftUI
import AppKit

struct LibraryFolder:Decodable {
    let path:String
}
struct OrganizationResult:Decodable {let count:Int;let retained:[String]}
struct OrganizationPlan:Decodable,Identifiable {
    struct Entry:Decodable,Identifiable {
        let id,title,category,oldPath,newPath,action:String
        var label:String {["move":"移动","copy":"复制","skip":"缺失","keep":"原位","label":"分类"][action] ?? action}
    }
    let path,token:String
    let rows:[Entry]
    let categories:[String:String]?
    var usage:String?
    var id:String {token}
    var changes:Int {rows.filter{$0.action != "skip" && $0.action != "keep"}.count}
    var summary:String {
        ["move","copy","label","keep","skip"].compactMap{ key in
            let items=rows.filter{$0.action==key}
            guard let first=items.first else{return nil}
            return "\(first.label) \(items.count) 篇"
        }.joined(separator:"   ·   ")
    }
}

extension Store {
    func setFolder(_ path:String?=nil){
        run(["library-folder"]+(path.map{["--set",$0]} ?? []),status:"读取主文件夹…"){data in
            guard let value=try? JSONDecoder().decode(LibraryFolder.self,from:data) else {self.error="无法读取主文件夹";return}
            self.folderPath=value.path
            if path != nil {self.scanInfo="主文件夹已更改，现有文件未移动"}
        }
    }
    func chooseBaseFolder(){
        let panel=NSOpenPanel()
        panel.canChooseFiles=false
        panel.canChooseDirectories=true
        panel.canCreateDirectories=true
        panel.prompt="设为主文件夹"
        panel.message="新导入的论文将存放在这里。更改目录不会迁移已有论文。"
        guard panel.runModal() == .OK,let url=panel.url else{return}
        setFolder(url.path)
    }
    func previewOrganization(){
        run(["organize"],status:"正在生成目录预览…"){data in
            guard let value=try? JSONDecoder().decode(OrganizationPlan.self,from:data) else {self.error="无法读取整理方案";return}
            self.folderPath=value.path
            self.proposal=value
        }
    }
    func previewAIOrganization(all:Bool){
        guard busy.isEmpty else{return}
        let agent=ReadingAgent.shared
        guard agent.ready else{error="请先在阅读页选择可用的 AI 助手。";return}
        let job=Job()
        libraryJob=job
        busy="正在整理分类…"
        let args=["ai-organize"]+(all ? ["--all"]:[])+agent.flags
        job.run(args,progress:{[weak self] value in
            guard let self,!self.libraryCancelling else{return}
            self.busy=value
        },usage:{[weak self] value in
            self?.scanInfo=value
        }){[weak self] reply,err in
            guard let self else{return}
            let cancelled=self.libraryCancelling
            self.libraryJob=nil
            self.libraryCancelling=false
            self.busy=""
            if cancelled {self.scanInfo="已取消整理，文件和分类保持不变";return}
            guard var value=reply?.organization,err==nil else{self.error=err ?? "未收到 AI 整理方案";return}
            value.usage=reply?.usage
            self.folderPath=value.path
            self.proposal=value
        }
    }
    func applyOrganization(_ plan:OrganizationPlan){
        guard busy.isEmpty else{return}
        func finish(_ result:OrganizationResult?,_ issue:String?=nil) {
            proposal=nil
            refresh()
            guard let result else{error=issue ?? "无法读取整理结果，请同步论文库";return}
            scanInfo="已整理 \(result.count) 篇论文"
            if !result.retained.isEmpty {error="以下原件仍保留在原位置：\n"+result.retained.joined(separator:"\n")}
        }
        let args=["organize","--apply",plan.token]
        if let categories=plan.categories {
            guard let data=try? JSONEncoder().encode(categories) else{error="无法读取分类建议";return}
            busy="正在校验并整理文件…"
            Job().run(args+["--ai-categories"],data){reply,err in
                self.busy=""
                finish(reply?.organized,err)
            }
        } else {
            run(args,status:"正在校验并整理文件…"){data in
                finish(try? JSONDecoder().decode(OrganizationResult.self,from:data))
            }
        }
    }
}

struct LibraryCancel:View {
    @ObservedObject var s:Store
    var body:some View {
        if s.libraryJob != nil {
            Button("取消"){s.cancelLibraryJob()}.buttonStyle(.link).foregroundStyle(accent)
                .fixedSize().disabled(s.libraryCancelling)
        }
    }
}

struct AIOrganizationButton:View {
    @ObservedObject var s:Store
    @ObservedObject var agent=ReadingAgent.shared
    @State private var showing=false
    @State private var all=false
    var body:some View {
        Button{all=false;showing=true}label:{
            Label("AI 整理论文",systemImage:"sparkles").font(.callout.weight(.medium))
                .padding(.horizontal,10).frame(height:27).background(selectedTint,in:Capsule())
        }.buttonStyle(.plain).foregroundStyle(accent).disabled(s.books.isEmpty)
            .popover(isPresented:$showing){
                let count=s.books.filter{($0.category ?? "未分类")=="未分类"}.count
                VStack(alignment:.leading,spacing:12){
                    Label("AI 整理论文",systemImage:"sparkles").font(.headline)
                    Picker("范围",selection:$all){
                        Text("未分类 · \(count)").tag(false)
                        Text("全库 · \(s.books.count)").tag(true)
                    }.pickerStyle(.segmented).labelsHidden()
                    Text("只把论文标题、编号和分类发给 \(agent.label)。确认预览后才会调整分类和文件位置。")
                        .font(.callout).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        AgentPicker(small:true)
                        Spacer()
                        Button("生成预览"){
                            showing=false
                            s.previewAIOrganization(all:all)
                        }.buttonStyle(PrimaryAction()).disabled(!agent.ready || (!all && count==0))
                    }
                }.padding(16).frame(width:316)
            }
    }
}
struct FolderBar:View {
    @ObservedObject var s:Store
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        HStack(spacing:8) {
            Label("主文件夹",systemImage:"folder.fill").foregroundStyle(accent).fontWeight(.medium)
            Text((s.folderPath as NSString).abbreviatingWithTildeInPath)
                .lineLimit(1).truncationMode(.middle).foregroundStyle(muted)
                .help(s.folderPath).textSelection(.enabled)
            Button("更改…"){s.chooseBaseFolder()}.buttonStyle(.link).foregroundStyle(accent)
            Tool(symbol:"arrow.triangle.2.circlepath",hint:"同步主文件夹里的 PDF"){s.scan()}
            Spacer(minLength:4)
            Button{dismiss();s.previewOrganization()}label:{
                Label("本地整理",systemImage:"square.stack.3d.up").fontWeight(.medium)
            }.buttonStyle(PrimaryAction()).tint(accent).disabled(s.books.isEmpty)
                .help("预览按主题分组的新目录，确认后才会整理")
        }.padding(.horizontal,20).frame(height:45).background(accent.opacity(0.05))
    }
}

struct OrganizationPreview:View {
    @ObservedObject var s:Store
    let plan:OrganizationPlan
    @State var search=""
    @State var expanded=Set<String>()
    func relative(_ path:String)->String {
        if path.isEmpty {return "未找到原文件"}
        if path.hasPrefix(plan.path+"/"){return String(path.dropFirst(plan.path.count+1))}
        return (path as NSString).abbreviatingWithTildeInPath
    }
    func row(_ r:OrganizationPlan.Entry)->some View {
        HStack(alignment:.top,spacing:10){
            Text(r.label).font(.caption.weight(.medium)).foregroundStyle(r.action=="skip" ? Color.orange:accent)
                .padding(.horizontal,6).padding(.vertical,3).background(selectedTint,in:RoundedRectangle(cornerRadius:4))
            VStack(alignment:.leading,spacing:4){
                Text(r.title).fontWeight(.medium).lineLimit(2)
                Text(relative(r.oldPath)).foregroundStyle(muted).font(.caption).lineLimit(2).truncationMode(.middle)
                if r.newPath != r.oldPath && !r.newPath.isEmpty {
                    Text("→  "+relative(r.newPath)).foregroundStyle(accent).font(.caption).lineLimit(2).truncationMode(.middle)
                }
            }.textSelection(.enabled)
            Spacer()
        }.padding(.vertical,6).help(r.oldPath+"\n"+r.newPath)
    }
    var body:some View {
        let matching=plan.rows.filter{search.isEmpty || [$0.title,$0.oldPath,$0.newPath,$0.category].joined(separator:" ").localizedCaseInsensitiveContains(search)}
        let groups=Dictionary(grouping:matching){$0.action=="skip" ? "缺失文件 · 跳过":$0.category}
        VStack(alignment:.leading,spacing:12){
            HStack {
                Text(plan.categories==nil ? "整理预览":"AI 整理预览").font(.title2.bold())
                Spacer()
                Text(plan.summary).foregroundStyle(accent).fontWeight(.medium)
            }
            Text(plan.categories==nil ? "沿用已有分类，未分类论文按标题和文件名归类。库内移动，库外复制并保留原件。":"按 AI 建议调整分类。库内移动，库外复制并保留原件。").foregroundStyle(muted)
            if let usage=plan.usage {Text(usage).font(.caption).foregroundStyle(muted)}
            HStack {
                Label(relative(plan.path),systemImage:"folder.fill").lineLimit(1).truncationMode(.middle).help(plan.path)
                Spacer()
                TextField("查找论文或目录",text:$search).textFieldStyle(.roundedBorder).frame(width:170)
            }
            ScrollView{
                LazyVStack(alignment:.leading,spacing:0){
                    ForEach(groups.keys.sorted(),id:\.self){name in
                        let entries=groups[name] ?? []
                        let open=expanded.contains(name) || !search.isEmpty
                        Button {
                            if open {expanded.remove(name)} else {expanded.insert(name)}
                        }label:{
                            HStack {
                                Image(systemName:open ? "chevron.down":"chevron.right").font(.caption).frame(width:14)
                                Image(systemName:open ? "folder.fill":"folder").foregroundStyle(accent)
                                Text(name).fontWeight(.medium)
                                Spacer()
                                Text("\(entries.count) 篇").monospacedDigit().foregroundStyle(muted)
                            }.frame(height:34).contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(!search.isEmpty)
                        if open {
                            ForEach(entries.sorted{$0.title<$1.title}){item in row(item).padding(.leading,24)}
                        }
                        Divider()
                    }
                    if groups.isEmpty {Text("没有匹配的论文").foregroundStyle(muted).padding()}
                }.padding(.horizontal,12)
            }.background(card,in:RoundedRectangle(cornerRadius:10))
            HStack {
                if !s.busy.isEmpty {ProgressView().controlSize(.small);Text(s.busy)}
                else {Text(plan.changes==0 ? "当前没有需要整理的文件":"展开目录查看每篇的去向。取消不会改动文件。").foregroundStyle(muted)}
                Spacer()
                Button(plan.changes==0 ? "关闭":"取消"){s.proposal=nil}.keyboardShortcut(.cancelAction)
                if plan.changes>0 {
                    Button("接受并整理"){s.applyOrganization(plan)}.buttonStyle(PrimaryAction()).tint(accent)
                }
            }
        }.onAppear{if plan.categories != nil && plan.rows.count<=15 {expanded=Set(groups.keys)}}.padding(21).frame(width:670,height:520).foregroundStyle(ink).background(paper)
            .disabled(!s.busy.isEmpty).interactiveDismissDisabled(!s.busy.isEmpty)
    }
}
