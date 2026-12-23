import AppKit

extension DeskDemo {
    // Called by the isolated demo runner. Reuse the same live editor, text, size,
    // paper and grain seeds in comparison captures across versions.
    @MainActor static func materials(_ app:AppDelegate, first c:NoteWindowController) async {
        guard Bundle.main.object(forInfoDictionaryKey:"RadishRequiresIsolatedData") as? Bool == true,
              let folder=RuntimeEvidence.folder, let w=c.window else { return }
        let prefs=AppPreferences.defaults
        prefs.set(false,forKey:"globalNewNote")
        prefs.set(false,forKey:"companionCat")
        prefs.set(true,forKey:"reduceMotion")
        prefs.set(false,forKey:"agingEnabled")
        app.updateCat()
        let colors=["lilac","kraft","apricot","coral","blue","sage","kraft","ivory","cream","apricot","grayBlue","coral"]
        let tasks=["整理书桌\n☐ 清空收件箱\n☐ 给绿萝浇水","去趟菜场\n• 生姜、青葱\n• 新鲜牛奶","今日清单\n☐ 读两章书\n☐ 散步半小时","周末去看展\n• 两点在门口见","灵感速写\n☐ 画下窗边的光","午后的茶\n• 薄荷与柠檬","绕湖骑一圈\n☐ 记得带水","给朋友回信\n• 选一张明信片","拍一卷胶片\n• 傍晚去江边","明早的闹钟\n☐ 提前十分钟","晚饭后遛狗\n• 带上飞盘","今晚早点睡\n☐ 睡前读十页"]
        var frames=[[String:Any]]()
        func snap(_ name:String) async {
            try? await Task.sleep(nanoseconds:45_000_000)
            w.displayIfNeeded()
            if let image=RuntimeEvidence.image(c.paper) {
                RuntimeEvidence.save(image,name:name)
                frames.append(["name":name,"window":w.windowNumber,"size":NSStringFromSize(c.paper.bounds.size),
                               "editor":NSStringFromRect(c.scroll.frame),"visible":w.isVisible,
                               "textMatches":c.note.text==c.editor.string,"scale":w.backingScaleFactor])
            }
        }
        func present(_ i:Int,size:CGSize,material:String="fiber",breed:CatBreed?=nil,pin:Bool=false,hover:Bool=false,due:Bool=false) {
            _=app.store.transaction(c.id) {
                $0.animal=i; $0.color=colors[i]; $0.paperStyle=material; $0.textureSeed=UInt64(12929+i)
                $0.text=size.height<130 ? "去趟菜场" : tasks[i]; $0.fontSize=19; $0.chineseFont="wenkai"; $0.pinned=pin
                $0.dueAt=due ? Date().addingTimeInterval(750):nil
            }
            c.paper.catHere=breed != nil
            c.editor.string=c.note.text
            c.apply();c.applyTextStyle(force:true);w.setContentSize(size);c.layout()
            if let breed {c.paper.cat.breed=breed;c.paper.cat.setPose(.rest,frame:0,left:true)}
            c.hovered=hover;c.updateChrome()
        }
        w.orderFront(nil)
        prefs.set("zodiac",forKey:"desktopStyle");app.appearanceChanged()
        for i in 0..<12 {
            present(i,size:CGSize(width:248,height:207))
            await snap(String(format:"zodiac-%02d",i))
        }
        present(4,size:CGSize(width:350,height:148),pin:true,hover:true,due:true)
        await snap("car-wide")
        present(3,size:CGSize(width:216,height:312),hover:true)
        await snap("car-tall")
        present(1,size:c.editableMinimum,pin:true,hover:true)
        await snap("car-minimum")
        present(10,size:CGSize(width:245,height:205),hover:true)
        c.paper.lifted=true;c.paper.playPose=1
        await snap("car-lit")
        c.paper.lifted=false;c.paper.playPose=0
        c.toggleDone()
        await snap("car-done")
        c.toggleDone()
        prefs.set("paper",forKey:"desktopStyle");app.appearanceChanged()
        let size=CGSize(width:266,height:215)
        for (i,material) in ["fiber","recycled","cotton"].enumerated() {
            present([2,1,5][i],size:size,material:material,breed:CatBreed.allCases[i],pin:i==0)
            await snap("paper-"+material)
            for (index,pose) in [CatPose.rest,.swat,.fall,.hang].enumerated() {
                c.paper.cat.setPose(pose,frame:7,left:false)
                await snap("pose-\(i)-\(index)")
            }
        }
        prefs.set("classic",forKey:"paperAppearance")
        present(3,size:size,hover:true)
        await snap("plain")
        prefs.set("realistic",forKey:"paperAppearance")
        present(9,size:size,hover:true,due:true)
        prefs.set(false,forKey:"reduceMotion");c.tearPreview(0.7,ready:false)
        await snap("peel")
        c.tearPreview(0,ready:false)
        try? JSONSerialization.data(withJSONObject:frames,options:[.prettyPrinted,.sortedKeys]).write(to:folder.appendingPathComponent("materials.json"))
        NSApp.terminate(nil)
    }
}
