import AppKit

// Use Finder's own custom-icon API. Never rewrite Info.plist, AppIcon.icns
// or any file in the signed Contents directory.
enum FinderIcon {
    enum Result:Equatable {case applied, unchanged, personal, unavailable}
    private static var pending:DispatchWorkItem?
    private static var latest:Palette?

    // The app may coexist with earlier builds. A marker for one installation
    // cannot authorize overwriting an unrelated icon in another copy.
    private static func stamp(_ url:URL)->String? {
        guard let attrs=try? FileManager.default.attributesOfItem(atPath:url.path),
              let id=attrs[.systemFileNumber] as? NSNumber,
              let date=attrs[.modificationDate] as? Date else{return nil}
        return "\(id)-\(date.timeIntervalSince1970.bitPattern)"
    }

    @discardableResult static func apply(_ palette:Palette,to app:URL,defaults:UserDefaults)->Result {
        let saved="paperalong.finderIcon."+app.standardizedFileURL.path
        let marker=app.appendingPathComponent("Icon\r")
        let state=defaults.dictionary(forKey:saved)
        if FileManager.default.fileExists(atPath:marker.path) {
            // Respect a custom icon pasted by the user, including one that
            // replaced a PaperAlong theme after our most recent change.
            guard let current=stamp(marker),state?["stamp"] as? String==current else{return .personal}
            if state?["theme"] as? String==palette.id {return .unchanged}
        } else if palette == .amber {
            if state != nil {defaults.removeObject(forKey:saved)}
            return .unchanged
        }
        guard app.pathExtension=="app",FileManager.default.isWritableFile(atPath:app.path),
              (try? app.resourceValues(forKeys:[.volumeIsReadOnlyKey]).volumeIsReadOnly)==false else {
            return .unavailable
        }
        let image=palette == .amber ? nil:CompanionIcon.image(for:palette)
        guard NSWorkspace.shared.setIcon(image,forFile:app.path,options:[]) else{return .unavailable}
        if palette == .amber {
            defaults.removeObject(forKey:saved)
        } else if let mark=stamp(marker) {
            defaults.set(["stamp":mark,"theme":palette.id],forKey:saved)
        } else {return .unavailable}
        return .applied
    }

    // Update the Dock immediately. Wait briefly before changing Finder
    // metadata so previewing many colors doesn't write one icon per click.
    static func schedule(_ palette:Palette) {
        guard ["app.paperalong.reader","app.paperalong.reader.preview11"].contains(Bundle.main.bundleIdentifier ?? "") else{return}
        pending?.cancel()
        latest=palette
        let task=DispatchWorkItem {flush()}
        pending=task
        DispatchQueue.main.asyncAfter(deadline:.now()+0.28,execute:task)
    }
    static func flush() {
        pending?.cancel();pending=nil
        guard let target=latest else{return}
        latest=nil
        let result=apply(target,to:Bundle.main.bundleURL,defaults:.standard)
        ThemeStore.shared.finderResult=result
    }
}
