#!/bin/bash
set -eu
cd "$(dirname "$0")"
out="$(cd .. && pwd)"
account="${1:-$(id -un)}"
[[ "$account" =~ ^[a-zA-Z_][a-zA-Z0-9._-]*$ ]] || exit 1
target=$(id -u "$account")
if [[ "$target" -lt 501 || " $(id -Gn "$account") " == *" admin "* ]]; then
 echo "Select a standard non-administrator account." >&2
 exit 1
fi
w="$(mktemp -d)"
root="$w/root"
lib="$root/Library/StudyGate"
app="$root/Applications/StudyGate.app"
mkdir -p "$lib" "$root/Library/LaunchDaemons" "$app/Contents/MacOS" "$w/scripts"
export CGO_ENABLED=0 GOPROXY=off
go test -v
go build -trimpath -o "$lib/gate" .
render() {
 sed -e "s/__ACCOUNT__/$account/g" -e "s/__UID__/$target/g" "$1" > "$2"
}
render menu.swift "$w/menu.swift"
swiftc -module-cache-path "${SWIFT_CACHE:-$w/cache}" "$w/menu.swift" -o "$app/Contents/MacOS/StudyGate"
render firewall "$lib/firewall"
render rules "$lib/rules"
/sbin/pfctl -n -a com.apple/000.StudyGate -f "$lib/rules"
chmod 755 "$lib/firewall"
render preinstall "$w/scripts/preinstall"
cp postinstall "$w/scripts/"
chmod 755 "$w/scripts/"*
python3 - "$root" <<'PY'
import plistlib,sys,pathlib
root=pathlib.Path(sys.argv[1])
def write(p,d):
 (root/p).write_bytes(plistlib.dumps(d))
write('Applications/StudyGate.app/Contents/Info.plist',dict(CFBundleName='StudyGate',CFBundleIdentifier='local.studygate.menu',CFBundleExecutable='StudyGate',CFBundleVersion='1',CFBundleShortVersionString='1.0',CFBundlePackageType='APPL',LSUIElement=True))
for name,args in [('proxy',['/Library/StudyGate/gate','serve']),('firewall',['/Library/StudyGate/firewall','boot'])]:
 label='local.studygate.'+name
 d=dict(Label=label,ProgramArguments=args,RunAtLoad=True)
 if name=='proxy':d.update(UserName='_www',KeepAlive=True,ThrottleInterval=10)
 write('Library/LaunchDaemons/'+label+'.plist',d)
PY
codesign --force -s - "$app"
codesign --verify --strict "$app"
pkgbuild --analyze --root "$root" "$w/component.plist"
pkgbuild --root "$root" --ownership recommended --component-plist "$w/component.plist" --identifier local.studygate.mac --install-location / --scripts "$w/scripts" --version 1 "$out/StudyGate.pkg"
pkgutil --payload-files "$out/StudyGate.pkg"
