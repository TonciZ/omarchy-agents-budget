# 0004. Keep panel state stable when data refreshes

Status: accepted

## Decision

Refreshes rebuild provider objects, so the selection follows the provider id, and lists and icon candidates only reset when their content changes. Setting an icon to an address that already failed sends no new event, and changing it inside its own status handler triggers a binding loop warning. A timer updates the clock value so countdowns and the current day stay correct. The warning yellow is the shell's `Commons.Color.warning`, which Omarchy 4.6 added and updates on a theme switch. Older shells have none, so there the yellow is read from the theme's `colors.toml` as a fallback. That file watch alone went stale after a theme switch, because the theme folder is removed and moved back in.

Every update run stamps a fresh `updatedAt` even on a record that did not change, so `Agent.qml` skips a record whose only change is `updatedAt` (ported from stock 4.6). Such a run then changes no record, so `Main.qml` re-arms the limits retry and the sync after each update run instead of waiting for a record change. Opening the panel starts the limits refresh after the open animation (`openRefresh`, about 220 ms), so spawning the update does not compete with drawing the panel. `Style.duration` is used only where the shell has it (4.6 and later).

When Claude's token lapses ("Limits paused") or its sign-in expires ("Sign-in expired", "Waiting for auth"), the collector keeps sending the last limits it had. Shown as they are, they look live, so the pill shows a yellow "paused" (opening Claude Code renews the token) or "sign in" (a real login is needed) in their place, in both the split and the battery view.

A failed limits check also keeps the last limits: the record then says `limitsStale` with a reason in `authHelpText` and an empty status. The panel shows the status card for that case too, its text starting with "Limits not updated.", with how long ago the limits were last checked. A routine pause and stale limits get a yellow card; a sign-in that is needed, or limits that are unavailable, stay red.

The button's alarm colour only reaches its label, and the label is hidden while the pill shows. So a red all-models Claude limit that the pill does not draw (the week behind the battery view, or behind the Fable half of the split view) colours the battery number, or the lower half's label, red instead. Model-scoped windows stay a hint and never do this. It adds no marker, only colour on what is already there.

## Notes moved from the code

### `Main.qml`

```text
Same list, same objects: reassigning the model would tear down every
FileView just to build identical ones.
```

### `Panel.qml`

```text
The shell has no warning color, so the glance pill reads the theme's own
yellow from colors.toml. (Before 4.6; now only the fallback.)
```

```text
The selection follows the provider, not the slot it happens to sit in: a
provider whose first scan lands while the panel is open would otherwise
shift the list underneath you and swap out what you were reading.
```

```text
Countdowns and "updated" read this instead of Date.now() so the
panel keeps telling the truth while it sits open.
```

```text
Local calendar date, recomputed from nowMs so a panel left open across
midnight moves the "Today" row with the clock.
```

```text
A window that resets while nothing refreshes should read 0%, not its
stale figure, so the clock ticks whenever the bar shows meters
or the panel is open. Cheap: it only re-evaluates text bindings, and a
stale "resets in 2h" on an open panel is worse than a timer.
```

```text
Provider objects are rebuilt on every refresh, which churns the
array's identity without changing its content. Restart the fallback
walk only when the URLs change: re-pointing source at a URL whose
load already failed emits no statusChanged, so an identity-only
reset would strand the walker on a missing -light twin.
```

```text
Advancing source from inside its own status change trips the
binding-loop detector; defer the step one tick.
```
