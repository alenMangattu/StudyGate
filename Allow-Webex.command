#!/bin/bash
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd /Library/StudyGate
/usr/bin/python3 -I - <<'PY'
import json
from pathlib import Path
import subprocess
import sys

hosts = """
webex.com wbx2.com ciscospark.com webexapis.com webexcontent.com
id.cisco.com idbroker.cisco.com
""".split()
policy = Path("websites.json")

def sites():
    if policy.exists():
        return json.loads(policy.read_text())
    resource = Path("/Applications/StudyGate.app/Contents/Resources/domains.json")
    return {name: group for group, names in json.loads(resource.read_text()).items()
            for name in names}

current = sites()
commands = []
for host in hosts:
    if current.get(host) == "Math":
        continue
    old = host if host in current else "-"
    commands.append("/Library/StudyGate/gate website " + old + " " + host + " Math")

if commands:
    print("Always allow for all apps:", ", ".join(hosts), flush=True)
    script = ('do shell script "' + ' && '.join(commands) +
              '" with prompt "Allow Webex meetings, shared Webex services and Cisco sign-in in StudyGate for all apps" with administrator privileges')
    if subprocess.run(["/usr/bin/osascript", "-e", script]).returncode:
        sys.exit("Approval cancelled or one or more rules failed. Rerun to finish.")

saved = sites()
if any(saved.get(host) != "Math" for host in hosts):
    sys.exit("Could not verify every rule.")
print("Webex rules verified. Reopen your Polimi meeting link.")
PY
