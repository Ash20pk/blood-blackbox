"""Compares CPU per request of two builds: python3 cost.py ./shop-plain ./shop (needs ab)

Make the plain one by taking the black box out of a copy of src/main.blood."""
import os, re, signal, socket, statistics as st, subprocess as s, sys, time
open('pay.json', 'w').write('{"card_number":"4111222233334444","amount":50,"note":"' + 'x' * 300 + '"}')
N = 100000


def wait_for_server():
    for _ in range(100):
        try:
            socket.create_connection(('127.0.0.1', 8124), 1).close()
            return
        except OSError:
            time.sleep(.1)
    raise SystemExit('the server never started')


def run(label, extra, rounds=6):
    seen = {}
    for i in range(rounds):
        for app in (sys.argv[1:3] if i % 2 else sys.argv[2:0:-1]):
            p = s.Popen([app, '8124', '4'], stdout=s.DEVNULL, stderr=s.DEVNULL)
            wait_for_server()
            o = s.run(['ab', '-q', '-k', '-n', str(N), '-c', '32'] + extra, capture_output=True, text=True).stdout
            p.send_signal(signal.SIGTERM)
            _, _, u = os.wait4(p.pid, 0)
            p.returncode = 0
            seen.setdefault(app, []).append(((u.ru_utime + u.ru_stime) * 1e6 / N, float(re.search(r'second:\s+([\d.]+)', o)[1])))
    for app in sys.argv[1:3]:
        c = [x[0] for x in seen[app]]
        print(f'{label:8}{os.path.basename(app):12} {st.median(c):6.2f} us CPU ({min(c):.2f}-{max(c):.2f})  {st.median(x[1] for x in seen[app]):.0f} requests a second')


run('buy', ['http://127.0.0.1:8124/buy/5'])
run('refill', ['http://127.0.0.1:8124/refill/1000000000'])
run('login', ['-p', 'pay.json', '-T', 'application/json', 'http://127.0.0.1:8124/pay'])
