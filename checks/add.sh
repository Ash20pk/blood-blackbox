# Puts Blackbox into the apps in checks/apps with `blackbox add`, breaks them, and replays the breakage:
# bash checks/add.sh ./blackbox (needs git, curl, sqlite3; BLOOD names the compiler if it isn't on the PATH)
X=$(realpath "$1"); R=$(cd "$(dirname "$0")/.." && pwd); W=$(mktemp -d); B=${BLOOD:-blood}; cd "$W"
bad=0; ok() { if [ "$1" = "$2" ]; then echo "ok    $3"; else echo "WRONG $3: wanted $1, got $2"; bad=1; fi; }
up() { for _ in $(seq 100); do curl -s -o /dev/null "localhost:$1/" && return; sleep 0.1; done; echo "WRONG nothing answers on port $1"; cat out.txt; exit 1; }
# This version, as the package an app would download.
git clone -q "$R" pkg; git -C pkg tag now; export BLOOD_PKG_ALLOW_LOCAL=1
for a in ledger split; do
  cp -R "$R/checks/apps/$a" $a; cd $a
  $B pkg lock > lock.txt 2>&1 && $B pkg fetch >> lock.txt 2>&1 || cat lock.txt
  cp src/main.blood before; "$X" add --dry-run --from "file://$W/pkg@now" . > add.txt; ok 0 $? "$a: add --dry-run"; cmp -s before src/main.blood; ok 0 $? "$a: which changes nothing"
  "$X" add --from "file://$W/pkg@now" . > add.txt; ok 0 $? "$a: add" ; [ $? = 0 ] || cat add.txt
  $B build $a.main --release -o app > build.txt 2>&1; ok 0 $? "$a: builds"
  cd ..
done

cd "$W/ledger"; rows() { sqlite3 ledger.db "select count(*) from starts; select count(*) from orders; select sum(credit) from people" | tr '\n' ' '; }
./app > out.txt 2>&1 & P=$!; up 8131
ok 900 "$(curl -s localhost:8131/order/ann/100)" "ledger: an order goes through"; ok 100 "$(curl -s localhost:8131/average/ann)" "ledger: and is there"
curl -s -o /dev/null localhost:8131/order/bo/5000; curl -s -m 5 -o /dev/null localhost:8131/average/bo; wait $P 2>/dev/null
ok "1 1 950 " "$(rows)" "ledger: the database before the replays"
"$X" replay ./app > o.txt; ok 1 $? "ledger: replay finds the bugs"
ok 1 "$(grep -c '^CRASHED AGAIN  GET /average/bo ' o.txt)" "ledger: the crash is back"; ok 1 "$(grep -c '^FAILED AGAIN  GET /order/bo/5000 ' o.txt)" "ledger: the failed order is back"
ok "1 1 950 " "$(rows)" "ledger: replays didn't touch the database"
ok 0 "$(cat ledger.box* | grep -ac planted-secret)" "ledger: no password in a recording"

cd "$W/split"; echo 12 > total.txt; ./app > out.txt 2>&1 & P=$!; up 8132
ok 4 "$(curl -s -d 3 localhost:8132/split)" "split: works"; ok streamed "$(curl -s localhost:8132/stream)" "split: streams"
curl -s -o /dev/null localhost:8132/broken; curl -s -m 5 -o /dev/null -d 0 localhost:8132/split; wait $P 2>/dev/null; rm total.txt
"$X" replay ./app > o.txt; ok 1 $? "split: replay finds the bugs"
ok 1 "$(grep -c '^CRASHED AGAIN  POST /split ' o.txt)" "split: the crash is back"; ok 1 "$(grep -c '^FAILED AGAIN  GET /broken ' o.txt)" "split: the failure is back"
cd /; rm -rf "$W"
[ $bad = 0 ] && echo "All good." || echo "Something is wrong."
exit $bad
