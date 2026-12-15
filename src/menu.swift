import Cocoa
let base = "/Library/StudyGate/"
let fm = FileManager.default
final class Menu: NSObject, NSMenuDelegate {
 let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
 let menu = NSMenu()
 override init() {
  super.init()
  item.button?.title = "Study"
  menu.delegate = self
  item.menu = menu
  refresh()
  Timer.scheduledTimer(withTimeInterval: 5, repeats:true) { _ in self.refresh() }
 }
 var installed:Bool { fm.fileExists(atPath:base+"gate") }
 var on:Bool { fm.fileExists(atPath:"/var/run/studygate.active") }
 var grants:[String:Int] {
  guard let d = fm.contents(atPath:base+"grants.json"),let g = try? JSONDecoder().decode([String:Int].self,from:d) else{return [:]}
  return g.filter{$0.value > Int(Date().timeIntervalSince1970)}
 }
 func refresh(){
  let remaining = grants.values.min().map { max(0,($0-Int(Date().timeIntervalSince1970)+59)/60) }
  item.button?.title = "Study · " + (on ? "Math" : "Off") + (remaining.map{" · \($0)m"} ?? "")
 }
 func row(_ title:String,_ command:String=""){
  let i=menu.addItem(withTitle:title,action:command.isEmpty ? nil : #selector(act(_:)),keyEquivalent:"")
  i.target=self;i.representedObject=command
 }
 func menuNeedsUpdate(_ menu:NSMenu){
  menu.removeAllItems()
  row(installed ? (on ? "Math · firewall requested" : "Firewall off · browser only") : "Preview · install the package first")
  for (name,t) in grants.sorted(by:{$0.value<$1.value}) {
   row("\(name) ends at "+DateFormatter.localizedString(from:Date(timeIntervalSince1970:Double(t)),dateStyle:.none,timeStyle:.short))
  }
  row("Open study browser", "browser")
  menu.addItem(.separator())
  row("Administrator approval · 2 hours")
  row("CS · Stack Overflow, GitHub & docs","CS")
  row("Practice · Codeforces, LeetCode & AtCoder","Practice")
  row("Allow one hostname…","custom")
  row("End all exceptions","Reset")
  menu.addItem(.separator())
  row(on ? "Turn off firewall…" : "Enable firewall for this account…", on ? "off":"on")
  row("Quit menu only","quit")
 }
 func alert(_ title:String,_ detail:String){
  let a=NSAlert();a.messageText=title;a.informativeText=detail;a.runModal()
 }
 @objc func act(_ i:NSMenuItem){
  NSApp.activate(ignoringOtherApps:true)
  guard var cmd=i.representedObject as? String else{return}
  if cmd=="quit"{NSApp.terminate(nil);return}
  guard installed,NSUserName()=="__ACCOUNT__" else{alert("Setup required","Install StudyGate.pkg and open the menu from the configured study account.");return}
  if cmd=="browser"{
   let p=Process();p.executableURL=URL(fileURLWithPath:"/usr/bin/open")
   p.arguments=["-na","/Applications/Brave Browser.app","--args","--user-data-dir="+NSHomeDirectory()+"/Library/Application Support/StudyGate/Brave","--proxy-server=http://127.0.0.1:18742","--disable-quic","--disable-features=EncryptedClientHello","--no-first-run","https://www.polimi.it/"]
   do{try p.run()}catch{alert("Browser failed",error.localizedDescription)};return
  }
  if cmd=="custom" {
   let a=NSAlert();a.messageText="Allow one hostname for two hours";a.informativeText="Enter the exact hostname without a URL path. This grants access to the whole host."
   let field=NSTextField(frame:NSRect(x:0,y:0,width:300,height:24));field.placeholderString="course.example.edu";a.accessoryView=field;a.addButton(withTitle:"Continue");a.addButton(withTitle:"Cancel")
   guard a.runModal() == .alertFirstButtonReturn else{return}
   cmd=field.stringValue.lowercased()
   guard cmd.range(of:"^[a-z0-9.-]+[.][a-z]{2,63}\\z",options:.regularExpression) != nil,cmd.utf8.count<=253 else{alert("Invalid hostname","Use a hostname such as course.example.edu.");return}
  }
  let firewall=cmd=="on" || cmd=="off"
  if cmd=="on" {
   let a=NSAlert();a.messageText="Restrict this account across apps?"
   a.informativeText="Save work and test the study browser first. Direct TCP and UDP connections may stop, including chat, sync, VPN and other browsers. Restrictions persist after reboot. Keep administrator access for recovery."
   a.addButton(withTitle:"Cancel");a.addButton(withTitle:"Enable")
   guard a.runModal() == .alertSecondButtonReturn else{return}
  }
  let op=firewall ? "firewall " : "gate grant "
  let prompt=firewall ? "Turn StudyGate firewall "+cmd : (cmd=="Reset" ? "End all study exceptions" : "Allow "+cmd+" for two hours")
  let script="do shell script \""+base+op+cmd+"\" with prompt \""+prompt+"\" with administrator privileges"
  var e:NSDictionary?
  NSAppleScript(source:script)?.executeAndReturnError(&e)
  if let error=e{alert("No confirmed change",error.description)}
  refresh()
 }
}
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
let menu=Menu()
app.run()
