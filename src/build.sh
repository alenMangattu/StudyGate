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
trap 'rm -rf "$w"' EXIT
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
render menu.swift "$w/main.swift"
mkdir -p "$app/Contents/Resources"
cp domains.json "$app/Contents/Resources/"
bash icon.sh "$app/Contents/Resources/StudyGate.icns"
swiftc -module-cache-path "${SWIFT_CACHE:-$w/cache}" Proxy.swift -o "$lib/proxyctl"
"$lib/proxyctl" test
swiftc -module-cache-path "${SWIFT_CACHE:-$w/cache}" "$w/main.swift" Sites.swift -o "$app/Contents/MacOS/StudyGate"
render firewall "$lib/firewall"
render rules "$lib/rules"
/sbin/pfctl -n -a com.apple/000.StudyGate -f "$lib/rules"
chmod 755 "$lib/firewall"
render preinstall "$w/scripts/preinstall"
render postinstall "$w/scripts/postinstall"
chmod 755 "$w/scripts/"*
python3 - "$root" <<'PY'
import plistlib,sys,pathlib
root=pathlib.Path(sys.argv[1])
def write(p,d):
 (root/p).write_bytes(plistlib.dumps(d))
write('Applications/StudyGate.app/Contents/Info.plist',dict(CFBundleName='StudyGate',CFBundleIdentifier='local.studygate.menu',CFBundleExecutable='StudyGate',CFBundleIconFile='StudyGate.icns',CFBundleVersion='8',CFBundleShortVersionString='8.0',CFBundlePackageType='APPL',LSUIElement=True))
for name,args in [('proxy',['/Library/StudyGate/gate','serve']),('firewall',['/Library/StudyGate/firewall','tick'])]:
 label='local.studygate.'+name
 d=dict(Label=label,ProgramArguments=args,RunAtLoad=True)
 if name=='proxy':d.update(UserName='_www',KeepAlive=True,ThrottleInterval=10)
 else:d.update(StartInterval=5,ThrottleInterval=3)
 write('Library/LaunchDaemons/'+label+'.plist',d)
PY
codesign --force -s - "$app"
codesign --verify --strict "$app"
pkgbuild --analyze --root "$root" "$w/component.plist"
pkgbuild --root "$root" --ownership recommended --component-plist "$w/component.plist" --identifier local.studygate.mac --install-location / --scripts "$w/scripts" --version 8 "$out/StudyGate-8.pkg"
pkgutil --payload-files "$out/StudyGate-8.pkg"
