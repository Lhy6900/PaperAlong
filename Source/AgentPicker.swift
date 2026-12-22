import SwiftUI
import AppKit

func effortName(_ key:String)->String {
    ["default":"模型默认","none":"关闭","minimal":"极低","low":"低","medium":"中","high":"高","xhigh":"极高","max":"最大","ultra":"超强","persistent":"持续"][key] ?? key
}
func modelSummary(_ model:String,_ level:String?)->String {
    [model,level.flatMap{$0.isEmpty ? nil : effortName($0)} ?? ""].filter{!$0.isEmpty}.joined(separator:" · ")
}

final class ReadingAgent:ObservableObject {
    static let shared=ReadingAgent()
    @Published var paths=[String]()
    @Published var models=[String]()
    @Published var levels=[String:[String]]()
    @Published private var savedLevels=prefs.dictionary(forKey:"reader.efforts") as? [String:String] ?? [:]
    @Published var agyModels=[String]()
    @Published var agyNames=[String:String]()
    @Published var agyChoices=[String:[String:String]]()
    @Published var agyLoading=false
    @Published var agyError=""
    @Published var agyModel=prefs.string(forKey:"reader.agyModel") ?? ""
    var agyRunner:String? {isAgy ? path:paths.first{$0.hasSuffix("/agy")}}
    private var catalogPath=""
    private var catalogJob:Job?
    var isAgy:Bool {path.hasSuffix("/agy")}
    var hasModel:Bool {isAgy || isCodex}
    var currentModel:String {isAgy ? agyModel:model}
    var agySelected:String? {agyChoices[agyModel]?[effort]}
    func loadAgy(refresh:Bool=false){
        guard let runner=agyRunner,refresh || runner != catalogPath else{return}
        catalogJob?.stop()
        catalogPath=runner;agyLoading=true;agyError=""
        agyNames=[:];agyChoices=[:];agyModels=[]
        let j=Job();catalogJob=j
        j.run(["agy-models","--runner",runner]){[weak self] result,error in
            guard let self,self.catalogJob===j else{return}
            self.catalogJob=nil;self.agyLoading=false
            if let error {self.agyError=error;return}
            self.agyNames=result?.agyNames ?? [:]
            self.agyChoices=result?.agyChoices ?? [:]
            self.agyModels=result?.models ?? []
            if self.agyModel.isEmpty, let first=self.agyModels.first { self.selectModel(first) }
        }
    }
    var levelKey:String { path+"|"+currentModel }
    var available:[String] {
        if isAgy {
            return ["default","none","low","medium","high","xhigh","max"].filter{agyChoices[agyModel]?[$0] != nil}
        }
        let known=levels[model] ?? ["low","medium","high","xhigh"]
        return ["default"]+known
    }
    var effort:String {
        let choice=savedLevels[levelKey] ?? (isAgy ? "high":"low")
        if isAgy && !available.contains(choice) {return available.first ?? "default"}
        return available.contains(choice) ? choice:"default"
    }
    func selectEffort(_ e:String){
        guard available.contains(e),test==nil else{return}
        savedLevels[levelKey]=e
        prefs.set(savedLevels,forKey:"reader.efforts")
        clearResult()
    }
    @Published var path=prefs.string(forKey:"reader.path") ?? ""
    @Published var model=prefs.string(forKey:"reader.model") ?? ""
    @Published var choices=prefs.stringArray(forKey:"reader.custom") ?? []
    @Published var options="" {didSet{
        if !path.isEmpty && !hasModel {prefs.set(options,forKey:"reader.args."+path)}
        clearResult()
    }}
    @Published var test:Job?
    private(set) var testStarted=Date()
    @Published var result:Reply?
    @Published var issue=""
    var discovery:Job?
    var installed:Bool {!path.isEmpty && FileManager.default.isExecutableFile(atPath:path)}
    var ready:Bool {installed && (!isAgy || (catalogPath==path && agySelected != nil))}
    var isCodex:Bool {URL(fileURLWithPath:path).lastPathComponent=="codex"}
    var entries:[String] {
        var list=paths
        for p in choices+[path] where !p.isEmpty && !list.contains(p) {list.append(p)}
        return list
    }
    func name(_ p:String)->String{
        if p.isEmpty {return "选择 Agent"}
        let n=URL(fileURLWithPath:p).lastPathComponent
        if n=="codex"{return p.contains("ChatGPT.app/") ? "Codex · ChatGPT":"Codex CLI"}
        if n=="agy"{return "Antigravity CLI"}
        return n
    }
    var label:String {name(path)}
    var caption:String {
        if isAgy {return agyNames[agyModel] ?? "Antigravity CLI"}
        return label+(isCodex && !model.isEmpty ? " · "+model:"")
    }
    var flags:[String] {
        if isAgy {return ["--runner",path,"--reader-model",agySelected ?? ""]}
        return ["--runner",path]+(isCodex ? ["--reader-model",model,"--effort",effort]:["--options="+options])
    }
    func scan(){
        guard discovery==nil else{return}
        let j=Job();discovery=j
        j.run(["agents"]){[weak self] r,err in
            guard let self else{return}
            self.discovery=nil
            if let err {self.issue=err;return}
            self.paths=r?.paths ?? [];self.models=r?.models ?? [];self.levels=r?.levels ?? [:]
            if self.path.isEmpty,let p=self.paths.first(where:{$0.hasSuffix("/codex")}){self.select(p)}
            else if self.isAgy {self.loadAgy(refresh:true)}
            else if !self.isCodex && !self.path.isEmpty {self.options=prefs.string(forKey:"reader.args."+self.path) ?? ""}
        }
    }
    func clearResult(){result=nil;issue=""}
    func select(_ p:String){
        guard test==nil else{return}
        path=p;prefs.set(p,forKey:"reader.path")
        if isAgy {loadAgy(refresh:!agyError.isEmpty)}
        options=prefs.string(forKey:"reader.args."+p) ?? ""
        clearResult()
    }
    func selectModel(_ m:String){
        if isAgy {agyModel=m;prefs.set(m,forKey:"reader.agyModel")}
        else {model=m;prefs.set(m,forKey:"reader.model")}
        clearResult()
    }
    func browse(){
        let panel=NSOpenPanel()
        panel.message="选择可信的本机命令行程序。其他 Agent 需从标准输入接收提示词，并将回答输出到标准输出。"
        panel.canChooseDirectories=false;panel.allowsMultipleSelection=false
        panel.showsHiddenFiles=true;panel.resolvesAliases=false;panel.prompt="选用"
        guard panel.runModal() == .OK,let url=panel.url else{return}
        guard FileManager.default.isExecutableFile(atPath:url.path),!url.hasDirectoryPath else{issue="请选择一个可执行文件。";return}
        if !entries.contains(url.path){choices.append(url.path);prefs.set(choices,forKey:"reader.custom")}
        select(url.path)
    }
    func runTest(){
        if let test {test.stop();self.test=nil;clearResult();return}
        guard ready else {issue=isAgy && installed ? "请等待模型列表加载，再选择可用模型。":"找不到指定程序，请重新选择。";return}
        clearResult();let j=Job();testStarted=Date();test=j
        j.run(["test-agent"]+flags){[weak self,weak j] r,err in
            guard let self,let j,self.test===j else{return}
            self.test=nil;self.result=err==nil ? r:nil;self.issue=err ?? ""
        }
    }
}
struct AgentPicker:View {
    @ObservedObject var agent=ReadingAgent.shared
    @State var showing=false
    var small=false
    var iconOnly=false
    var body:some View {
        Button{showing=true}label:{
            HStack(spacing:7){
                RoleMark(.tutor,size:small ? 20:23)
                if !iconOnly {
                    Text(small ? agent.label:agent.caption)
                        .lineLimit(1).truncationMode(.middle).frame(maxWidth:small ? 88:167)
                }
                if !iconOnly && agent.hasModel && agent.effort != "default" {
                    Text(effortName(agent.effort)).font(.system(size:11,weight:.medium))
                        .padding(.horizontal,6).frame(height:19).background(accent.opacity(0.10),in:Capsule())
                }
                Image(systemName:"chevron.down").font(.system(size:9,weight:.bold))
            }.font(.system(size:12.5,weight:.semibold)).padding(.leading,6).padding(.trailing,10)
                .frame(height:32).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(detailInk)
            .background(card.opacity(0.76),in:RoundedRectangle(cornerRadius:9))
            .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(detailInk.opacity(0.14)).allowsHitTesting(false)).fixedSize()
            .help(agent.hasModel ? agent.caption+" · 思考强度 "+effortName(agent.effort):"选择阅读 Agent")
            .accessibilityLabel("阅读 Agent").accessibilityValue(agent.caption)
            .popover(isPresented:$showing){AgentSettings(agent:agent)}
    }
}
private struct AgentChoice:View {
    let title:String
    let value:String
    let entries:[String]
    let display:(String)->String
    let select:(String)->Void
    var body:some View {
        HStack(spacing:12){
            Text(title).foregroundStyle(ink).frame(width:56,alignment:.leading)
            Menu {
                ForEach(entries,id:\.self){entry in
                    Button {select(entry)} label:{
                        if value==entry { Label(display(entry),systemImage:"checkmark") }
                        else {Text(display(entry))}
                    }
                }
            } label:{
                HStack(spacing:6){
                    Text(display(value)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength:2)
                    Image(systemName:"chevron.up.chevron.down").font(.system(size:10,weight:.medium)).foregroundStyle(muted)
                }.foregroundStyle(ink).padding(.horizontal,10).frame(maxWidth:.infinity,minHeight:28)
                    .background(ink.opacity(0.055),in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).accessibilityLabel(title).accessibilityValue(display(value))
        }
    }
}
struct AgentSettings:View {
    @ObservedObject var agent:ReadingAgent
    var embedded=false
    @State private var showPath=false
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            if !embedded {
                HStack{
                    RoleMark(.tutor,size:25)
                    Text("阅读 Agent").font(.headline)
                    Spacer()
                    rescan
                }
            }
            VStack(alignment:.leading,spacing:10){
                AgentChoice(title:"程序",value:agent.path,entries:agent.entries,display:{p in
                    let dup=agent.entries.filter{agent.name($0)==agent.name(p)}.count>1
                    return agent.name(p)+(dup ? " · "+p:"")
                },select:agent.select)
                if !agent.path.isEmpty {
                    if agent.hasModel {
                        ModelSettings(agent:agent)
                    }else{
                        TextField("命令行参数（可选）",text:$agent.options).textFieldStyle(.roundedBorder)
                        Text("仅支持文本。使用可信程序，提示词从标准输入传入，回复从标准输出读取。请勿填入密钥。").foregroundStyle(muted).font(.caption)
                    }
                }
                HStack(spacing:10){
                    Button("选择其他本机程序…"){agent.browse()}.buttonStyle(.link)
                    if embedded {rescan}
                    Spacer()
                    if !agent.path.isEmpty {
                        Button{showPath.toggle()}label:{
                            HStack(spacing:4){
                                Text("程序路径")
                                Image(systemName:showPath ? "chevron.up":"chevron.down").font(.caption2)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).foregroundStyle(muted).help(agent.path)
                    }
                }.font(.callout)
                if showPath && !agent.path.isEmpty {
                    Text(agent.path).font(.system(size:11,design:.monospaced))
                        .foregroundStyle(muted).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                }
            }.disabled(agent.test != nil)
            Divider()
            HStack{
                if agent.test != nil {
                    ProgressView().controlSize(.small)
                    TimelineView(.periodic(from:agent.testStarted,by:1)){clock in
                        let seconds=max(0,Int(clock.date.timeIntervalSince(agent.testStarted)))
                        Text("等待模型回复 · \(seconds) 秒").monospacedDigit()
                    }
                }
                else if let r=agent.result,let info=r.message {
                    Label(info+" · "+String(format:"%.2f 秒",r.elapsed ?? 0),systemImage:"checkmark.circle.fill")
                        .foregroundStyle(accent).help("已收到所选模型的回复")
                }
                else {Text("发送 Hello，不附论文。").foregroundStyle(muted).font(.callout)}
                Spacer()
                Button(agent.test != nil ? "停止测试":"测试连接"){agent.runTest()}.buttonStyle(PrimaryAction()).disabled(!agent.ready && agent.test==nil)
            }
            if let usage=agent.result?.usage {Text(usage).font(.caption).foregroundStyle(muted)}
            if !agent.path.isEmpty && !agent.installed {Text("未找到该程序，请重新选择。").foregroundStyle(.orange)}
            if !agent.issue.isEmpty{Text(agent.issue).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)}
            Text(agent.isAgy ? "Antigravity 用于文字导读、伴读和追问。图片请选 Codex。":"伴读与追问共用设置，思考强度按模型保存。").font(.caption).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
        }.padding(embedded ? 0:18).frame(width:embedded ? nil:372).foregroundStyle(ink).tint(accent)
    }
    private var rescan:some View {
        Button{agent.scan()}label:{Image(systemName:"arrow.clockwise")}.buttonStyle(.plain).help("重新扫描本机").disabled(agent.test != nil)
    }
}

private struct ModelSettings:View {
    @ObservedObject var agent:ReadingAgent
    @State private var showPath=false
    var body:some View {
        if agent.isAgy {
            if agent.agyLoading {HStack{ProgressView().controlSize(.mini);Text("读取 Antigravity 模型…")}}
            else if !agent.agyError.isEmpty {Text(agent.agyError).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)}
            else {
                AgentChoice(title:"模型",value:agent.agyModel,entries:agent.agyModels,display:{k in
                    agent.agyNames[k] ?? k
                },select:agent.selectModel)
                if agent.agySelected==nil {Text("上次的模型已不可用，请重新选择。").foregroundStyle(.orange)}
            }
        } else {
            AgentChoice(title:"模型",value:agent.model,entries:[""]+agent.models+(!agent.model.isEmpty && !agent.models.contains(agent.model) ? [agent.model]:[]),display:{m in
                if m.isEmpty {return "Codex 默认"}
                return m
            },select:agent.selectModel)
        }
        if !agent.isAgy || agent.available.count>1 {
            AgentChoice(title:"思考强度",value:agent.effort,entries:agent.available,display:{$0=="default" ? effortName($0):effortName($0)+" · "+$0},select:agent.selectEffort)
        }
        if ["max","ultra","persistent"].contains(agent.effort){
            Text(agent.effort=="ultra" ? "可能自动委派任务，耗时和用量会增加。":"高强度任务可能耗时更长、用量更多。").font(.caption).foregroundStyle(muted)
        }
    }
}
