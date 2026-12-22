import AppKit
import SwiftUI

private let banduRelease = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1"

// These three scenes use the same local example. Trying the tutorial never
// needs an imported paper, a configured model or a new conversation.
enum TourStep:Int,CaseIterable {
    case overview,passages,questions

    var title:String {
        switch self {
        case .overview:return "先读懂论文的主线"
        case .passages:return "对照原文，逐段细读"
        case .questions:return "带着原文追问"
        }
    }
    var hint:String {
        switch self {
        case .overview:return "拖入 PDF，打开论文后点右上角的「一键伴读」。\n全局导读先梳理问题、方法和证据，逐段讲解在后台生成。"
        case .passages:return "试着点左边的第二段英文，右边会高亮对应的讲解。\n再点右边第一段的粗体结论，就能回到对应原文。"
        case .questions:return "点「追问这段」，提问时会自动带上选中的原文。\n在「图表与公式」里，还能按顺序阅读，单独追问某张图或表。"
        }
    }
}
extension Store {
    func startTour() {
        readingSettingsFor=nil
        if book==nil {library=true}
        tour = .overview
    }
    func finishTour(){
        tour=nil
        prefs.set(true,forKey:"didFinishIntroV2")
    }
    func advanceTour(){
        switch tour {
        case .overview:tour = .passages
        case .passages:tour = .questions
        case .questions:finishTour()
        case nil:break
        }
    }
}
extension View {
    func tourOverlay(_ s:Store,library:Bool=false)->some View {
        let stage=s.library==library ? s.tour:nil
        return ZStack {
            self.disabled(stage != nil).accessibilityHidden(stage != nil)
            if let step=stage {
                Color.black.opacity(0.19).ignoresSafeArea()
                TourCard(s:s,step:step)
            }
        }.fixedSize(horizontal:library,vertical:library)
    }
}

private struct TourCard:View {
    @ObservedObject var s:Store
    let step:TourStep
    @State private var selected=0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var offerImport:Bool {step == .questions && s.books.isEmpty && s.book==nil}
    private var nextTitle:String {
        switch step {
        case .overview:return "试读一段"
        case .passages:return "看看怎么追问"
        case .questions:return offerImport ? "导入论文…":s.library ? "去选论文":"回到论文"
        }
    }
    private func next() {
        let choose=offerImport
        s.advanceTour()
        if choose {s.choose()}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:14){
                LeafCompanions(width:74)
                VStack(alignment:.leading,spacing:4){
                    Text("新手教程   \(step.rawValue+1) / \(TourStep.allCases.count)")
                        .font(.system(size:12,weight:.medium)).countChanges(step.rawValue).foregroundStyle(detailInk)
                    Text(step.title).contentTransition(.opacity).respond(to:step).font(.system(size:22,weight:.semibold)).foregroundStyle(night)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer()
                Button(step == .questions ? "关闭":"跳过教程"){s.finishTour()}
                    .buttonStyle(.plain).foregroundStyle(muted).keyboardShortcut(.cancelAction)
                    .help("随时可以从「帮助」菜单重新打开新手教程")
            }
            Text(step.hint).contentTransition(.opacity).respond(to:step).font(.system(size:14)).lineSpacing(5).fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity,minHeight:49,alignment:.leading).padding(.vertical,12)
            Group {
                switch step {
                case .overview:overview
                case .passages:passages
                case .questions:questions
                }
            }.transition(.opacity.combined(with:.offset(y:5)))
                .frame(maxWidth:.infinity,minHeight:176,alignment:.leading)
                .respond(to:step,with:Motion.slide)
                .background(card.opacity(0.92),in:RoundedRectangle(cornerRadius:15))
                .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(ink.opacity(0.07)).allowsHitTesting(false))
            HStack(spacing:14) {
                if step == .overview {
                    Label("在「伴读设置」里选模型和伴读范围",systemImage:"slider.horizontal.3")
                        .font(.system(size:12)).foregroundStyle(muted)
                } else {
                    Button {s.tour=TourStep(rawValue:step.rawValue-1)} label:{
                        Label("上一步",systemImage:"chevron.left")
                    }.buttonStyle(.plain).foregroundStyle(detailInk)
                }
                Spacer()
                Button(action:next) {
                    HStack(spacing:6){
                        Text(nextTitle)
                        if step != .questions {Image(systemName:"chevron.right").font(.system(size:10,weight:.bold))}
                    }.font(.system(size:13,weight:.semibold)).padding(.horizontal,18).frame(height:34)
                }.buttonStyle(CompanionButtonStyle()).keyboardShortcut(.defaultAction).disabled(offerImport && !s.busy.isEmpty)
            }.padding(.top,19)
        }.padding(24).frame(width:548).font(.system(size:13)).foregroundStyle(ink)
            .background(ReadingGlow()).clipShape(RoundedRectangle(cornerRadius:22))
            .overlay(RoundedRectangle(cornerRadius:22).strokeBorder(.white.opacity(0.6)).allowsHitTesting(false))
            .shadow(color:Color.black.opacity(0.18),radius:24,y:10)
            .accessibilityElement(children:.contain)
    }

    private var overview:some View {
        VStack(alignment:.leading,spacing:11){
            HStack(spacing:7) {
                RoleMark(.tutor,size:24)
                Text("全局导读").fontWeight(.medium).foregroundStyle(detailInk)
                Spacer()
                Text("示例论文").font(.callout).foregroundStyle(muted)
            }
            Text("模型层数减半，准确率还能保住吗？")
                .font(.system(size:17,weight:.semibold)).foregroundStyle(night)
            Text("分类模型从 12 层减到 6 层，准确率只降了 0.2 个百分点。\n要判断这样做值不值得，还得看表 1 里实际省了多少时间。")
                .font(.system(size:14)).lineSpacing(5).fixedSize(horizontal:false,vertical:true)
        }.padding(.horizontal,21).padding(.vertical,14)
    }

    private var passages:some View {
        HStack(spacing:0){
            column(.reader,title:"论文原文",
                   lines:[("We reduced the network depth from 12 layers to 6.",""),
                          ("Test accuracy fell from 92.0% to 91.8%.","")])
            Divider().frame(height:144)
            column(.tutor,title:"逐段伴读",
                   lines:[("网络层数减半。","实际提速还要看每层的耗时。"),
                          ("准确率下降 0.2 个百分点。","每千张图，平均少认对 2 张。")])
        }
    }
    private func column(_ role:ReaderRole,title:String,lines:[(String,String)])->some View {
        VStack(alignment:.leading,spacing:5){
            HStack(spacing:7){
                RoleMark(role,size:22)
                Text(title).fontWeight(.medium).foregroundStyle(detailInk)
            }.padding(.leading,9).padding(.bottom,3)
            ForEach(lines.indices,id:\.self){i in
                let active=selected==i
                Button {
                    withAnimation(reduceMotion ? nil:.easeInOut(duration:0.14)){selected=i}
                } label:{
                    VStack(alignment:.leading,spacing:4){
                        if role == .reader {
                            Text(lines[i].0).font(.custom("Georgia",size:14)).lineSpacing(3)
                        } else {
                            Text(lines[i].0).fontWeight(.semibold)
                            Text(lines[i].1).font(.system(size:12))
                        }
                    }.foregroundStyle(active ? night:ink).padding(.horizontal,11)
                        .frame(maxWidth:.infinity,minHeight:52,alignment:.leading)
                        .background(active ? selectedTint:.clear,in:RoundedRectangle(cornerRadius:9))
                        .overlay(alignment:.leading){if active {Capsule().fill(accent).frame(width:3,height:31)}}
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
            }
        }.frame(maxWidth:.infinity).padding(.horizontal,11)
    }

    private var questions:some View {
        HStack(spacing:17) {
            VStack(alignment:.leading,spacing:13){
                Text("表 1  ·  单张图片推理耗时").fontWeight(.medium).foregroundStyle(detailInk)
                Grid(alignment:.leading,horizontalSpacing:22,verticalSpacing:8){
                    GridRow{Text("模型");Text("耗时")}.foregroundStyle(muted)
                    Divider().gridCellUnsizedAxes(.horizontal)
                    GridRow{Text("12 层");Text("40 ms")}
                    GridRow{Text("6 层");Text("26 ms").fontWeight(.semibold).foregroundStyle(accent)}
                }.monospacedDigit().frame(maxWidth:.infinity)
            }.frame(width:157)
            Divider().frame(height:132)
            VStack(alignment:.leading,spacing:13){
                HStack(alignment:.top,spacing:8){
                    RoleMark(.reader,size:24)
                    Text("层数减半，耗时也减半了吗？").fontWeight(.medium).padding(.top,3)
                }
                HStack(alignment:.top,spacing:8){
                    RoleMark(.tutor,size:24)
                    Text("没有。每张图省了 14 ms，\n比原来的 40 ms 缩短了 **35%**。")
                        .lineSpacing(4).fixedSize(horizontal:false,vertical:true).padding(.top,3)
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.padding(.horizontal,18)
    }
}
struct AboutBandu:View {
    var body:some View {
        VStack(spacing:10){
            Tutor(size:90)
            Text(Brand.title).font(.system(size:23,weight:.semibold)).foregroundStyle(night)
            Text(Brand.slogan).font(.custom("Georgia-Italic",size:15)).lineLimit(1).minimumScaleFactor(0.86).foregroundStyle(accent)
            Text("版本 \(banduRelease)").font(.callout).foregroundStyle(muted)
            Text("让 AI 站在你的身边，而非你与知识的中间。").font(.system(size:13)).multilineTextAlignment(.center)
        }.padding(24).frame(width:340).foregroundStyle(ink).background(ReadingGlow()).tint(accent)
    }
}
