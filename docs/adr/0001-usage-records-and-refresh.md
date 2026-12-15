# 0001. Read usage only from the record files and refresh in two steps

Status: accepted

## Decision

The panel only reads the JSON records that the usage update writes, so any agent with a record appears. Records are replaced by a move, which can lose the file watch, so all records are reloaded after each update. Limits refresh every 60 s (Anthropic refuses frequent probes) and full scans every 10 minutes, with one early retry only for agents that ask for it. The limits refresh only runs the enabled agents whose record reports limits or a limits status, because running every installed collector each minute costs seconds of CPU for agents that have no limits; the full refresh still runs every enabled agent. Window type comes from the record before the label, because a model name like "1M context" looks like a one minute window. An old plan name with a multiplier is shown as Max, and missing prompt counts are not shown as zero.

## Notes moved from the code

### `Agent.qml`

```text
One agent's usage record, read straight off the data file that
omarchy-agent-usage-update maintains. The panel never learns how the
numbers were made — a record that appears in the usage directory is an
agent, whoever wrote it.
```

```text
The usage update rewrites records with an atomic mv, which replaces the
inode. If inotify fails to rearm on the new one the FileView goes quiet,
so Main.qml also reloads every record after each update run (stock #9974).
```

### `Main.qml`

```text
Each record's FileView follows its file on its own; this catches the ones
whose watch was lost when an update replaced the file underneath them
(stock #9974, ported 2026-11-13).
```

```text
A collector that could not reach its limits endpoint at all — typically
the seconds after login before the network is up — writes retryAdvised
into its record. Honor it with one sooner try instead of waiting out the
full refresh interval; a run that reaches the endpoint clears the flag.
Only the advising agents rerun, so an outage at one provider does not
put every other collector on a 30-second treadmill.
```

```text
Two cadences: a light limits-only refresh that keeps the bar pill live
(refreshIntervalSec, 60 s by default; Anthropic refuses probes more often than
about every 3 min when they pile up, so do not go much lower), and a slow
full transcript rescan (fullRescanSec, 10 min).
```

```text
Opening the panel wants the numbers that go stale on the wire, not
another walk over every transcript on disk — the collectors reuse their
recent scans in this mode.
```

```text
All-time keeps a quiet day from hiding an agent; today's counts admit a
machine whose only source is history.jsonl, which knows nothing older.
```

```text
After an upgrade the CLI's profile carries the new tier (max_5x) but
.credentials.json keeps the old subscription ("pro") until the next
/login, so the stock collector prints "Pro 5x". Only Max has a
multiplier, so a Pro or Free label that carries one is a Max account
with a stale name. Team and Enterprise seats keep their own name.
```

### `Panel.qml`

```text
Claude spells its windows out ("Session (5-hour)"), Codex abbreviates
them ("5h window", "30m window"). Both have to land on the same record.
```

```text
A collector that already knows which window a limit belongs to says so,
and that beats reading it back out of the label: a model-scoped limit is
titled after its model, and a name like "Opus 5 (1M context)" would parse
as a one-minute window.
```

```text
Prompt and session counts only exist for today, so they ride along here
instead of taking a section of their own. Billing-API agents never
count prompts, and "0 prompts" would read as a quiet day, not a gap.
```

```text
By date, not by position: the Claude stats-cache fallback can
hand us a window that stops short of today.
```
