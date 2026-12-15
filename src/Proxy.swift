import Foundation
import SystemConfiguration

typealias Settings = [String:Any]
let path=URL(fileURLWithPath:"/Library/StudyGate/previous-proxies.plist")
let managed:Settings=["ProxyAutoDiscoveryEnable":0,"HTTPEnable":1,"HTTPProxy":"127.0.0.1","HTTPPort":18742,"HTTPSEnable":1,"HTTPSProxy":"127.0.0.1","HTTPSPort":18742]
let incompatible=["ProxyAutoConfigEnable","SOCKSEnable","HTTPEnable","HTTPSEnable"]
func fail(_ s:String)->Never{FileHandle.standardError.write(Data((s+"\n").utf8));exit(1)}
func ours(_ d:Settings)->Bool{(managed as NSDictionary).isEqual(to:d.filter{managed[$0.key] != nil})}
func restore(_ d:Settings,_ old:Settings)->Settings{
 var result=d
 if (d["ProxyAutoDiscoveryEnable"] as? NSNumber)?.intValue==0{result["ProxyAutoDiscoveryEnable"]=old["ProxyAutoDiscoveryEnable"]}
 for proto in ["HTTP","HTTPS"] where d[proto+"Proxy"] as? String=="127.0.0.1" && d[proto+"Port"] as? Int==18742 {
  for suffix in ["Proxy","Enable","Port"]{let k=proto+suffix;result[k]=old[k]}
 }
 return result
}
let action=CommandLine.arguments.last!
if action=="test"{
 let prior:Settings=["ProxyAutoDiscoveryEnable":1,"ExceptionsList":["*.local"],"HTTPEnable":0,"HTTPPort":8899]
 let active=prior.merging(managed){_,b in b}
 precondition(ours(active) && (restore(active,prior) as NSDictionary).isEqual(to:prior))
 var changed=active;changed["HTTPSProxy"]="example.org"
 precondition(restore(changed,prior)["HTTPSProxy"] as? String=="example.org")
 print("Proxy set and restore tests passed");exit(0)
}
guard let prefs=SCPreferencesCreate(nil,"StudyGate" as CFString,nil) else{fail("Cannot read network preferences")}
let check=action=="check"
if !check {
 guard getuid()==0,["apply","restore"].contains(action),SCPreferencesLock(prefs,true) else{fail("Network preference lock unavailable")}
 SCPreferencesSynchronize(prefs)
}
guard let set=SCNetworkSetCopyCurrent(prefs),let enabled=SCNetworkSetCopyServices(set) as? [SCNetworkService],let all=SCNetworkServiceCopyAll(prefs) as? [SCNetworkService] else{fail("No network configuration")}
let ids=Set(enabled.filter{SCNetworkServiceGetEnabled($0)}.map{SCNetworkServiceGetServiceID($0)! as String})
var saved:[String:Settings]=[:]
if FileManager.default.fileExists(atPath:path.path){
 guard let data=try? Data(contentsOf:path),let original=(try? PropertyListSerialization.propertyList(from:data,format:nil)) as? [String:Settings] else{fail("Cannot read proxy backup")}
 saved=original
}
var updates:[(SCNetworkProtocol,Settings)]=[]
var count=0
for service in all {
 guard let id=SCNetworkServiceGetServiceID(service) as String?,let proto=SCNetworkServiceCopyProtocol(service,kSCNetworkProtocolTypeProxies),SCNetworkProtocolGetEnabled(proto) else{continue}
 let d=SCNetworkProtocolGetConfiguration(proto) as? Settings ?? [:]
 if action=="restore" {
  if let old=saved[id],!(d as NSDictionary).isEqual(to:restore(d,old)){updates.append((proto,restore(d,old)))}
 }else if ids.contains(id) {
  count+=1
  if ours(d) && saved[id] != nil {continue}
  if incompatible.contains(where:{(d[$0] as? NSNumber)?.boolValue==true}) {fail("Existing proxy or auto-configuration detected. No settings overwritten.")}
  if saved[id]==nil {saved[id]=d.filter{managed[$0.key] != nil}}
  updates.append((proto,d.merging(managed){_,b in b}))
 }
}
if action != "restore" && count==0 {fail("No eligible network service")}
if check{print("Eligible network services: \(count)");exit(0)}
if action=="apply" && !updates.isEmpty {
 let data=try PropertyListSerialization.data(fromPropertyList:saved,format:.binary,options:0)
 try data.write(to:path,options:.atomic)
}
for (proto,d) in updates{guard SCNetworkProtocolSetConfiguration(proto,d as CFDictionary) else{fail("Could not stage proxy change")}}
if !updates.isEmpty {
 guard SCPreferencesCommitChanges(prefs),SCPreferencesApplyChanges(prefs) else{fail("Could not apply proxy changes")}
}
if action=="restore" && !saved.isEmpty{try FileManager.default.removeItem(at:path)}
SCPreferencesUnlock(prefs)
