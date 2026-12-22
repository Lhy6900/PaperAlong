import SwiftUI

// One nonmodal palette for all reading and library windows.
final class ThemeWindow:NSObject {
    private(set) lazy var panel:NSPanel = {
        let content=NSHostingController(rootView:ThemePanel())
        let panel=NSPanel(contentViewController:content)
        panel.styleMask=[.titled,.closable,.utilityWindow]
        panel.title="主题色"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent=true
        panel.isReleasedWhenClosed=false
        panel.isFloatingPanel=true
        panel.worksWhenModal=true
        panel.hidesOnDeactivate=true
        panel.setContentSize(content.view.fittingSize)
        panel.center()
        return panel
    }()
    func addItem(to menu:NSMenu) {
        let item=menu.addItem(withTitle:"主题色…",action:#selector(show),keyEquivalent:"")
        item.target=self
    }
    @objc private func show() {
        panel.makeKeyAndOrderFront(nil)
    }
}

private struct ThemeSample:View {
    let palette:Palette
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hover=false
    var body:some View {
        let selected=Brand.theme.id==palette.id
        Button {
            ThemeStore.shared.select(palette)
        } label:{
            VStack(spacing:7){
                Circle().fill(palette.button).frame(width:31,height:31)
                    .overlay(Circle().strokeBorder(paint(palette.heading).opacity(0.09)))
                    .overlay(Circle().stroke(paint(palette.link).opacity(selected ? 1:hover ? 0.42:0),lineWidth:1.6).padding(-3.2))
                    .overlay {
                        if selected {
                            Image(systemName:"checkmark").font(.system(size:14,weight:.bold))
                                .foregroundStyle(paint(palette.buttonLabel))
                                .transition(.scale(scale:0.64).combined(with:.opacity))
                        }
                    }.scaleEffect(hover && !reduced ? 1.09:1)
                    .respond(to:hover,with:Motion.settle).respond(to:selected,with:Motion.settle)
                Text(palette.name).font(.system(size:11.5,weight:selected ? .semibold:.regular))
                    .foregroundStyle(selected ? accent:ink).lineLimit(1)
            }.frame(maxWidth:.infinity).padding(.vertical,4).contentShape(Rectangle())
        }.buttonStyle(TouchStyle()).onHover{hover=$0}
            .accessibilityLabel(palette.name).accessibilityAddTraits(selected ? .isSelected:[])
    }
}

struct ThemePanel:View {
    private func group(_ name:String,_ samples:[Palette])->some View {
        VStack(alignment:.leading,spacing:10) {
            Text(name).font(.system(size:12,weight:.semibold)).foregroundStyle(muted).padding(.leading,4)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:6),spacing:7) {
                ForEach(samples){ThemeSample(palette:$0)}
            }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack(spacing:9) {
                Tutor(size:36)
                VStack(alignment:.leading,spacing:2) {
                    HStack(spacing:8) {
                        Text("主题色").font(.system(size:17,weight:.semibold)).foregroundStyle(night)
                        Text(Brand.theme.name).font(.system(size:12,weight:.medium)).foregroundStyle(accent)
                            .padding(.horizontal,9).padding(.vertical,4).background(selectedTint,in:Capsule())
                    }
                    if ThemeStore.shared.finderResult == .unavailable {
                        Text("仅同步了应用内和 Dock 图标").font(.caption).foregroundStyle(muted)
                            .help("无法更改访达图标。请确认应用位于可写的位置。")
                    } else if ThemeStore.shared.finderResult == .personal {
                        Text("已保留你在访达中自定的图标").font(.caption).foregroundStyle(muted)
                    }
                }
                Spacer()
                Button("恢复默认"){ThemeStore.shared.select(.amber)}
                    .buttonStyle(.plain).font(.callout).foregroundStyle(accent)
                    .disabled(Brand.theme == .amber).opacity(Brand.theme == .amber ? 0.5:1)
            }.padding(.horizontal,4)
            group("低饱和",Palette.studio)
            Divider()
            group("马卡龙",Palette.macaron)
        }.padding(18).frame(width:372).background(paper).tint(accent)
    }
}

struct ReadingGlow:View {
    var body:some View {
        GeometryReader { bounds in
            let r=min(435,max(245,bounds.size.width*0.66))
            ZStack {
                paper
                RadialGradient(colors:[markerColor.opacity(0.20),markerColor.opacity(0)],center:UnitPoint(x:0.34,y:0.33),startRadius:0,endRadius:r)
                RadialGradient(colors:[paint(Brand.theme.last).opacity(0.105),paint(Brand.theme.last).opacity(0)],center:UnitPoint(x:0.69,y:0.42),startRadius:0,endRadius:r*0.87)
            }
        }.allowsHitTesting(false)
    }
}
