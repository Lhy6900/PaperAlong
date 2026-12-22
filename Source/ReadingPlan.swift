import Foundation

/// Use the saved edition as the source of truth. Opening this panel never starts a model turn.
struct ReadingPlan {
    let hasVersion:Bool
    let known:Bool
    let paragraphs:Int
    let visuals:Int
    let guide:Bool
    let missing:[String]
    let missingVisuals:Int
    let needsGuide:Bool
    let optionalNote:String?

    init(_ store:Store) {
        let version=store.edition
        let links=version?.insightIds ?? [:]
        hasVersion = !store.active.isEmpty
        known=version?.pendingInsights != nil && version?.pendingIds != nil
        paragraphs=version?.units.filter(store.isParagraph).count ?? store.totalUnits
        visuals=links.keys.filter{$0 != "guide"}.count
        guide=links["guide"] != nil
        var gaps=store.pendingParagraphs
        if let aliases=store.index.mergedAnchors,store.index.layout != 5,!aliases.isEmpty {
            // A note covering just one line of an old list item is incomplete.
            let covered=Set((version?.units ?? []).flatMap(\.ids))
            var needed=Set(gaps.map{aliases[$0] ?? $0})
            for (source,target) in aliases where covered.contains(source) || covered.contains(target) {
                if let block=store.byID[target],store.inReadingScope(block.page,target) {needed.insert(target)}
            }
            gaps=store.index.blocks.compactMap{needed.contains($0.id) ? $0.id:nil}
        }
        missing=gaps
        var pending=Set(version?.pendingInsights ?? [])
        if hasVersion {
            let records=Dictionary(store.insights.map{($0.id,$0)},uniquingKeysWith:{a,_ in a})
            for v in store.visuals where v.raster==true {
                if let id=links[v.id],v.needsTranslation(records[id]?.item),
                   store.inReadingScope(v.page,v.anchor,bottom:v.rect[3]) {pending.insert(v.id)}
            }
            for crop in store.visuals where (crop.kind=="crop" || crop.kind=="algorithm") && links[crop.id]==nil && crop.rect.count==4 {
                if store.inReadingScope(crop.page,crop.anchor,bottom:crop.rect[3]) {pending.insert(crop.id)}
            }
        }
        needsGuide=pending.remove("guide") != nil
        missingVisuals=pending.count
        optionalNote=known && guide && !needsGuide && pending.isEmpty && paragraphs>0
            ? Self.declarations(missing,store.index.blocks,store.activeSpan):nil
    }
    var remaining:Int {missing.count+missingVisuals+(needsGuide ? 1:0)}
    var finished:Bool {known && remaining==0 && guide}
    var readThrough:Bool {finished || (paragraphs>0 && missing.count<=paragraphs)}
    var toolbar:String {
        if !hasVersion {return "一键伴读"}
        return readThrough ? "读完了":"伴读记录"
    }
    var action:String {
        if !hasVersion {return "一键伴读"}
        if optionalNote != nil {return "补读 \(missing.count) 段声明"}
        if finished {return "生成新版"}
        if remaining==0 {return "补全伴读"}
        if remaining==1 && needsGuide {return "生成全局导读"}
        if remaining==missing.count {return "补读 \(remaining) 段"}
        return "补读 \(remaining) 项"
    }
    var summary:String {
        var items=[String]()
        if guide {items.append("全局导读")}
        items.append("正文 \(paragraphs) 段")
        if visuals>0 {items.append("图表与公式 \(visuals) 项")}
        return items.joined(separator:"  ·  ")
    }
    func detail(_ store:Store)->String? {
        if let optionalNote {return optionalNote}
        var work=[String]()
        if needsGuide {work.append("全局导读")}
        if !missing.isEmpty {
            let pages=Set(missing.compactMap{store.byID[$0]?.page}).sorted()
            let first=pages.first.map{pages.count==1 ? "第 \($0) 页的 ":"第 \($0) 页起的 "} ?? ""
            work.append(first+"\(missing.count) 段")
        }
        if missingVisuals>0 {work.append("图表与公式 \(missingVisuals) 项")}
        return work.isEmpty ? nil:"待补读  ·  "+work.joined(separator:"、")
    }
    // Only offer the optional label for a verified tail after a conclusion.
    // Keep every ID in the work list, including declarations, when the reader opts in.
    static func declarations(_ ids:[String],_ blocks:[Block],_ span:ReadingSpan)->String? {
        guard span.mode=="main",!ids.isEmpty,let stop=span.stop,
              let limit=blocks.firstIndex(where:{$0.id==stop}) else{return nil}
        let labels=["AI USE STATEMENT":"AI 使用声明","STATEMENT OF AI USE":"AI 使用声明",
                    "ETHICS STATEMENT":"伦理声明","STATEMENT OF ETHICS":"伦理声明",
                    "AI 使用声明":"AI 使用声明","伦理声明":"伦理声明"]
        func heading(_ block:Block)->String {
            guard block.text.utf8.count<96 else{return ""}
            return block.text.uppercased().split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")
                .replacingOccurrences(of:#"^\d+[.)]?\s+"#,with:"",options:.regularExpression)
                .trimmingCharacters(in:CharacterSet(charactersIn:".:："))
        }
        let requested=Set(ids)
        var names=[String](),matched=Set<String>(),pages=Set<Int>()
        var i=limit
        while i>=2,let label=labels[heading(blocks[i-2])] {
            let item=blocks[i-1]
            if requested.contains(item.id) {
                names.insert(label,at:0);matched.insert(item.id);pages.insert(item.page)
            }
            i-=2
        }
        guard matched==requested,blocks[..<i].reversed().contains(where:{
            ["CONCLUSION","CONCLUSIONS","CONCLUSION AND FUTURE WORK","结论"].contains(heading($0))
        }) else{return nil}
        let page=pages.count==1 ? pages.map{"第 \($0) 页 · "}.joined():""
        return page+names.joined(separator:"、")+"（可选）"
    }
}
