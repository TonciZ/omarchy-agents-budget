# 0005. The pill follows the default agent, and Codex gets its own budget

Status: accepted

## Decision

The bar pill shows the default agent's limits: Codex when `~/.config/omarchy/defaults/agent` says `codex`, Claude for anything else. That file is what right click and the agent shortcut already open, so one choice drives both. It is always read from `$HOME/.config`, because `omarchy-default-agent` writes it there whatever `XDG_CONFIG_HOME` says. A small mark of that agent sits left of the pill so it is clear whose numbers they are. The file can be replaced instead of rewritten, which kills a file watch, so it is also re-read when the Claude record changes and on the 30 s clock. A letter or a sign on the pill itself was rejected for the same reason it was for Fable: at the pill's size it reads as part of the number.

Codex has the same daily budget as Claude (days, carry-over, days off, past weeks) in its own files, `budget-codex.json` and `budget-codex-history.json`. Pointing the existing Claude track at Codex's window was rejected: its reset time differs by more than an hour, which the track reads as a new week, and that would end Claude's week early, write a false week into its history and drop its days. All three tracks (Claude all models, the Claude model limit, Codex) run all the time, whatever the pill shows, because a track only learns what a day used by being there when it happens. Each track takes its plan label from its own agent's record, so a Codex plan never looks like a Claude plan change.

Two choices are kept apart. The pill follows the default agent. The panel's daily budget follows the tab being read, so Codex's budget can be checked without switching the pill.

"Tell me when ... is back" is one switch for both agents. Each agent waits on its own used-up windows, kept as `<agent>|<title>`, and gets its own notification ("Codex is back"). A single list for whatever the pill shows was rejected: after a switch it would compare Claude's used-up windows with Codex's free ones and send a false "Claude is back". The 5h burn-rate samples carry the agent they came from, and samples from the other agent are dropped, so a switch cannot draw chevrons from two agents' numbers.

The star in the panel header is back from stock: filled on the default agent, and an empty one makes that tab's agent the default without opening it, for Claude, Codex and OpenCode. Local models get none, because their default also needs a model. On Omarchy versions whose `omarchy-default-agent` has `--select`, the star runs it. Older ones (4.0.6) have no such flag, and a plain call would open the agent, so there the star writes the one-line default file itself. The button leaves out `outlined`, which 4.0.6's `PanelActionButton` lacks.
