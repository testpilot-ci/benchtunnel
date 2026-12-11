# benchtunnel

Times real builds, so you can see how fast a CI runner or any other Linux machine is. It needs Python, and nothing else to install.

```sh
git clone https://github.com/testpilot-ci/benchtunnel
cd benchtunnel
./benchtunnel run linux --runs 5
./benchtunnel report results.jsonl > report.html
```

On Ubuntu and Debian, it installs what a test needs with sudo.

## Tests

| Name | What it does |
|---|---|
| `linux` | compiles the Linux kernel with its default settings |
| `postgres` | compiles PostgreSQL and runs its tests |
| `go` | compiles Go |
| `disk` | writes a gigabyte to the disk in small pieces |

To add your own, put a script in `workloads`. It's run with the word `setup`, `get` or `build`, and only `build` is timed. `CORES` says how many cores it may use. The others are short, so start from one of those.

## In GitHub Actions

```yaml
jobs:
  benchmark:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v7
        with:
          repository: testpilot-ci/benchtunnel
      - run: ./benchtunnel run linux --where github
      - uses: actions/upload-artifact@v7
        with:
          name: results
          path: results.jsonl
```

Change `runs-on` to test a runner of your own.

## Report

`./benchtunnel report results.jsonl > report.html` makes a page with charts and every time, to keep or share. `./benchtunnel table` prints the times instead.

To compare machines, run the tests on each and give it all of their results.

```sh
./benchtunnel report mine.jsonl github.jsonl > report.html
```

## Pictures

```sh
./plot bars results.jsonl > bars.svg
```

There's a picture of each run, of more cores, and of what the machine did each second. `./plot --help` lists them. They're made for a black background.

## Our results

`data` has every run from our tests, with one to a line. Those from our first article are in `data/2026-12-10.jsonl`.

## License

Apache 2.0.
