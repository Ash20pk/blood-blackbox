# Causes the crash five times under load and replays every one: bash hunt.sh ./shop ./blackbox (needs ab)
APP=$1; BX=$2; mkdir -p hunt; cp "$(dirname "$0")/prices.txt" hunt/; cd hunt; rm -f shop.box*
for c in 1 2 3 4 5; do
 $APP 8124 4 > srv.txt 2>&1 & P=$!; sleep 0.4; r=0; t0=$(date +%s)
 while kill -0 $P 2>/dev/null && [ $(( $(date +%s) - t0 )) -lt 12 ]; do r=$((r+1)); curl -s -m 2 localhost:8124/refill/200 >/dev/null; ab -q -k -r -s 2 -n 2000 -c 32 http://127.0.0.1:8124/buy/5 >/dev/null 2>&1; done
 if kill -0 $P 2>/dev/null; then kill $P; echo "crash $c: none in $r rounds"; else echo "crash $c after $r sell-outs: $(grep -m1 trap srv.txt)"; fi
 sleep 0.05
done
$BX list
echo "== replay all"; $BX replay $APP > o.txt; echo "exit $?"; grep -E '^[A-Z]' o.txt | cut -d' ' -f1-2 | sort | uniq -c
echo "== with the fix"; SHOP_FIXED=1 $BX replay $APP > o2.txt; echo "exit $?"; grep -E '^[A-Z]' o2.txt | cut -d' ' -f1 | sort | uniq -c
F=$(ls shop.box*crash* | head -1); echo "== 100 times"; for i in $(seq 100); do $BX replay $APP $F | grep -v '0x' | (md5 2>/dev/null || md5sum); done | sort | uniq -c
$BX show $F | cut -c1-150
