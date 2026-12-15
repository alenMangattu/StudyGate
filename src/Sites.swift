import AppKit

private func row(_ elements: NSView...) -> NSStackView {
    let line = NSStackView(views: elements)
    line.orientation = .horizontal
    line.alignment = .centerY
    line.spacing = 8
    return line
}
private func separator() -> NSBox {
    let box = NSBox()
    box.boxType = .separator
    return box
}
private func countdown(_ end: Int) -> String {
    let n = max(0,end - Int(Date().timeIntervalSince1970))
    return n >= 3600 ? String(format:"%d:%02d:%02d",n/3600,n/60%60,n%60) : String(format:"%d:%02d",n/60,n%60)
}

final class Panel: NSViewController, NSTextFieldDelegate {
    var performAction: ((String,Int)->Void)?
    var sizeChanged: ((NSSize)->Void)?
    private let stack = NSStackView()
    private let mode = NSSwitch()
    private let subject = NSPopUpButton()
    private let duration = NSPopUpButton()
    private let hostname = NSTextField()
    private let minutes = NSTextField(string:"15")
    private let message = NSTextField(wrappingLabelWithString:"")
    private let active = NSTextField(labelWithString:"")
    private let clock = NSTextField(labelWithString:"")
    private let more = NSPopUpButton(frame:.zero,pullsDown:true)
    private let allow = NSButton()
    private var accessRows = [NSView]()
    private var customSite:NSView!
    private var customTime:NSView!
    private var timerRow:NSView!
    private var previousGrants = [String:Int]()
    private var lastState = ""
    private let times = [15,30,60,120,0]

    override func loadView() {
        view = NSView(frame:NSRect(x:0,y:0,width:316,height:250))
        stack.orientation = .vertical
        stack.detachesHiddenViews = true
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo:view.leadingAnchor,constant:16),
            stack.topAnchor.constraint(equalTo:view.topAnchor,constant:16),
            stack.widthAnchor.constraint(equalToConstant:284)
        ])
        func add(_ v:NSView) {
            stack.addArrangedSubview(v)
            v.widthAnchor.constraint(equalToConstant:284).isActive = true
        }
        let title = NSTextField(labelWithString:"Study mode")
        title.font = .preferredFont(forTextStyle:.headline)
        mode.target = self
        mode.action = #selector(toggleStudyMode)
        mode.setAccessibilityLabel("Study mode")
        add(row(title,NSView(),mode))
        message.textColor = .secondaryLabelColor
        message.font = .preferredFont(forTextStyle:.subheadline)
        add(message)
        active.lineBreakMode = .byTruncatingMiddle
        active.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        clock.font = .monospacedDigitSystemFont(ofSize:NSFont.systemFontSize,weight:.regular)
        timerRow = row(active,NSView(),clock)
        add(timerRow)
        subject.addItems(withTitles:["Practice","Computer science","One website"])
        subject.item(at:0)?.toolTip = "Codeforces, LeetCode and AtCoder"
        subject.item(at:1)?.toolTip = "Stack Overflow, GitHub and programming documentation"
        duration.addItems(withTitles:["15 minutes","30 minutes","1 hour","2 hours","Custom…"])
        for popup in [subject,duration] {
            popup.target = self
            popup.action = #selector(changeOptions)
            popup.widthAnchor.constraint(equalToConstant:172).isActive = true
        }
        subject.setAccessibilityLabel("Temporary access")
        duration.setAccessibilityLabel("Duration")
        hostname.placeholderString = "example.org"
        hostname.setAccessibilityLabel("Website hostname")
        hostname.delegate = self
        minutes.delegate = self
        minutes.setAccessibilityLabel("Minutes")
        minutes.widthAnchor.constraint(equalToConstant:80).isActive = true
        customSite = hostname
        customTime = row(NSView(),minutes,NSTextField(labelWithString:"minutes"))
        allow.title = "Request access…"
        allow.bezelStyle = .rounded
        allow.target = self
        allow.action = #selector(requestAccess)
        allow.toolTip = "Requires administrator approval"
        accessRows = [separator(),row(NSTextField(labelWithString:"Allow"),NSView(),subject),customSite,
                      row(NSTextField(labelWithString:"Duration"),NSView(),duration),customTime,row(NSView(),allow)]
        for v in accessRows {add(v)}
        add(separator())
        let websites = NSButton(title:"Websites…",target:self,action:#selector(showList))
        more.bezelStyle = .rounded
        more.setAccessibilityLabel("More options")
        more.widthAnchor.constraint(equalToConstant:51).isActive = true
        add(row(websites,NSView(),more))
        update(force:true)
    }
    private var chosenMinutes:Int {
        let n = times[duration.indexOfSelectedItem]
        return n == 0 ? Int(minutes.stringValue) ?? 0 : n
    }
    private var host:String {hostname.stringValue.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()}
    private func validate() {
        allow.isEnabled = networkStatus == "On" && (1...1440).contains(chosenMinutes) && (subject.indexOfSelectedItem != 2 || !host.isEmpty)
    }
    func controlTextDidChange(_ obj:Notification){validate()}
    @objc private func showList(){performAction?("sites",15)}
    @objc private func toggleStudyMode(){
        let key = mode.state == .on ? "on":"off"
        mode.state = requested ? .on:.off
        performAction?(key,15)
        update(force:true)
    }
    @objc private func changeOptions(){update(force:true)}
    @objc private func requestAccess(){
        let key = ["Practice","CS",host][subject.indexOfSelectedItem]
        let n = chosenMinutes
        duration.selectItem(at:0)
        minutes.stringValue = "15"
        performAction?(key,n)
        update(force:true)
    }
    @objc private func selectMenu(_ sender:NSMenuItem){
        if let key=sender.representedObject as? String {performAction?(key,15)}
    }
    private func populateMenu(_ grants:[String:Int]){
        more.removeAllItems()
        more.addItem(withTitle:"")
        more.item(at:0)?.image = NSImage(systemSymbolName:"ellipsis",accessibilityDescription:"More options")
        func option(_ title:String,_ key:String){
            let i=NSMenuItem(title:title,action:#selector(selectMenu(_:)),keyEquivalent:"")
            i.target=self;i.representedObject=key;more.menu?.addItem(i)
        }
        if !grants.isEmpty {option("End all exceptions…","Reset");more.menu?.addItem(.separator())}
        if requested {option("Turn off and quit…","stop")}
        option(requested ? "Quit menu and keep blocking":"Quit StudyGate","quit")
    }
    func update(force:Bool=false){
        guard isViewLoaded else{return}
        let state=networkStatus, grants=grantsNow()
        if let first=grants.min(by:{$0.value<$1.value}){
            let name = first.key=="CS" ? "Computer science":first.key
            active.stringValue = grants.count==1 ? name : "\(name) + \(grants.count-1)"
            clock.stringValue = countdown(first.value)
        }
        guard force || state != lastState || grants != previousGrants else{return}
        lastState=state;previousGrants=grants
        mode.state=requested ? .on:.off
        message.stringValue=state
        message.isHidden=state=="Off" || state=="On"
        timerRow.isHidden=grants.isEmpty || state != "On"
        for v in accessRows {v.isHidden=state != "On"}
        customSite.isHidden=state != "On" || subject.indexOfSelectedItem != 2
        customTime.isHidden=state != "On" || duration.indexOfSelectedItem != 4
        validate()
        populateMenu(grants)
        stack.layoutSubtreeIfNeeded()
        let size=NSSize(width:316,height:ceil(stack.fittingSize.height)+32)
        preferredContentSize=size
        sizeChanged?(size)
    }
}

final class Websites: NSViewController,NSTableViewDataSource,NSTableViewDelegate,NSSearchFieldDelegate {
    private struct Entry {
        let name:String,group:String,until:Int?
        var allowed:Bool {group=="Study" || until != nil}
    }
    private var entries=[Entry]()
    private let table=NSTableView()
    private let search=NSSearchField()
    private let tabs=NSSegmentedControl(labels:["Allowed","Locked"],trackingMode:.selectOne,target:nil,action:nil)
    private let groups = try! JSONDecoder().decode([String:[String]].self,from:Data(contentsOf:Bundle.main.url(forResource:"domains",withExtension:"json")!))
    private var oldGrants=[String:Int]()
    private let editButton=NSButton(title:"Edit…",target:nil,action:nil)
    private let removeButton=NSButton(title:"Remove…",target:nil,action:nil)
    private var selected:Entry? {entries.indices.contains(table.selectedRow) ? entries[table.selectedRow]:nil}
    private var stored:[String:String]=[:]
    private var lastFile:Data?
    private var file:Data? {FileManager.default.contents(atPath:base+"websites.json")}
    private func list(_ data:Data?)->[String:String]{
        if let data=data{return (try? JSONDecoder().decode([String:String].self,from:data)) ?? [:]}
        var map=[String:String]()
        for (key,names) in groups {for n in names{map[n]=key}}
        return map
    }
    func tableViewSelectionDidChange(_ notification:Notification){updateSelection()}
    private func updateSelection(){
        let name=selected?.name ?? ""
        editButton.isEnabled=stored[name] != nil && name != "polimi.it"
        removeButton.isEnabled=editButton.isEnabled
        let tip=name=="polimi.it" ? "Required for the startup connection check" : nil
        editButton.toolTip=tip;removeButton.toolTip=tip
    }
    private func inform(_ text:String){
        let a=NSAlert();a.messageText=text;a.runModal()
    }
    @objc private func addSite(){editor(nil)}
    @objc private func editSite(){if let e=selected,editButton.isEnabled{editor(e.name)}}
    @objc private func deleteSite(){
        guard let entry=selected,removeButton.isEnabled,let window=view.window else{return}
        let a=NSAlert()
        a.messageText="Remove "+entry.name+"?"
        a.informativeText="This removes the saved rule. A parent domain or an active timed exception can still allow access."
        a.addButton(withTitle:"Remove…");a.addButton(withTitle:"Cancel")
        a.beginSheetModal(for:window){[weak self] result in
            if result == .alertFirstButtonReturn{self?.save(entry.name,entry.name,"Remove")}
        }
    }
    static func normalize(_ value:String)->String?{
        let text=value.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        guard let url=URLComponents(string:text.contains("://") ? text:"https://"+text),
              ["http","https"].contains(url.scheme ?? ""),url.user==nil,url.password==nil,
              url.port==nil || url.port==443,let h=url.host,h.utf8.count<=253,
              h.range(of:#"^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}\z"#,options:.regularExpression) != nil else{return nil}
        return h
    }
    private func editor(_ old:String?,retry:String?=nil,group:String?=nil){
        guard let window=view.window else{return}
        let a=NSAlert()
        a.messageText=old==nil ? "Add website":"Edit website"
        a.informativeText="Paste a URL or enter a domain. The rule covers the entire domain and its subdomains. Changes require administrator approval."
        let field=NSTextField(string:retry ?? old ?? search.stringValue)
        field.placeholderString="example.org";field.setAccessibilityLabel("Website")
        let choice=NSPopUpButton()
        let keys=["Math","CS","Practice"]
        choice.addItems(withTitles:["Always allowed","Computer science timer","Practice timer"])
        choice.selectItem(at:keys.firstIndex(of:group ?? stored[old ?? ""] ?? "Math") ?? 0)
        choice.setAccessibilityLabel("Access rule")
        let fields=NSStackView(views:[field,choice])
        fields.orientation = .vertical;fields.alignment = .leading;fields.spacing=10
        for v in [field as NSView,choice as NSView]{v.widthAnchor.constraint(equalToConstant:300).isActive=true}
        fields.frame=NSRect(x:0,y:0,width:300,height:68)
        a.accessoryView=fields
        a.addButton(withTitle:old==nil ? "Add…":"Save…");a.addButton(withTitle:"Cancel")
        a.window.initialFirstResponder=field
        a.beginSheetModal(for:window){[weak self] result in
            guard let self=self,result == .alertFirstButtonReturn else{return}
            let input=field.stringValue,key=keys[choice.indexOfSelectedItem]
            DispatchQueue.main.async{
                guard let name=Self.normalize(input) else{
                    self.inform("Enter a valid website such as example.org.")
                    self.editor(old,retry:input,group:key);return
                }
                if name != old && self.stored[name] != nil{
                    self.inform(name+" is already listed. Select it and choose Edit.")
                    self.focus(name);return
                }
                if name==old && self.stored[name]==key{return}
                self.save(old ?? "-",name,key)
            }
        }
    }
    private func focus(_ name:String){
        search.stringValue=""
        for index in 0...1{
            tabs.selectedSegment=index;filter()
            if let i=entries.firstIndex(where:{$0.name==name}){
                table.selectRowIndexes(IndexSet(integer:i),byExtendingSelection:false)
                table.scrollRowToVisible(i);return
            }
        }
    }
    private func save(_ old:String,_ name:String,_ group:String){
        guard ["Math","CS","Practice","Remove"].contains(group),Self.normalize(name)==name,
            old=="-" || Self.normalize(old)==old else{return}
        let title=["Math":"Always allow","CS":"Use computer science timer for","Practice":"Use practice timer for","Remove":"Remove the rule for"][group]!
        let prompt=title+" "+name+(old != "-" && old != name ? " replacing "+old:"")
        let script="do shell script \"/Library/StudyGate/gate website "+old+" "+name+" "+group+"\" with prompt \""+prompt+"\" with administrator privileges"
        var error:NSDictionary?
        guard let auth=NSAppleScript(source:script) else{return}
        auth.executeAndReturnError(&error)
        if let e=error{
            if e["NSAppleScriptErrorNumber"] as? Int != -128 {inform(e["NSAppleScriptErrorMessage"] as? String ?? "Could not save this rule.")}
            return
        }
        filter()
        if group != "Remove" {focus(name)}
    }
    override func loadView(){
        view=NSView(frame:NSRect(x:0,y:0,width:540,height:460))
        tabs.selectedSegment=0;tabs.target=self;tabs.action=#selector(filter)
        search.delegate=self;search.placeholderString="Search sites or groups"
        search.widthAnchor.constraint(equalToConstant:206).isActive=true
        let header=row(tabs,NSView(),search)
        let addButton=NSButton(title:"Add website…",target:self,action:#selector(addSite))
        editButton.target=self;editButton.action=#selector(editSite)
        removeButton.target=self;removeButton.action=#selector(deleteSite)
        table.target=self;table.doubleAction=#selector(editSite)
        let actions=row(addButton,editButton,NSView(),removeButton)
        for (name,width) in [("Website",260),("Group",100),("Access",110)] {
            let column=NSTableColumn(identifier:NSUserInterfaceItemIdentifier(name))
            column.title=name;column.width=CGFloat(width);column.minWidth=80
            table.addTableColumn(column)
        }
        table.style = .inset
        table.usesAlternatingRowBackgroundColors=true
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.delegate=self;table.dataSource=self
        let scroll=NSScrollView()
        scroll.hasVerticalScroller=true;scroll.documentView=table
        let footer=NSTextField(wrappingLabelWithString:"Groups include subdomains. One-site approvals cover the exact hostname.")
        footer.textColor = .secondaryLabelColor
        footer.font = .preferredFont(forTextStyle:.subheadline)
        for v in [header,scroll,actions,footer]{
            v.translatesAutoresizingMaskIntoConstraints=false;view.addSubview(v)
            v.leadingAnchor.constraint(equalTo:view.leadingAnchor,constant:16).isActive=true
            v.trailingAnchor.constraint(equalTo:view.trailingAnchor,constant:-16).isActive=true
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo:view.topAnchor,constant:16),
            scroll.topAnchor.constraint(equalTo:header.bottomAnchor,constant:12),
            actions.topAnchor.constraint(equalTo:scroll.bottomAnchor,constant:10),
            footer.topAnchor.constraint(equalTo:actions.bottomAnchor,constant:10),
            footer.bottomAnchor.constraint(equalTo:view.bottomAnchor,constant:-14)
        ])
        filter()
    }
    func controlTextDidChange(_ obj:Notification){filter()}
    func refresh(){if isViewLoaded && (oldGrants != grantsNow() || lastFile != file){filter()}}
    @objc func filter(){
        let grants=grantsNow()
        oldGrants=grants
        var all=[Entry]()
        let previouslySelected=selected?.name
        lastFile=file;stored=list(lastFile)
        for (name,key) in stored {
            let t=max(grants[name] ?? 0,grants[key] ?? 0)
            all.append(Entry(name:name,group:key=="Math" ? "Study":key,until:t==0 || key=="Math" ? nil:t))
        }
        let known=Set(all.map{$0.name})
        for (name,t) in grants where name.contains(".") && !known.contains(name){all.append(Entry(name:name,group:"Exact",until:t))}
        let count=all.filter{$0.allowed}.count
        tabs.setLabel("Allowed (\(count))",forSegment:0)
        tabs.setLabel("Locked (\(all.count-count))",forSegment:1)
        let q=search.stringValue
        entries=all.filter{$0.allowed == (tabs.selectedSegment==0) && (q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) || $0.group.localizedCaseInsensitiveContains(q) || ($0.group=="CS" && "Computer science".localizedCaseInsensitiveContains(q)))}.sorted{$0.name<$1.name}
        table.reloadData()
        if let i=entries.firstIndex(where:{$0.name==previouslySelected}){table.selectRowIndexes(IndexSet(integer:i),byExtendingSelection:false)}
        else{table.deselectAll(nil)}
        updateSelection()
    }
    func numberOfRows(in tableView:NSTableView)->Int {entries.count}
    func tableView(_ tableView:NSTableView,viewFor column:NSTableColumn?,row:Int)->NSView?{
        guard let id=column?.identifier else{return nil}
        let e=entries[row]
        let label=tableView.makeView(withIdentifier:id,owner:nil) as? NSTextField ?? NSTextField(labelWithString:"")
        label.identifier=id
        switch id.rawValue {
        case "Website":label.stringValue=e.name
        case "Group":label.stringValue=e.group
        default:
            if let t=e.until{label.stringValue="Until "+DateFormatter.localizedString(from:Date(timeIntervalSince1970:Double(t)),dateStyle:.none,timeStyle:.short)}
            else{label.stringValue=e.allowed ? "Always":"Locked"}
        }
        label.lineBreakMode = .byTruncatingMiddle;label.toolTip=label.stringValue
        return label
    }
}
