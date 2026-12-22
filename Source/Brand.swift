import SwiftUI
import Observation

// Shared by native controls, the PDF selection overlay and About.
enum Brand {
    static let name="PaperAlong"
    static let title="伴读 · "+name
    static let slogan="Read papers with AI, not through AI."
    static func swatch(_ hex:Int)->CGColor {
        CGColor(srgbRed:CGFloat(hex>>16)/255,green:CGFloat(hex>>8 & 255)/255,blue:CGFloat(hex & 255)/255,alpha:1)
    }
    static var theme:Palette { ThemeStore.shared.current }
    static var action:CGColor {swatch(theme.link)}
    static var highlighter:CGColor {swatch(theme.marker)}
}

// Each theme has a title ink, link, companion hue, marker and two button stops.
// Derive quieter surfaces from the same pigments, including WebKit and PDFKit.
struct Palette:Identifiable,Equatable {
    let id,name:String
    let heading,link,detail,marker,first,last:Int
    let pastel:Bool
    init(_ id:String,_ name:String,_ heading:Int,_ link:Int,_ detail:Int,_ marker:Int,_ first:Int,_ last:Int,pastel:Bool=false) {
        self.id=id;self.name=name;self.heading=heading;self.link=link;self.detail=detail
        self.marker=marker;self.first=first;self.last=last;self.pastel=pastel
    }
    static let studio:[Self] = [
        .init("amber","琥珀",0x542D30,0x984025,0x885123,0xF7AE3D,0xBB5726,0x963452),
        .init("latte","拿铁",0x472F2A,0x7A5038,0x76553B,0xD79867,0x946046,0x654138),
        .init("oat","燕麦",0x413930,0x705637,0x5D5B3E,0xCFB170,0x887145,0x655246),
        .init("clay","陶土",0x512B2B,0x943F33,0x864B38,0xE28561,0xB2573B,0x893E43),
        .init("rose","干玫瑰",0x4D303D,0x8F425E,0x80485F,0xD68798,0xAF536A,0x774360),
        .init("wine","勃艮第",0x401E30,0x832543,0x824257,0xC76B86,0x983454,0x571D39),
        .init("sage","鼠尾草",0x273F39,0x3C6554,0x4E6245,0x89C197,0x557A61,0x355952),
        .init("olive","橄榄",0x343922,0x545E30,0x6C592E,0xB3BF68,0x71783E,0x415330),
        .init("mist","雾蓝",0x243853,0x335E80,0x346579,0x6DBDD8,0x487693,0x364977),
        .init("ocean","深海",0x132F43,0x185974,0x246561,0x42B5BB,0x206D7B,0x223458),
        .init("dusk","暮紫",0x362D50,0x654D8A,0x814C70,0xB18BD9,0x875B91,0x50467E),
        .init("graphite","石墨",0x20242C,0x414D61,0x515763,0x8A9CB8,0x616D7D,0x292E3C)
    ]
    static let macaron:[Self] = [
        .init("peach","蜜桃",0x582A2C,0x963D33,0x994734,0xFF9474,0xFFD3A1,0xFF9E9B,pastel:true),
        .init("sakura","樱花粉",0x532339,0x983D63,0x894668,0xFF94BF,0xFFD9E0,0xFA9DC4,pastel:true),
        .init("berry","覆盆子",0x511F42,0x913669,0x7D4269,0xEC80B6,0xFFC3D0,0xEB95D2,pastel:true),
        .init("taro","香芋",0x382453,0x704393,0x634B96,0xC190FF,0xEFD5FF,0xBB9CFF,pastel:true),
        .init("periwinkle","长春花",0x212E59,0x4D4C9B,0x425B99,0x9695F6,0xD9CAFF,0x9DAFFF,pastel:true),
        .init("sky","晴空蓝",0x163955,0x295A91,0x276881,0x6EBBFF,0xBBEEFF,0x93B8FF,pastel:true),
        .init("ice","冰川",0x16374A,0x1C6276,0x255D83,0x54CEDF,0xB5F8F5,0x82CAFF,pastel:true),
        .init("mint","薄荷",0x123D39,0x106352,0x1B6267,0x47D5AB,0xC3F9D2,0x72DED5,pastel:true),
        .init("pistachio","开心果",0x2A401F,0x41632A,0x366543,0x98DC63,0xE5F6A3,0x95DBA3,pastel:true),
        .init("lemon","柠檬",0x493513,0x795516,0x665F22,0xF6D346,0xFFF5A2,0xFFD46A,pastel:true),
        .init("apricot","奶杏",0x57341D,0x8A4B22,0x785322,0xFCAE55,0xFFE6AE,0xFFB578,pastel:true),
        .init("melon","甜橙",0x532914,0x933F1F,0x8D5021,0xFE883E,0xFFCB7D,0xFF9668,pastel:true)
    ]
    static let all=studio+macaron
    static let amber=studio[0]
    static func find(_ id:String?)->Self {all.first{$0.id==id} ?? amber}

    func mix(_ base:Int,_ pigment:Int,_ fraction:Double)->Int {
        var color=0
        for shift in [16,8,0] {
            let a=Double((base>>shift)&255), b=Double((pigment>>shift)&255)
            color |= Int((a+(b-a)*fraction).rounded())<<shift
        }
        return color
    }
    var text:Int {mix(0x191A20,heading,0.42)}
    var secondary:Int {mix(0x727176,heading,0.28)}
    var page:Int {mix(0xFCFCFD,marker,0.039)}
    var card:Int {mix(0xFFFFFF,marker,0.014)}
    var panel:Int {mix(0xFAFAFB,marker,0.092)}
    var selection:Int {mix(0xFFFFFF,marker,0.205)}
    var edge:Int {mix(0xECEBEF,detail,0.11)}
    var surround:Int {mix(0xEAE9EC,detail,0.066)}
    var buttonLabel:Int {pastel ? heading:0xFFFFFF}
    var button:LinearGradient {
        LinearGradient(colors:[paint(first),paint(last)],startPoint:.topLeading,endPoint:.bottomTrailing)
    }
    var article:[String:String] {
        ["ink":text,"heading":heading,"accent":link,"detail":detail,"marker":marker,"edge":edge,
         "muted":secondary,"selection":selection,"paper":page,"panel":panel,"card":card]
            .mapValues{String(format:"#%06X",$0)}
    }
}

@Observable final class ThemeStore {
    static let shared=ThemeStore(onChange:CompanionIcon.updateAppearance)
    static let key="paperalong.palette"
    private let defaults:UserDefaults
    private let onChange:(Palette)->Void
    var finderResult:FinderIcon.Result = .unchanged
    private(set) var current:Palette
    init(defaults:UserDefaults = .standard,onChange:@escaping (Palette)->Void={_ in}) {
        self.defaults=defaults
        self.onChange=onChange
        current=Palette.find(defaults.string(forKey:Self.key))
    }
    func select(_ palette:Palette) {
        guard current.id != palette.id else{return}
        current=palette
        defaults.set(palette.id,forKey:Self.key)
        onChange(palette)
    }
}

func paint(_ hex:Int)->Color {Color(cgColor:Brand.swatch(hex))}
var ink:Color {paint(Brand.theme.text)}
var night:Color {paint(Brand.theme.heading)}
var muted:Color {paint(Brand.theme.secondary)}
var paper:Color {paint(Brand.theme.page)}
var card:Color {paint(Brand.theme.card)}
var accent:Color {paint(Brand.theme.link)}
var detailInk:Color {paint(Brand.theme.detail)}
var markerColor:Color {paint(Brand.theme.marker)}
var selectedTint:Color {paint(Brand.theme.selection)}
var panelTint:Color {paint(Brand.theme.panel)}
var selectionWash:LinearGradient {
    LinearGradient(colors:[selectedTint,panelTint],startPoint:.topLeading,endPoint:.bottomTrailing)
}
