#!/bin/bash
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd /Library/StudyGate
/usr/bin/python3 -I - <<'PY'
import json, pathlib, subprocess, sys
hosts='spotify.com scdn.co spotifycdn.com spotifycdn.net spotify.net'.split()
policy=pathlib.Path('websites.json')
def sites():
    return json.loads(policy.read_text()) if policy.exists() else {}
current=sites()
commands=[]
for host in hosts:
    if current.get(host) == 'Math':
        continue
    old=host if host in current else '-'
    commands.append('/Library/StudyGate/gate website '+old+' '+host+' Math')
if commands:
    print('Always allow Spotify for all apps on '+', '.join(hosts), flush=True)
    script='do shell script "'+' && '.join(commands)+'" with prompt "Allow Spotify websites and playback in StudyGate for all apps" with administrator privileges'
    if subprocess.run(['/usr/bin/osascript','-e',script]).returncode:
        sys.exit('Approval cancelled or failed. You can run this again.')
saved=sites()
if any(saved.get(host)!='Math' for host in hosts):
    sys.exit('Could not verify every rule.')
print('Verified all five Spotify rules. Reopen Spotify.')
PY
