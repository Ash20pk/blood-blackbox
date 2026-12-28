# Notes

- `blackbox/` the package, `cli/` the command (`add.blood` and `source.blood` are `blackbox add`, `dashboard.blood` is `serve` and `send`), `example/` the shop with two bugs, `checks/` tests that need a disk (they can't live in the package: people who install it would fail to compile).
- `blackbox add` takes the package from this repo at the tag set in `cli/src/add.blood`. Move that tag forward with each release. To try unreleased changes: `blackbox add --from file:///path/to/a/git/copy`.

`checks/all.sh` checks built programs from the outside. GitHub Actions runs it on Linux for every push.

Checked 2026-12-29 with Blood 0.0.25 on macOS:
- 8 of 8 tests. 5 of 5 races caught, 13 of 13 interrupted requests crashed again and passed with the fix, one replayed 100 times with the same result.
- 7 planted secrets (address, headers, cookies, body, the bank's reply) absent from the recording. The bank crash replayed with the bank off.
- `kill -9` under load, 5 times: all 20 recordings readable.
- `blackbox add` with v0.1.0 from GitHub, on an app of ours with SQLite.

Checked 2026-12-28 with Blood 0.0.24 on macOS:
- 8 of 8 tests. 5 of 5 races caught, 13 of 13 interrupted requests crashed again and passed with the fix, one replayed 100 times with the same result.
- `blackbox add` on three test apps of ours, then crashed and replayed two of them, one with SQLite: the crash replayed after the data had changed and with the database file gone.
- `blackbox add --dry-run` on 8 projects from GitHub: 6 build with this compiler, and all 6 still compiled with the box in. 4 of those needed `blood pkg update` first. They were compiled, not run.

Next, if wanted: `http.Exchange` apps, services from other packages, parallel work in one request.
