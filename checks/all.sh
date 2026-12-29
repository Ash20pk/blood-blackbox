# Checks built programs from the outside: bash checks/all.sh ./shop ./blackbox (needs ab, curl, python3)
A=$(realpath "$1"); X=$(realpath "$2"); E=$(cd "$(dirname "$0")/../example" && pwd); W=$(mktemp -d); cd "$W"; cp "$E/prices.txt" .
bad=0; ok() { if [ "$1" = "$2" ]; then echo "ok    $3"; else echo "WRONG $3: wanted $1, got $2"; bad=1; fi; }
up() { for _ in $(seq 100); do curl -s -o /dev/null "localhost:$1/" && return; sleep 0.1; done; echo "WRONG nothing answers on port $1"; cat ./*.log; exit 1; }
fresh() { rm -f shop.box*; }

"$X" replay "$A" "$E/crash.box" > o.txt; ok 1 $? "a crash recorded on a Mac crashes here too"
grep -q "integer_overflow" o.txt; ok 0 $? "with the same error"
SHOP_FIXED=1 "$X" replay "$A" "$E/crash.box" > o.txt; ok 0 $? "and passes with the fix"

for i in 1 2 3; do
  "$A" 8124 4 > shop.log 2>&1 & P=$!; up 8124
  for _ in $(seq 60); do
    kill -0 $P 2>/dev/null || break
    curl -s -m 2 localhost:8124/refill/200 > /dev/null; ab -q -k -r -s 2 -n 2000 -c 32 http://127.0.0.1:8124/buy/5 > /dev/null 2>&1
  done
  if kill -0 $P 2>/dev/null; then kill -9 $P; ok crash none "race $i"; else ok crash crash "race $i crashed the shop"; fi
  wait $P 2>/dev/null
done
"$X" replay "$A" > o.txt; ok 1 $? "the race crashes again"
SHOP_FIXED=1 "$X" replay "$A" > o.txt; ok 0 $? "every interrupted request passes with the fix ($(grep -c ^PASSED o.txt))"
F=$(for f in shop.box*; do "$X" list "$f"; done | grep INTERRUPTED | head -1 | cut -d: -f1)
ok 1 "$(for _ in $(seq 30); do "$X" replay "$A" "$F" | grep -v 0x | cksum; done | sort -u | wc -l | tr -d ' ')" "30 replays, one result"

fresh; python3 "$E/bank.py" zero & B=$!; "$A" 8124 1 > shop.log 2>&1 & P=$!; up 8124; up 9100
pay() { curl -s -m 5 -X POST "localhost:8124/pay?api_key=query-secret-11" -H 'Authorization: Bearer header-secret-22' -H 'Cookie: s=cookie-secret-33' -d '{"card_number":"4111222233334444","amount":50,"password":"hunter2-44"}'; }
pay; kill $P $B 2>/dev/null; wait $P $B 2>/dev/null
"$X" replay "$A" > o.txt; ok 1 $? "the bank crash replays with the bank off"
"$A" 8124 1 > shop.log 2>&1 & P=$!; up 8124; pay > /dev/null; curl -s localhost:8124/price/99999 > /dev/null; kill $P; wait $P 2>/dev/null
ok 0 "$(cat shop.box* | grep -acE 'query-secret-11|header-secret-22|cookie-secret-33|4111222233334444|hunter2-44|bank-secret-9f2|cookie-secret-77')" "no planted secret in any recording"
ok 1 "$(ls shop.box.fail-500-GET-price-N 2>/dev/null | wc -l | tr -d ' ')" "a 500 is kept"
"$X" keep shop.box.fail-500-GET-price-N > /dev/null; ok 0 $? "and saved as a test"
"$X" test "$A" > o.txt; ok 1 $? "the test fails while the bug is there"
SHOP_FIXED=1 "$X" test "$A" > o.txt; ok 0 $? "and passes once it's fixed"

for i in 1 2 3; do
  fresh; "$A" 8124 4 > shop.log 2>&1 & P=$!; up 8124
  ab -q -k -r -s 2 -n 300000 -c 32 http://127.0.0.1:8124/buy/5 > /dev/null 2>&1 & L=$!; sleep 0.7; kill -9 $P; wait $P $L 2>/dev/null
  N=$("$X" list | grep -c requests); ok 4 "$N" "kill -9 number $i leaves 4 readable recordings"
  [ "$N" = 4 ] || { "$X" list; for f in shop.box.*-*; do "$X" show "$f"; done; cat shop.log; }
done

# What a program leaves when it is killed while it saves a failure: this version, then older ones.
fresh; cp "$E/crash.box" shop.box.part; cp "$E/crash.box" .shop.box.fail-500-GET-price-N.blood-tmp-7-7
ok 0 "$("$X" list 2>/dev/null | grep -c requests)" "half-saved failures aren't listed"
"$A" 8124 1 > shop.log 2>&1 & P=$!; up 8124; kill $P; wait $P 2>/dev/null
ok 0 "$(ls -A | grep -c '\.part$\|blood-tmp')" "and the next start clears them"
ok "" "$(find . -name 'shop.box*' -perm -004)" "other users can't read a recording"

fresh; mkdir sender; cp "$E/crash.box" sender/shop.box.crash-1
BLACKBOX_PASSWORD=only-for-this-check "$X" serve --port 4611 > dashboard.log 2>&1 & P=$!; up 4611
code() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
ok 401 "$(code localhost:4611/)" "the dashboard wants the password"
ok 200 "$(code -u a:only-for-this-check localhost:4611/)" "and opens with it"
ok 403 "$(code -u a:only-for-this-check -X POST -H 'Origin: http://evil.example' localhost:4611/test)" "other websites are turned away"
(cd sender && BLACKBOX_SERVER=../up BLACKBOX_PASSWORD=only-for-this-check "$X" send http://localhost:4611 > /dev/null); ok 0 $? "send works"
ok 1 "$(find received -name '*.box*' | wc -l | tr -d ' ')" "and lands in its own folder"
kill $P; wait $P 2>/dev/null

# Logins: what each role may do, and that a removed one is out at once.
mkdir team; cd team; cp "$E/crash.box" app.box.crash-1
word() { "$X" user add "$@" | sed -n 's/^Password: //p'; }
V=$(word vera view); D=$(word dan edit); O=$(word olga admin); T=$(word tokyo-1 send)
BLACKBOX_PASSWORD=only-for-this-check "$X" serve --port 4611 > dashboard.log 2>&1 & P=$!; up 4611
R=$(curl -s -u "vera:$V" localhost:4611/ | grep -o '/r/[0-9]*' | head -1); H=http://localhost:4611
may() { local want=$1 who=$2; shift 2; ok "$want" "$(code -u "$who" "$@")" "${who%%:*}: $(echo "$*" | sed 's/--data-binary [^ ]* //; s#http://localhost:4611##; s/-X //') gives $want"; }
may 401 "everyone:only-for-this-check" $H/; may 401 "vera:$D" $H/; may 401 "vera:" $H/; may 401 "Vera:$V" $H/
may 200 "vera:$V" $H$R; may 403 "vera:$V" -X POST $H$R/delete; may 403 "vera:$V" -X POST $H$R/replay; may 403 "vera:$V" -X POST $H/test; may 403 "vera:$V" $H/activity
may 403 "vera:$V" -X POST --data-binary "@$E/crash.box" $H/send/vera/a.box.crash-9
may 403 "tokyo-1:$T" $H/; may 403 "tokyo-1:$T" $H$R; may 403 "tokyo-1:$T" -X POST $H$R/delete
may 403 "tokyo-1:$T" -X POST --data-binary "@$E/crash.box" $H/send/osaka-1/a.box.crash-9; may 201 "tokyo-1:$T" -X POST --data-binary "@$E/crash.box" $H/send/tokyo-1/a.box.crash-9
may 200 "dan:$D" -X POST $H$R/replay; may 403 "dan:$D" $H/activity; may 303 "dan:$D" -X POST $H$R/delete; may 200 "olga:$O" $H/activity
ok 0 "$(cat blackbox.users blackbox.activity | grep -cE "$V|$D|$O|$T")" "no password is stored"
ok 1 "$(curl -s -u "olga:$O" $H/activity | grep -c 'deleted app.box.crash-1</td><td>dan')" "the activity page says who deleted what"
ok "" "$(find . -type f \( -name 'blackbox.*' \) -perm -004)" "other users can't read the logins"
"$X" user remove vera > /dev/null; may 401 "vera:$V" $H/
for u in dan olga tokyo-1; do "$X" user remove $u > /dev/null; done; may 401 "everyone:only-for-this-check" $H/; may 401 ":" $H/
echo "olga admin" > blackbox.users; may 500 "olga:$O" $H/
cd ..; kill $P; wait $P 2>/dev/null; rm -rf "$W"
[ $bad = 0 ] && echo "All good." || echo "Something is wrong."
exit $bad
