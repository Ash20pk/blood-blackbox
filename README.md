# blackbox

A flight recorder for Blood web servers.

It writes down everything a request gets from outside: the time, random numbers, files, database answers, replies from other servers, answers from your own data. If the server crashes or answers with a 5xx, you run that exact request again on your own machine, as often as you like, with nothing else running.

```
$ blackbox replay ./shop shop.box
CRASHED AGAIN  GET /buy/5 HTTP/1.0  (shop.box)
blood trap: integer_overflow in shop:shop.buy at example/src/shop.blood:65
```

Fix the bug, build, replay the same file. It says `PASSED` when the request gets through.

`blackbox show` prints what the request saw, which is often enough to find the bug:

```
  1. an answer from your own data: Stock.left:2
  ...
  5. an answer from your own data: Stock.take:0
  then it stopped
```

Two left when it looked, none when it took one. Someone else got there first.

## Install the command

You need [Blood](https://github.com/anomalyco/blood) 0.0.25.

```
git clone https://github.com/Ash20pk/blood-blackbox
cd blood-blackbox
blood pkg fetch
mkdir -p bin && blood build blackbox_cli.main --release -o bin/blackbox
```

Put `bin/blackbox` somewhere on your PATH.

## Add it to your app

```
cd my-app
blackbox add
```

It finds where your app is served, wraps it, tags the services that hold your data, and asks the compiler whether the app still builds. If it doesn't, every file goes back to how it was. It prints each line it changed and anything it couldn't record. `blackbox add --dry-run` shows all that and changes nothing.

It works with apps started by `http.serve`, `serve_with`, `serve_on`, `serve_on_signals`, `serve_exchange` and `serve_exchange_on`. Apps built on `http.Handler` aren't supported yet, and it says so.

### By hand

This is what it writes:

```
provide { std.sys.Host, Stock.Memory(shelf) } {
    provide { blackbox.File("shop.box", blackbox.asked()) } {
        provide { blackbox.Rec.Clock, blackbox.Rec.Files, Stock.Rec, Shop, blackbox.Requests } {
            blackbox.replay_if_asked()
            http.serve(8080)?
        }
    }
}
```

- `blackbox.Rec.Clock`, `.Random`, `.Files` and `.Web` record the time, random numbers, files and calls to other servers. List the ones your app asks for.
- `Stock.Rec` comes from `@derive(blackbox.Record)` above `service Stock`. Its types need `@derive(std.Json)`.
- `blackbox_sql.Rec.Db` records your database, see below.
- The app goes after those, and `blackbox.Requests` goes last. For an app of `http.Exchange` it is `blackbox.ExchangeRequests`, with `blackbox.replay_exchange_if_asked()`.
- With several workers, call `blackbox.asked()` once outside `parallel_for` and pass it in. Each worker gets its own file: `shop.box`, `shop.box.2` and so on. `example/` does this.

If the last run was interrupted, its recording is copied to `shop.box.crash-TIME` at the next start. The newest 20 are kept for each worker.

## Databases

If your app asks for `sql.Db`, `blackbox add` also adds the `blackbox_sql` package from this repo and puts `blackbox_sql.Rec.Db` in front of your app. Every statement and its answer is recorded: rows, transactions, savepoints, batches and errors.

```
  1. a database answer: begin
  2. a database answer: select id, credit from users where name = $1 -> 1 row: id=2, credit=50
  3. a database answer: insert into orders (user_id, cents) values ($1, $2) -> changed 1
  4. a failed database call: breaks a rule: update users set credit = credit - $1 where id = $2
  5. a database answer: rollback
  then it answered 500
```

The recorded request never touches the database in a replay. It can be switched off, or its data can have changed since. Tested with Postgres 17 and SQLite. It should work with any database behind `sql.Db`, but we haven't tried others.

- Start-up code, such as migrations, doesn't touch the database in a replay either. What it was answered is part of the recording. A statement that is new since then gets no rows, or does nothing.
- That needs the recorder right behind the place where the database is opened. `blackbox add` puts it there. If it can't, because the app is served from another function, it adds `blackbox_sql.Guard`: start-up isn't recorded then, and in a replay it gets no answers instead of real ones.
- Opening the database is still real. Postgres isn't contacted before the first statement, but SQLite opens its file, and changes its `-shm` file.
- Recordings from before 0.4 don't hold start-up answers. `blackbox replay --real-start` gets them from the real database, and changes it if your start-up code does.
- Columns named like a secret (`password`, `api_token`) are covered, and so are quoted values in a statement that mentions one. Everything else in the rows a request reads is recorded, customer data included.
- The values you pass in (`$1`, `$2`) aren't recorded. A replay notices when the statement changed, not when only its values did.
- `sql.pg.Pg` (notify, `begin_with`) and connections you take from the pool yourself aren't recorded.

## Turn a bug into a test

```
blackbox list                                    # what crashed or failed
blackbox keep shop.box.fail-500-GET-price-N      # save it in bugs/
blackbox test ./shop                             # run every saved bug
```

Commit `bugs/` and run `blackbox test` before each release. It fails if a bug is back. If the code has changed too much for a recording to be used, it says so and fails too, so nothing is skipped quietly.

One file is kept for each kind of failure: `GET /price/7` and `GET /price/8` answering 500 count as the same one. The first is kept, up to 100 kinds. Look through a recording before you commit it, because it can hold customer data.

## Dashboard

```
blackbox serve --app ./shop
```

It lists crashes, failures and saved tests at http://localhost:4600, and can replay, save and delete them. Only your machine can open it unless you ask for more.

To host it for a team, run it on a server of your own. It needs logins (below) or a password of at least 12 characters, and HTTPS in front of it:

```
BLACKBOX_PASSWORD=... blackbox serve --public
```

Then have each app server send what it recorded, every minute or so:

```
BLACKBOX_SERVER=tokyo-1 BLACKBOX_PASSWORD=... blackbox send https://blackbox.example.com
```

Sending the same file twice is harmless.

Give each person and each server a login of their own. Run this in the dashboard's folder:

```
blackbox user add olga admin      # prints her password, once
blackbox user add tokyo-1 send    # a server: can only send, and only as tokyo-1
blackbox user remove olga         # out at once
```

| Role | Can |
|---|---|
| `view` | look at recordings |
| `edit` | also replay, save and delete them |
| `admin` | also see who opened, replayed, saved and deleted what |
| `send` | send recordings, look at nothing |

Once there is a login, `BLACKBOX_PASSWORD` no longer opens the dashboard. On a server with a `send` login, set `BLACKBOX_SERVER` to its name and `BLACKBOX_PASSWORD` to its password.

## Secrets

Passwords, tokens, cookies, card numbers and similar values are covered before anything is written, so they never reach the file. It goes by the name next to the value (`password`, `X-Api-Key`, `card_number`) in JSON, headers, web forms, addresses and settings files. Each character becomes `*` or `1`, so lengths stay the same.

It can't recognise a secret with no name beside it, or one with an ordinary name. Names, emails and addresses of people are recorded unless you add them: `blackbox.FileWith("shop.box", blackbox.asked(), blackbox.ROOM, blackbox.Hide.also(["email", "name"]))`. Random bytes are recorded as they are, and they may include tokens your app makes. So are the parts of a database file, such as SQLite, that a request reads. Treat recordings as private: only the user your app runs as can read the files.

A replay sees the covered values. Code that checks a password can take another path, and the replay tells you how many values were hidden.

## Try the example

```
blood build shop.main --release -o shop
bin/blackbox show example/crash.box
bin/blackbox replay ./shop example/crash.box
SHOP_FIXED=1 bin/blackbox replay ./shop example/crash.box
```

## Cost

About 1 to 3 µs of CPU per request. Apple silicon Mac, Blood 0.0.25, 4 workers, 32 connections, median of 6 runs (`example/cost.py`):

| Request | CPU without | CPU with |
|---|---|---|
| Buy (reads a 3.4 KB file, 5 recorded answers) | 45.2 µs | 47.6 µs |
| Refill (1 recorded answer) | 12.0 µs | 13.3 µs |
| Payment turned away at login | 12.4 µs | 14.6 µs |

A request with one Postgres query on the same machine went from 17.7 µs to 19.8 µs (1 worker, 8 connections, median of 6 runs).

Single runs vary by a few µs. The file is 1 MB for each worker and doesn't grow.

## Limits

- One request at a time per worker, which is how `http.serve_on` works. Work a request does in parallel is flagged, not recorded.
- Files mapped into memory are flagged, not recorded. A replay stops and says so.
- Services from other packages (except `http.Client` and `sql.Db`), raw sockets, environment settings and programs your app starts aren't recorded, and a replay really uses them. `blackbox add` lists the ones it finds. Point replays at test accounts.
- Only crashes and 5xx answers are kept. A wrong answer with a 200 isn't noticed.
- A replay runs your start-up code before the recorded request. Its database and web calls get their recorded answers when they go through the recorder. Files it writes are really written, and the port must be free.
- For an `http.Exchange` app, the recording ends when `handle` answers. What a stream sends later isn't in it.
- What a layer keeps in its own memory isn't recorded unless it sits behind a tagged service. A replay starts with it fresh.
- A crash inside a tagged service's own code doesn't replay, because the replay swaps that service for its recorded answers.
- A request that fills its 1 MB stops being recorded, and is flagged. Raise the size with `blackbox.FileWith`.
- It survives the program dying, `kill -9` included. It isn't built for power loss.
- Every change is checked on Linux (x86-64 and arm64). Windows is untested.

## License

Free for noncommercial use under the [PolyForm Noncommercial License](LICENSE.md). If you make money with a product that includes Blackbox, you need a [commercial license](COMMERCIAL.md).
