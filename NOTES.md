# Notes

- `blackbox/` the package, `sql/` its database part (`blackbox_sql`), `cli/` the command (`add.blood` and `source.blood` are `blackbox add`, `dashboard.blood` is `serve` and `send`), `example/` the shop with two bugs, `checks/` tests that need a disk (they can't live in the package: people who install it would fail to compile).
- `blackbox add` takes the package from this repo at the tag set in `cli/src/add.blood`. Move that tag forward with each release. To try unreleased changes: `blackbox add --from file:///path/to/a/git/copy`.

`checks/all.sh` checks built programs from the outside. `checks/add.sh` puts Blackbox into the two apps in `checks/apps` with `blackbox add`, breaks them, and replays the breakage. GitHub Actions runs both on Linux for every push.

Checked 2026-12-29 for 0.4.0 with Blood 0.0.25:
- 13 of 13 tests and 73 of 73 outside checks on Linux x86-64 and arm64. `blackbox add` ran on Linux for the first time.
- On macOS with a live Postgres 17: an app that writes a row each time it starts. Two replays with 0.3.0 added two rows. With 0.4.0 the data was identical afterwards, in three layouts of the app.
- 120 kills at random moments while a failure was being saved: nothing left behind. 0.3.0 left hidden files. One Linux run of 0.3.0 found 5 recordings where 4 were expected; this may be why, but it wasn't proven.
- Cost: 17.7 to 19.8 µs of CPU for a request with one Postgres query, 6 runs each.

Checked 2026-12-29 for 0.3.0 (databases) with Blood 0.0.25 on macOS and a temporary Postgres 17:
- 12 of 12 tests, 23 of 23 outside checks. The database test uses a made-up database, so CI needs no Postgres. CI has not run on this version yet.
- A test app of ours, wrapped by `blackbox add`: 8 requests answered the same with and without the box. A crash and a failed transaction replayed with the database off, came back as saved bugs, and passed with the fix.
- `kill -9` under load (32 connections): readable. 3 planted passwords absent, one of them typed into a statement.
- Cost: 18.0 to 20.6 µs of CPU for a request with one query, 6 runs each.
- To try unreleased changes in an app with a database, set `BLOOD_PKG_ALLOW_LOCAL=1`: `blackbox_sql` needs `blackbox` from the same local address.

Checked 2026-12-29 with Blood 0.0.25 on macOS:
- 8 of 8 tests. 5 of 5 races caught, 13 of 13 interrupted requests crashed again and passed with the fix, one replayed 100 times with the same result.
- 7 planted secrets (address, headers, cookies, body, the bank's reply) absent from the recording. The bank crash replayed with the bank off.
- `kill -9` under load, 5 times: all 20 recordings readable.
- `blackbox add` with v0.1.0 from GitHub, on an app of ours with SQLite.

Checked 2026-12-28 with Blood 0.0.24 on macOS:
- 8 of 8 tests. 5 of 5 races caught, 13 of 13 interrupted requests crashed again and passed with the fix, one replayed 100 times with the same result.
- `blackbox add` on three test apps of ours, then crashed and replayed two of them, one with SQLite: the crash replayed after the data had changed and with the database file gone.
- `blackbox add --dry-run` on 8 projects from GitHub: 6 build with this compiler, and all 6 still compiled with the box in. 4 of those needed `blood pkg update` first. They were compiled, not run.

Next, if wanted: `http.Handler` apps, services from other packages, parallel work in one request, what a stream sends.
