# Agents Budget

<img src="preview.png" width="452" alt="Agents Budget: the bar pill and the panel">

The Omarchy **Agents** bar widget with these additions for Claude Code and Codex users:

- **A usage pill in the bar.** Your default agent's (Claude or Codex) 5-hour
  session on top, the weekly limit below, each with its percentage inside. The session half is labelled
  with the time until it resets. The text inverts where the fill covers it,
  like a phone battery.
- **A battery view with 5h momentum.** Today's budget as one battery, with
  a strip underneath that shows how fast the 5h session is burning.
- **A daily budget in the panel.** Your weekly limit split into a running
  daily allowance, so you can pace a week of work instead of finding out on
  day five that it is gone. Mark days off and their share goes to the rest.
  Claude and Codex each have their own.

Everything else is the Agents panel as Omarchy 4.0.6 shipped it: limits,
tokens by day, tokens by model, cross-machine sync, and one tab for each agent
that has usage on your machine (Claude Code, Codex, OpenCode, local models and
so on).

Omarchy's own Agents widget has changed since then. In Omarchy 4.5 it opens as
a short summary with the session and weekly bars. This plugin keeps the full
panel in one view. See [Before and after](#before-and-after).

## Before and after

Both in Tokyo Night, the default Omarchy theme. On the left is the stock
Agents widget of Omarchy 4.5. On the right is Agents Budget with the battery
view in the bar.

| Before: stock Agents | After: Agents Budget |
|---|---|
| <img src="screenshots/before-stock-agents.png" width="330" alt="The stock Omarchy Agents widget: an icon in the bar and a small panel with session and weekly usage"> | <img src="screenshots/theme-tokyo-night.png" width="330" alt="Agents Budget: a usage pill in the bar and a panel with the daily budget, limits and tokens by day and by model"> |

## Themes

The widget takes its colors from your Omarchy theme. Here it is in three of
the stock themes.

| Tokyo Night | Catppuccin Latte | Gruvbox |
|---|---|---|
| <img src="screenshots/theme-tokyo-night.png" width="270" alt="Agents Budget in the Tokyo Night theme"> | <img src="screenshots/theme-catppuccin-latte.png" width="270" alt="Agents Budget in the Catppuccin Latte theme"> | <img src="screenshots/theme-gruvbox.png" width="270" alt="Agents Budget in the Gruvbox theme"> |

## Install

Requires Omarchy 4 (tested on 4.6.1) and a signed-in Claude Code or Codex
CLI. For Codex the collector needs the `codex` program on your PATH. If you
only have the ChatGPT desktop app, it ships one: link it with
`ln -s /usr/lib/chatgpt/resources/codex ~/.local/bin/codex`.

```bash
omarchy plugin add https://github.com/TonciZ/omarchy-agents-budget.git --enable
```

The manifest names the stock Agents widget (`omarchy.agents`) as the one it
replaces. So enabling it puts it in the stock widget's place in the bar, with
the same settings, or in the left section if the stock one is not in the bar.
The stock Agents shortcut and `omarchy-shell shell toggle omarchy.agents` then
open this panel. `omarchy plugin disable io.github.tonciz.agents-budget` puts
the stock widget back in its place, and so does
`omarchy plugin remove io.github.tonciz.agents-budget`. Enabling
`omarchy.agents` again swaps this one out of the bar.

> On an Omarchy that ignores the manifest's `clonedFrom` (4.0.2 and later
> honour it), turn the stock widget off yourself or you get two icons:
> `omarchy plugin disable omarchy.agents`, and bring it back after removing
> this one with `omarchy plugin enable omarchy.agents`.

## The bar pill

The pill shows your default agent: Codex when it is `codex`, Claude
otherwise. Its mark sits left of the pill. Switch with the star in the panel
header (it saves the choice without opening the agent) or with
`omarchy default agent codex` (which also opens it).

```
╭ 2h14 ████████░░░░░  63% ╮
╰ week ██░░░░░░░░░░░  13% ╯
```

| Half | Yellow from | Red |
|---|---|---|
| 5h session | 70% | used up (100%) |
| week | 85% | used up (100%) |

Red on the pill means no more usage for that agent: the 5h session or the week is
used up. Then the battery number, or the labels of the split view, turn red
as well, whichever window the pill draws. A model limit such as Fable never
turns the pill red, since other models still work. Two more reds were always
there: the battery number when today's all-models budget is overspent, and the
5h strip when you burn at 2x or more. The panel's limit meters
keep their own levels (red from 80% for the 5h and 90% for the week). Yellow
is the shell's warning color (on shells older than 4.6, your theme's `yellow`
or `color3` in `colors.toml`), red its urgent color, so the pill follows theme
changes.

When Claude's token lapses or its sign-in expires, the pill shows a yellow
"paused" or "sign in" instead of the last numbers. After a failed limits
check the panel shows a yellow card starting "Limits not updated." with how
long ago the limits were last checked. A routine pause gets a yellow card
too, and a sign-in that is needed a red one. Without any Claude limits
(no record yet) or on a vertical bar the button falls back to the plain icon.

### Battery view

Switch on **Left today in the bar** in the panel's budget section (or middle
click the pill) and the pill becomes one battery for today's budget. It is
full when the day starts and empties from the left as you use it, like a
phone battery, with the number in the middle.

```
╭░░░░░░░░░░ 7.9% ███████████╮
╰───────────────────────────╯
```

**Count today from 100** picks the number on it. Off, it is the actual weekly
percent left for today (14% budget, half used: `7%`). On, today's budget is
split into 100 parts and it counts down from `100` to `0` (same day: `50`).
Past the budget it shows how far over with a plus (`+15.1%`), in red for the
all-models budget and in the normal color for the Fable budget. Both switches are kept in
`~/.local/state/omarchy/agents/view.json`.

**Tell me when Claude is back**, the third switch, is off by default. With it
on, after Claude's Session or Weekly limit is used up you get one
notification when every used-up limit has reset and you can work again. It
never fires for a model limit such as Fable alone, and while the pill says
"sign in" it waits for the login. It is kept as
`notifyBack` in `view.json`.

### 5h momentum strip

In the battery view a thin strip along the bottom of the pill shows the
5-hour session, so you can see how fast you are burning it without opening
the panel. The fill is the session percent used, and the end of the fill
tells you the pace of the last 15 minutes against the speed that would land
exactly on 100% at the reset:

```
╭░░░░░░░░░░░░ 62 █████████████╮
╰▀▀▀▀▀▀▀▀▀▀▀▀▀▀›››►──────────╯
```

| End of the fill | Pace vs what lasts until the reset | Color |
|---|---|---|
| `›››` point | 2x or more | red |
| `››` point | 1.4x to 2x | yellow |
| `›` point | 1.1x to 1.4x | normal |
| flat, with a tick | 0.8x to 1.1x (on pace) | normal |
| `‹` / `‹‹` / `‹‹‹` notch | under 0.8x / 0.5x / 0.2x (idle reads `‹‹‹`) | normal |

The chevrons are cut out of the fill, and the whole line takes their color,
or the 5h limit's own yellow from 70% (red when the session is used up) if
that is louder. When you are
on pace the line ends flat and a small gap marks how much of the 5 hours has
gone by: fill past the gap means you are using it faster than it lasts.

The pace needs about 5 minutes of readings first, and they are kept in
memory only, so the chevrons stay away for a few minutes after the shell
restarts. With no active session the strip is hidden.

## Pill views

Every look the bar pill can have, captured from a live bar.

![Split view](screenshots/pill-split.png)

**Split view** (default). 5h session on top, labelled with the time to its
reset, and the week below. Each half fills left to right and turns yellow
as it gets close to its limit (70% for the 5h, 85% for the week), and red
only when it is used up.

![Battery view, percent](screenshots/pill-battery-percent.png)

**Battery view, actual percent.** Middle click the pill. One battery for
today's budget, showing how much of the weekly limit is left for today
(8.4%). The strip underneath is the 5h session. On pace it ends flat, and
the small gap marks how much of the 5 hours has gone by.

![Battery view, counting from 100](screenshots/pill-battery-100.png)

**Battery view, counting from 100.** Same battery with **Count today from
100** on: today's budget split into 100 parts, counting down to 0.

![Burning at 2x or more](screenshots/pill-fast3.png)

**`›››` Burning at 2x or more.** The last 15 minutes used the 5h session at
least twice as fast as what lasts until its reset. The whole line turns red.

![Burning at 1.4x to 2x](screenshots/pill-fast2.png)

**`››` Burning at 1.4x to 2x.** Heading for the 5h limit before it resets.
The line turns yellow.

![Burning at 1.1x to 1.4x](screenshots/pill-fast1.png)

**`›` Slightly fast, 1.1x to 1.4x.** The line keeps its usual color. It
only turns yellow here if the 5h session itself has reached 70%, or red when
it is used up, since the limit warning wins over a calm pace.

![Slower than the limit](screenshots/pill-slow1.png)

**`‹` Slower, under 0.8x.** You have room to spare.

![Barely using it](screenshots/pill-slow3.png)

**`‹‹‹` Barely using it, under 0.2x.** This is also what an idle session
looks like. (`‹‹` sits between, under 0.5x.)

## The daily budget

Each of the week's seven days gets a seventh of the weekly limit, and whatever
you do not use carries forward in full. Use 2% on the first day and the second
has 26.6% to spend (14.3 + 12.3).

- **The big number** is what is left for today: everything allowed up to the
  end of today, minus everything used this week. Past it, it turns red and
  shows how far over you are.
- **The graph** has a column per day of the weekly window and two views.
  Click it to switch, and it remembers the last one.
  - **Today** (default): the bar is what each day used. On past days the
    line is the day's own seventh, and the bar turns red when it goes past
    it. Today's column outlines its seventh, with the part owed from earlier
    days in red or the part saved earlier stacked on top. Days ahead show
    what they get if every day before them ends exactly on budget.
  - **Balance**: a line through the week's running balance after each day,
    above zero when ahead and red below it when behind, with the numbers
    underneath. Today's point is where the day ends if nothing more is used.
- **The stats box** under the graph spells out today: its share, what is
  owed or saved from earlier days, what today has in total, and which days
  are off. In Balance view it shows where the week ends if you stop now.
- **Days off.** Right click a day in the graph (today or later) to mark it
  off, and again to undo. A day off gets nothing and its share is split
  evenly over the other days, so with Saturday off every other day gets a
  sixth (16.7%) instead of a seventh. Mark it on Thursday and you can go a
  little over 1/7 that day without the red "over" showing. Up to 6 days can
  be off. They are kept in `budget.json` and cleared at the weekly reset.
- **Past weeks.** Once a week has ended, the Balance view's stats box shows
  "Last week": how much of the weekly limit it used, how many days went over
  their share and how many were off (`92% · 3 days over · 1 day off`). With
  more than one finished week, "Weeks before" lists up to seven older ones,
  newest first (`89 · 100 · 88 · 64%`), so you can see whether your plan is the
  right size. It counts all models. The percent is the last one the widget saw
  before the reset, so it can be slightly low, and a week whose reset the
  widget never saw is missing. When the newest kept week is not the one just
  before this one, it is named by its end date instead ("Week to Nov 30").
  They are kept in `budget-history.json` next to
  `budget.json`; delete it to start over.

<img src="screenshots/graph-today.png" width="500" alt="Today view: Saturday is greyed out as a day off, Wednesday went over its share, today has 13.3%">

**Today view.** Sat is marked off and greyed out, so the other six days get
16.7% each instead of 14.3%. Wed used 20%, more than its own share, and
turned red. Today's column is outlined at its 16.7%, the red cap on top is
the 3.3% still owed from Wed, and the bar inside is what today has used so
far. The stats box spells it out: 16.7% − 3.3% = 13.3% for today.

<img src="screenshots/graph-balance.png" width="500" alt="Balance view: Wednesday ended 3 points behind, today ends 2 ahead">

**Balance view.** The same week as a running balance. Wed ended 3 points
behind (red), and today ends 2 points ahead if nothing more is used.
- **Day boundaries.** A day runs from the weekly reset's clock time to the
  same time the next day, so the last day ends exactly at the weekly reset.
  With a Tuesday 21:00 reset, "Sun" is Saturday 21:00 to Sunday 21:00. Each
  day is named after the date it mostly covers. Under the meter, "Day resets
  in" counts down to the next boundary.

The headline numbers only need
the current weekly percentage, so they are right from the first minute. The
per-day bars need to know the weekly percentage at the start of each day,
which the widget records in
`~/.local/state/omarchy/agents/budget.json` (honours `XDG_STATE_HOME`). A day
the shell never ran on is merged into the next recorded day. Before the first
recorded day of a week, earlier use shows in no bar, but the totals still
count it. The budget is shown for Claude only.

### Model-scoped limits (Fable)

Besides the session and the week, Anthropic can send a limit for one model,
such as **Fable Weekly**. On Max, Fable may use up to half of the weekly
limit. It is a slice of the week, not a pool of its own, and filling it only
means switching to another model. So it never turns the pill red and
is never named as "Closest to limit". It keeps its own row under LIMITS, and
from 85% a yellow or red line there says "Fable capped (…%), switch model
for …".

The budget follows Claude Code's default model, the `model` in
`~/.claude/settings.json` (`CLAUDE_CONFIG_DIR` is honoured; `/model` writes it
too). When the default is Fable, the graph, the big number and the pill use
the Fable limit: the header reads "DAILY BUDGET · FABLE" and the pill's lower
half reads `fable`. With any other default they use the week as before. Both
budgets are recorded all the time, the Fable one in `budget-fable.json` with
its own days off, so switching shows a full week straight away. A session
started with `--model` does not change the settings file, so the widget
cannot see it.

### Where reset times come from

Nothing about the reset is configured or hardcoded. Every refresh, Omarchy's
`omarchy-agent-usage-claude` collector asks Anthropic's OAuth usage endpoint
(`api.anthropic.com/api/oauth/usage`) and writes each window's `resetsAt`
into the Claude record in `~/.local/state/omarchy/agents/usage/`. The widget reads it from there:

- **5h session.** The countdown is that window's `resetsAt`. It is not
  rounded to the hour, because the server does not round it either.
- **Weekly.** Anthropic gives every account a fixed day and time of its own
  (support.claude.com: "a fixed time each week that is assigned to your
  account"). The widget takes it from the weekly `resetsAt`, so one account
  can reset on Tuesday at 21:00 and another on Friday at 08:00.
- **Daily budget.** Each day starts at the weekly reset's local clock
  time. The boundaries are recomputed from the weekly `resetsAt` on every
  refresh and shown in your system time zone. Any reset hour, weekday and
  time zone works, including half-hour offsets. Across a DST change one day
  runs 23 or 25 hours so the others keep the same clock time, and a clock time
  the change skips moves next to the gap.

If a reset jumps by more than an hour, the widget treats it as a new week
and drops the old days. A free early refill (Settings > Usage) lowers the
percentage but leaves the reset time alone, so it counts as unused budget.

A plan change (Pro to Max, or back) also keeps the reset time, but puts the
percentage on the new plan's scale, usually back near zero. Counted as a
refill, that would hand today every earlier day's share at once. So when the
plan in the panel's header changes and stays changed for two distinct records
(refreshes), the week restarts that day: earlier days are dropped, and what
the new plan has
left is split evenly over the days that remain (days off still count). The
restart is kept in `budget.json` and cleared at the next weekly reset.

Right after an upgrade, Claude Code's login file still names the old
subscription until the next `/login`, while its profile already has the new
tier, so Omarchy's collector reports "Pro 5x". Only Max has a multiplier, so
the widget shows a Pro or Free plan with one as Max.
A window the server does not send is left out: without a 5h limit the 5h
half of the pill shows "—". A missing reset time reads "Reset time
unknown" and never counts down.

In the panel each limit says when it resets, as a countdown and a clock time
(`Resets in 1h 4m · 13:30`, `Resets in 6d 8h · Mon 21:00`). Each meter has a
tick for how much of its time has passed: fill past the tick means you are
using it faster than the window lasts. A model limit such as Fable gets no
tick.

The bar cannot read Claude Code's statusline JSON (`rate_limits.*.resets_at`).
That JSON only goes to a statusline script while a session is running.

## Settings

Settings live in the widget's entry in `~/.config/omarchy/shell.json`:

```bash
omarchy bar set io.github.tonciz.agents-budget refreshIntervalSec 120 --json
```

| Key | Default | What it does |
|---|---|---|
| `refreshIntervalSec` | `60` | How often the limits refresh (a light `--limits-only` run that keeps the pill live). Below 60 s Anthropic may refuse the probes |
| `fullRescanSec` | `600` | How often the full refresh runs, which also rescans the local transcripts for the token tables (the stock widget does everything every 900 s) |
| `providers` | all enabled | `{"claude": {"enabled": true}, "codex": {...}, "fireworks": {...}}`. The quick limits refresh only runs the enabled providers that report limits; the full refresh runs all enabled providers |
| `syncMode` | `"Off"` | `"On"` writes this machine's snapshot and merges the others |
| `syncDir` | `""` | A folder synced by Syncthing, Dropbox, rsync, ... |
| `syncFileName` | `<hostname>.json` | This machine's snapshot file |
| `syncDeviceId` | hostname | Stable device name inside the snapshot |

With sync on, anyone who can write to `syncDir` decides what the shell reads,
so the merge is bounded: only regular `*.json` files (no symlinks or
devices), at most 16 of them, each skipped above 128 KiB, and within a file
at most 32 agents, 64 models, 1000 active dates and 31 recent days. A real
snapshot is a few KB. Anything past a limit is ignored, never an error.

## Interactions

- Bar: left click opens the panel, right click launches your default agent
  (`omarchy default agent claude`), middle click switches the battery view.
- Panel header: the star is filled on the default agent. Click an empty one
  to make that tab's agent the default; the pill follows. Claude, Codex and
  OpenCode have one. The daily budget in the panel follows the tab you read.
  Hovering the pill says what is left today and what middle click switches to.
- Budget graph: left click switches Today and Balance views, right click a
  day marks it off.
- Panel keyboard: Tab and Shift+Tab walk the controls (the subscription
  chips when there is more than one, the budget graph, the days, and the
  switches, and the star) and wrap inside the panel. This differs from Omarchy's own
  panels, where Tab moves to the neighboring bar panel; here it only does
  that on a tab with no controls at all. A clear outline shows where you are. Enter or
  Space presses it: on the graph it switches Today and Balance, on the days it
  marks the chosen day off or back on (`x` or Delete too), on a switch it
  flips it. With nothing selected Enter refreshes. On the days `h`/`l` or
  Left/Right pick the day (today or later); everywhere else they switch
  subscription. A held key counts once. `r` refreshes, `j`/`k` scroll, Esc
  closes.
- IPC: `omarchy-shell io.github.tonciz.agents-budget <open|close|toggle|refresh|next>`.

## How it works, and what can break

This is a clone of Omarchy's first-party `omarchy.agents` plugin
(`omarchy plugin clone`). `Agent.qml` adds only stock's reload fix
(omarchy #9974): the usage update replaces each record with an atomic `mv`,
which can leave a file watch dead, so `Main.qml` reloads every record after
each update run. `Main.qml` otherwise differs in the two refresh timers
(see Settings), the bounded sync merge and the plan label fix (both above);
the bar pill, colors and budget are all in `Panel.qml`. The
data comes from Omarchy's own collectors (`omarchy-agent-usage-update` and
the per-agent `omarchy-agent-usage-*` scripts), which write one JSON record
per agent to `~/.local/state/omarchy/agents/usage/`.

It uses Omarchy's internal shell components (`qs.Commons`, `qs.Ui`), which
are not a promised API. An Omarchy update can rename something this plugin
relies on, and fixes Omarchy makes to its own Agents widget do not reach this
copy. If the widget stops loading after an update, check
`journalctl --user -u omarchy-shell` and open an issue.

## Credits

Based on the Agents plugin from [Omarchy](https://github.com/omacom/omarchy)
by David Heinemeier Hansson and contributors, MIT licensed. See `LICENSE`.
