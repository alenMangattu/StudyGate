import Cocoa
let base = "/Library/StudyGate/"
let fm = FileManager.default
func has(_ name:String)->Bool {fm.fileExists(atPath:base+name)}
var requested:Bool {has("enabled") || has("requests/start") || has("previous-proxies.plist")}
var networkStatus:String {
 if requested && has("startup-error"){return "Waiting for network"}
 if !requested{return has("startup-error") ? "Start failed · check connection" : "Off"}
 guard let attrs=try? fm.attributesOfItem(atPath:"/var/run/studygate.active"),let d=attrs[.modificationDate] as? Date,Date().timeIntervalSince(d)<18 else{return "Starting · check network"}
 return "On"
}
func grantsNow()->[String:Int] {
 guard let data=fm.contents(atPath:base+"grants.json"),let g=try? JSONDecoder().decode([String:Int].self,from:data) else{return [:]}
 return g.filter{$0.value>Int(Date().timeIntervalSince1970)}
}
final class Menu: NSObject, NSApplicationDelegate, NSPopoverDelegate {
 let item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
 let popup=NSPopover()
 let host=Panel()
 let websites=Websites()
 var sites:NSWindow?
 var previousStatus=""
 func showSites(){
  if sites==nil{
   let w=NSWindow(contentViewController:websites)
   w.title="Websites";w.isReleasedWhenClosed=false
   w.setContentSize(NSSize(width:540,height:460));w.contentMinSize=NSSize(width:495,height:310)
   w.center();w.setFrameAutosaveName("StudyGateWebsites");sites=w
  }
  websites.filter()
  NSApp.activate(ignoringOtherApps:true)
  sites?.makeKeyAndOrderFront(nil)
 }
 func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{ showSites();return true }
 override init(){
  super.init()
  item.button?.target=self;item.button?.action=#selector(toggle)
  popup.behavior = .transient
  popup.delegate=self
  host.performAction={[weak self] key,minutes in self?.act(key,minutes)}
  popup.contentViewController=host
  host.sizeChanged={[weak self] size in self?.popup.contentSize=size}
  refresh()
  Timer.scheduledTimer(withTimeInterval:1,repeats:true){_ in self.refresh()}
 }
 @objc func toggle(){
  guard let b=item.button else{return}
  if popup.isShown {popup.performClose(nil);return}
  _=host.view
  host.update(force:true)
  popup.contentSize=host.preferredContentSize
  NSApp.activate(ignoringOtherApps:true)
  popup.show(relativeTo:b.bounds,of:b,preferredEdge:.minY)
 }
 func refresh(){
  let status=networkStatus
  if previousStatus != status {
   previousStatus=status
   let icon=NSImage(systemSymbolName:status=="On" ? "book.closed.fill":"book.closed",accessibilityDescription:"StudyGate")
   icon?.isTemplate=true;item.button?.image=icon
   item.button?.toolTip="StudyGate · "+status
  }
  if popup.isShown{host.update()}
  if sites?.isVisible==true{websites.refresh()}
 }
 func alert(_ title:String,_ detail:String){
  let a=NSAlert();a.messageText=title;a.informativeText=detail;a.runModal()
 }
 func act(_ key:String,_ minutes:Int){
  NSApp.activate(ignoringOtherApps:true)
  popup.performClose(nil)
  if key=="sites"{showSites();return}
  if key=="quit"{NSApp.terminate(nil);return}
  guard has("requests"),NSUserName()=="__ACCOUNT__" else{alert("Setup required","Install StudyGate 8 and open it from the study account.");return}
  if key=="on"{
   guard !requested else{return}
   let a=NSAlert();a.messageText="Enable study mode?"
   a.informativeText="Direct connections may stop. Shared network proxies apply while you are the active user. You will need an administrator to turn study mode off."
   a.addButton(withTitle:"Enable");a.addButton(withTitle:"Cancel")
   guard a.runModal() == .alertFirstButtonReturn else{return}
   do{try Data().write(to:URL(fileURLWithPath:base+"requests/start"),options:.atomic)}
   catch{alert("Could not request study mode",error.localizedDescription)}
   refresh();return
  }
  let stop=key=="stop" || key=="off"
  guard stop || key=="Reset" || key=="CS" || key=="Practice" || (key.utf8.count<=253 && key.range(of:#"^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}\z"#,options:.regularExpression) != nil) else{alert("Enter a hostname","For example, codeforces.com without a path.");return}
  guard (1...1440).contains(minutes) else{alert("Invalid duration","Choose 1 to 1440 minutes.");return}
  let op=stop ? "firewall off" : "gate grant \(key) \(minutes)"
  let prompt=stop ? "Disable study mode and restore network settings" : (key=="Reset" ? "End all exceptions" : "Allow \(key) for \(minutes) minutes")
  let script="do shell script \""+base+op+"\" with prompt \""+prompt+"\" with administrator privileges"
  var e:NSDictionary?
  guard let authorization=NSAppleScript(source:script) else{return}
  authorization.executeAndReturnError(&e)
  if let error=e{
   if error["NSAppleScriptErrorNumber"] as? Int != -128 {alert("Change failed",error["NSAppleScriptErrorMessage"] as? String ?? error.description)}
   return
  }
  refresh()
  if key=="stop" && !requested {NSApp.terminate(nil)}
 }
}
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
let mainMenu=NSMenu()
let edit=NSMenu(title:"Edit")
for (title,selector,key) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
 edit.addItem(withTitle:title,action:NSSelectorFromString(selector),keyEquivalent:key)
}
let appMenu=NSMenu(title:"StudyGate")
appMenu.addItem(withTitle:"Close Window",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
for submenu in [appMenu,edit]{
 let entry=NSMenuItem()
 entry.submenu=submenu
 mainMenu.addItem(entry)
}
app.mainMenu=mainMenu
let menu=Menu()
app.delegate=menu
if !CommandLine.arguments.contains("--login"){DispatchQueue.main.async {menu.showSites()}}
app.run()
