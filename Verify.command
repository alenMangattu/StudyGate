#!/bin/bash
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd /Library/StudyGate || exit 1
echo "StudyGate network check for $(id -un)"
pkgutil --pkg-info local.studygate.mac | grep version
if [ ! -f enabled ];then echo 'Study mode is off.';exit 1;fi
if [ -e trial ]; then echo "Trial ends $(date -r "$(cat trial)")";fi
echo 'The proxy must be 127.0.0.1 on port 18742.'
scutil --proxy | grep -E 'HTTP(S)?(Proxy|Port|Enable)'
if ! scutil --proxy | grep -q 'HTTPSProxy : 127.0.0.1';then echo 'System HTTPS proxy not detected.';exit 1;fi
check(){
 curl -q --max-time 6 --connect-timeout 4 --silent -o /dev/null --write-out "%{http_connect}/%{http_code}" "$@" || true
}
p=http://127.0.0.1:18742
study=$(check --noproxy '' --proxy "$p" https://www.polimi.it/)
practice=$(check --noproxy '' --proxy "$p" https://codeforces.com/)
cs=$(check --noproxy '' --proxy "$p" https://stackoverflow.com/)
direct=$(check --noproxy '*' https://codeforces.com/)
echo "Polimi through StudyGate        $study"
echo "Codeforces through StudyGate    $practice"
echo "Stack Overflow through StudyGate $cs"
echo "Codeforces direct               $direct"
if [[ $study == 200/[23]* && $practice == 403/000 && $cs == 403/000 && $direct == 000/000 ]];then
 echo "Default policy checks passed. Also open fresh pages in Safari."
else
 echo "Default policy not confirmed. Check active exceptions and network connectivity."
 exit 1
fi
