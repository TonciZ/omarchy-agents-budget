# 0004. Keep panel state stable when data refreshes

Status: accepted

## Decision

Refreshes rebuild provider objects, so the selection follows the provider id, and lists and icon candidates only reset when their content changes. Setting an icon to an address that already failed sends no new event, and changing it inside its own status handler triggers a binding loop warning. A timer updates the clock value so countdowns and the current day stay correct. The warning yellow is the shell's `Commons.Color.warning`, which Omarchy 4.6 added and updates on a theme switch. Older shells have none, so there the yellow is read from the theme's `colors.toml` as a fallback. That file watch alone went stale after a theme switch, because the theme folder is removed and moved back in.

Every update run stamps a fresh `updatedAt` even on a record that did not change, so `Agent.qml` skips a record whose only change is `updatedAt` (ported from stock 4.6). Such a run then changes no record, so `Main.qml` re-arms the limits retry and the sync after each update run instead of waiting for a record change. Opening the panel starts the limits refresh after the open animation (`openRefresh`, about 220 ms), so spawning the update does not compete with drawing the panel. `Style.duration` is used only where the shell has it (4.6 and later).

The whole panel works from the keyboard. Tab and Shift+Tab walk the controls and wrap inside the panel, so Tab no longer hands over to the next bar panel as it does in Omarchy's own panels; it still does on a tab with no controls, where there is nothing to walk. Handing over after the last control was rejected: a panel whose Tab sometimes stays and sometimes leaves is harder to predict than one that always wraps. All the days of the graph are one stop, with Left and Right picking the day: one stop per day would put up to eleven stops between the top and the switches on the first day of a week. Each stop draws its own 2px outline in the panel's foreground colour, because the stock cursor highlight is hard to see on the provider chips and the switches, and binding `hasCursor` would stop the panel loading on a shell whose controls lack it. The outline starts nowhere each time the panel opens, and nothing about it is saved. The shell's key catcher sends every auto-repeat of a held key as a new press, so a press only counts again after a real release of Enter, Space, Delete or x: a held Enter on the days would otherwise flip a day dozens of times. The release of any other key does not count, because in fast typing Tab often comes up after Enter is already down. `toggleDayOff` reports whether it changed anything, so the keyboard can say why the last day that is on cannot be marked off.

When Claude's token lapses ("Limits paused") or its sign-in expires ("Sign-in expired", "Waiting for auth"), the collector keeps sending the last limits it had. Shown as they are, they look live, so the pill shows a yellow "paused" (opening Claude Code renews the token) or "sign in" (a real login is needed) in their place, in both the split and the battery view.

A failed limits check also keeps the last limits: the record then says `limitsStale` with a reason in `authHelpText` and an empty status. The panel shows the status card for that case too, its text starting with "Limits not updated.", with how long ago the limits were last checked. A routine pause and stale limits get a yellow card; a sign-in that is needed, or limits that are unavailable, stay red.

"Tell me when Claude is back" is off by default and stays as set (`notifyBack` in `view.json`). It remembers each used-up all-models window (Session, Weekly or Monthly at 99.5% or more, never a model-scoped one) with its reset time, and sends one notification when every remembered window is either in the record and no longer used up, or missing from the record with its reset time passed. A missing window without a valid reset time keeps it waiting. A plain "used up to not used up" trigger was rejected: a record that arrives without limits looks like "not used up" and would send a false "back". It adds no timer and no network call: the check runs whenever the Claude limits are re-evaluated, which the existing 30 s clock already does, and that clock also runs while something is remembered so a vertical bar works too. What is remembered lives in memory only, so a restart during a lockout rebuilds it from the record and a restart after the reset sends nothing. Every bar screen has its own copy of the widget, so only the copy on the first screen sends it, and every copy follows `notifyBack` in `view.json` (watched), so the switch works from any screen and a later write from another copy cannot turn it off. The other view settings stay per screen, as they were. While Claude needs a sign-in the collector keeps the last numbers, so a window can pass its reset and look free while Claude is not usable: nothing is sent then, and the check runs again when the sign-in notice goes away. "Paused" does not hold it back, because opening Claude Code renews it. The list is kept even while the switch is off, so turning it on during a lockout still works.

The pill is red only when Claude usage is really used up: an all-models window (Session or Weekly) at 99.5% or more, the level the panel calls "capped". The owner's rule (2026-12-15): red means no more usage, so a near limit only turns a half yellow, and a spent Fable window or Fable budget never turns the pill red while other models still work. Because the pill may draw another window (the Fable half, or the battery), that state also colours the battery number or the split labels red. Over today's budget the "+N" is red only on the all-models track. The 5h strip's limit part follows the same rule; its burn-rate red at 2x is unchanged. The button's own alarm colour only reaches its icon, which the pill hides, so it is left as it is. The panel meters keep their 80/90% red.

The manifest names `omarchy.agents` in `omarchy.clonedFrom`, so the shell routes the stock Agents shortcut and `toggle omarchy.agents` to this widget while it is in the bar, and enable, disable and remove swap it with the stock widget in the same bar slot.

Each all-models limit meter has a "time gone" tick, from the window's span and its reset time, with no prediction of when it runs out: a straight-line run-out date ignores days off and would have raised false alarms. The span is read from the original limit label, because the shown title "Session" carries no hours. A model-scoped window gets no tick, since it is only a hint. The reset line adds the clock time, rounded to the minute because `resetsAt` can be a fraction of a second before the hour, with the day name when it is not today. Both follow the existing 30 s clock and add no timer.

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
