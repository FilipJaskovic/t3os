# Runs on the installed box. Prints memory at rest, with a browser, and in a build.
export PATH="$HOME/.local/bin:$HOME/.bun/bin:$PATH"
mem() { free -m | awk -v l="$1" '/^Mem/{t=$2;u=$3;a=$7} /^Swap/{s=$3} END{printf "MEM %-28s total=%d used=%d available=%d swap_used=%d\n",l,t,u,a,s}'; }
echo "cpus=$(nproc) avx=$(grep -cw avx /proc/cpuinfo) avx2=$(grep -cw avx2 /proc/cpuinfo) $(grep -m1 'model name' /proc/cpuinfo)"
swapon --show
for c in claude codex t3 node bun python3 google-chrome; do
  out=$(timeout 40 "$c" --version 2>&1 </dev/null | head -n 1); echo "TOOL $c: ${out:-no output} (exit ${PIPESTATUS[0]})"
done
sleep 20; mem idle
ps axo rss,comm --sort=-rss | awk 'NR>1{m[$2]+=$1} END{for(k in m) if(m[k]>25000) printf "  %5d MB %s\n",m[k]/1024,k}' | sort -rn | head -12
systemctl --user reset-failed probe-chrome 2>/dev/null
systemd-run --user -q --unit=probe-chrome -E DISPLAY=:99 google-chrome --no-first-run --user-data-dir=/tmp/probe https://github.com/pingdotgg/t3os
sleep 30; mem "browser, 1 tab"; echo "chrome: $(systemctl --user is-active probe-chrome)"
for u in https://en.wikipedia.org/wiki/Linux https://react.dev https://www.youtube.com https://ubuntu.com; do
  DISPLAY=:99 timeout 20 google-chrome --user-data-dir=/tmp/probe "$u" >/dev/null 2>&1; sleep 3
done
sleep 15; mem "browser, 5 tabs"
rm -rf ~/Code/probe-app; mkdir -p ~/Code && cd ~/Code
start=$SECONDS
(timeout 200 npm create -y vite@latest probe-app -- --template react-ts </dev/null && cd probe-app && timeout 200 npm install) >/tmp/npm.log 2>&1; echo "npm install: exit $? after $((SECONDS - start)) s"
mem "browser + installed app"
start=$SECONDS; (cd probe-app && timeout 300 npm run build) >/tmp/build.log 2>&1 & b=$!
low=999999; while kill -0 $b 2>/dev/null; do a=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo); ((a < low)) && low=$a; sleep 0.5; done
wait $b; echo "build with browser open: exit $? after $((SECONDS - start)) s, lowest available ${low} MB"
systemctl --user stop probe-chrome; sleep 4; mem "browser closed"
echo "t3code: $(systemctl --user is-active t3code.service)"
echo "OOM kills: $(journalctl -b all --no-pager 2>/dev/null | grep -ciE 'out of memory: killed|oom-kill:')"
journalctl -b all --no-pager 2>/dev/null | grep 't3os-firstboot.service: Consumed' | sed 's/.*: Consumed/first boot: Consumed/'
