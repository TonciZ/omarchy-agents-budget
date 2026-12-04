# 0002. Limit and merge synced snapshots carefully

Status: accepted

## Decision

Anyone who can write to the shared folder decides what the shell reads, so the number and size of files, models and dates are limited, and links and devices are skipped. The folder scan itself stops after a fixed number of entries, before sorting. Provider and model names from snapshots are checked and kept in maps without inherited properties, so a name like `constructor` cannot break the merge. Each file counts as one snapshot whatever text it contains, and the merged provider list is limited too. This machine's own snapshot is written to a new file and renamed into place, which replaces a planted link instead of writing through it. Files are opened without blocking and checked after opening, so one swapped for a pipe or a link is skipped. The whole sync run is stopped after 10 seconds, and the last good numbers stay. Device numbers are added together, but account numbers use the highest value because every device has the same copy. Rate limits and balances are never merged. Old field names and missing fields stay supported so machines with different versions can sync.

## Notes moved from the code

### `Main.qml`

```text
An agent that only ever ran on another machine has no local record, but
its synced numbers still deserve a tab. Rate limits stay blank — they
are per-account and never travel.
```

```text
A prepaid agent's credit ledger. Like rate limits, the balance is
per-account and never merged across devices.
```

```text
Rate limits and balances stay per-account and are never merged
across devices.
```

```text
Limits on what synced snapshots may make the shell read and hold. Each is
far above what a real snapshot carries; past them the rest is ignored.
```

```text
Anyone who can write to the shared folder decides what the shell reads,
so the scan is bounded before anything reaches QML: regular files only
(no symlinks or devices), at most syncMaxFiles of them, each skipped
above syncMaxFileBytes and read with head -c so one that grows between
the size check and the read is still cut off. A real snapshot is a few KB.
```

```text
Device-scoped stats add up across machines; account-scoped stats
(Fireworks' billing API) are replicas of the same upstream truth on
every synced device, so the widest value wins — summing them would
double every token per machine.
```

```text
Snapshots from before the field existed only came from agents that
count prompts, so a missing value reads as true.
```

```text
Active days overlap between machines, so union the dates rather than
summing counts. Snapshots written before activeDates existed only
carry a count; the widest one stands in for them.
```

```text
Across devices the merged list is capped too: a model no one has
seen yet is only added while there is room.
```

```text
Snapshots keep the field names older Omarchy versions wrote, so a fleet
of machines on mixed versions still merges cleanly in both directions.
```
