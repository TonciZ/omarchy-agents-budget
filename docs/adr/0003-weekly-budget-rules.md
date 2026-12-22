# 0003. Split the weekly limit into seven days with carry-over

Status: accepted

## Decision

Days run between the local clock times of the weekly reset, so daylight saving changes work, and unused budget carries forward. A reset that moves by more than one hour is a new week. A plan change must appear in two distinct records (refreshes, told apart by the record's `updatedAt`) and then restarts the budget from that day, because the percent has a new scale. A model-scoped window is part of the weekly limit, so it only gives a hint and never an alarm, and it has its own budget file. Past days are compared with their own share, and burn rate needs five minutes of samples. A day the shell never ran on is merged into the next recorded day. Before the first recorded day of a week, earlier use shows in no bar, but the totals still count it: a guessed entry for the days before would paint a first-install week red.

Finished weeks are kept in their own file, `budget-history.json`, at most eight, oldest first, for the all-models track only, because the question it answers (is the plan the right size) is about the whole week. `budget.json` is rewritten from scratch when it cannot be read, and two functions rebuild it field by field, so history stored inside it could be lost all at once. A week is written once, when a new week is first seen, from the old week's state before it is replaced, so its days off and its plan are read with the old week's keys. A week whose stored reset is still in the future is not finished (the reset moved mid-week) and is not kept, and an entry within one hour of an existing one is a duplicate. An unreadable history file is never overwritten; only a missing one is created. Nothing is back-filled and there is no timer: one write a week. Because a week can be missing, the newest kept week is called "Last week" only when its reset is within a day of the current reset minus seven days (a day, not an hour, so a reset that moved a little or a clock change still counts); otherwise it is named by its end date ("Week to Nov 30").

With two or more accounts set up in Omarchy, each account has its own budget files (`budget-account-<id>.json`), or a switch would read as a new week. The kept weeks stay one shared list. Every screen has its own copy of the panel, so a budget file that changes on disk is loaded again, and a later load is only adopted, never answered with a write. A budget file that is damaged is copied to `<name>.bad` before a new week starts over it; one that cannot be read is left alone. Finished weeks and day names use the real time, not the panel clock, which stands still while nothing shows it.

## Notes moved from the code

### `Panel.qml`

```text
A model-scoped window ("Fable Weekly") is a slice of the account's
weekly limit, not a pool of its own: on Max, Fable may use up to half of
the week. Filling it only means "switch model", so it never alarms or
counts as the binding limit. It shows as a hint instead (2026-11-20).
```

```text
The window that decides how much room is left — the fullest one, since
that is what stops the next prompt. Model-scoped windows only count when
there is nothing else.
```

```text
Session windows run out fast, so they warn earlier than weekly ones:
yellow then red at 70/80% for a session, 85/90% for anything longer.
```

```text
---------------------------------------------------------------- budget

A running daily allowance against the weekly window: a seventh of the week
per day, with anything unused carried forward. Days run from the weekly
reset's local time of day to the same time the next day, so the week is
exactly seven days and nothing about the reset is hardcoded: it comes from
the weekly window's resetAt on every refresh. The weekly figure at each
day's start lives in budget.json so the graph can show what each day used.
```

```text
The plan the weekly window belongs to, from the Claude record. A new plan
needs a second, different record (its updatedAt) before it counts: the
same record reaches recordBudget() several times (provider change, source
change, the 30 s clock tick).
```

```text
Claude Code's default model ("model" in settings.json, which /model also
writes). A session started with --model is not visible here.
```

```text
The default model draws from the scoped window (model "fable",
"claude-fable-5-2", ...): that budget leads. Anything else: all models.
```

```text
The eight boundaries of the week's seven days, oldest first, ending at the
reset itself. Stepping back a calendar day at a time keeps every boundary
on the reset's local clock time, so a DST change gives one 23h or 25h day
(a clock time the change skips lands just after the gap).
```

```text
A day is named and stored after the date it mostly covers: the date it
ends on when the reset is in the afternoon or evening (Sat 21:00 to Sun
21:00 is Sunday), the date it starts on when the reset is before noon
(Sun 09:00 to Mon 09:00 is Sunday). The boundaries step a calendar day at
a time. The dates are counted back on the calendar rather than read off
the boundaries, so a DST gap that pushes a boundary past midnight cannot
give two days the same name.
```

```text
Chevrons on the strip: how fast the 5h percent rose over the last 15
minutes, against the rate that would land exactly on 100% at the reset.
Pointing right when faster (red at twice it, yellow from 1.4x), left when
slower, none within 0.8-1.1x. Samples live in memory only; a drop in the
percent is a new window and starts over.
```

```text
Under five minutes of history one whole-percent step reads as a sprint.
```

```text
Half of the glance pill: track, fill, and the text drawn twice, the
second copy in the bar background and clipped to the fill.
---------------------------------------------------------------- budget track

One running daily budget against one weekly window, kept in its own file.
Two run side by side: all models (budget.json) and the model-scoped window
such as Fable (budget-fable.json). The default model picks which one the
panel and the pill show (2026-11-20).
```

```text
The reset time wobbles a little between fetches; a jump of more than
an hour is a new window, and the old days no longer count. A refill
that leaves the reset where it is only lowers the percent, which the
Math.min below takes as today's new start.
```

```text
A plan change (Pro to Max, or back) keeps the weekly reset but puts the
percent on a new scale, often back near zero. Read as a refill it would
hand today every earlier day's share at once. Instead the week restarts
today: earlier days are dropped and what is left of the week is split
over the days that remain. The first plan ever seen is only recorded.
A new plan has to show on two distinct records (refreshes) in a row, so a
profile that could not be read for a moment does not restart the week.
planNextAt is the first sighting's record stamp.
```

```text
Today starts where the last recorded day left off, or at zero on the
week's first day.
```

```text
A week restarted by a plan change counts from that day's start key and
percent. Days before it get no share; the cap starts at the percent the
new plan opened with.
```

```text
Days off: right click a day in the graph (today or later) to give it
nothing, and its seventh is split evenly over the other days. Kept as
date keys in budget.json and dropped once the week is over.
```

```text
Each day that is not off gets an equal share of the week (a seventh with
no days off), and whatever is not used carries forward in full: by the end
of day i (0-based) up to the shares of days 0..i may be used.
After a plan change only the days from the restart on share what the new
plan has left (1 - its opening percent).
```

```text
A past day is measured against its own share, line and color
alike. The carry-over decides what is left today, not how earlier
days look.
```
