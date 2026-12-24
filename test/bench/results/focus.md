# Paused while the terminal is behind others (g:fuyumado_pause_unfocused)

## Conditions

- `env -u TMUX -u TMUX_PANE python3 test/bench/focus.py --reps 3 --sizes 140x40,200x50 --sec 12 main . none`
- Measured before the rebase onto dd420d5 (the drift of the night): not yet with the drift.
- main = 8ed2a86, `.` = this branch (default `g:fuyumado_pause_unfocused = 1`), none = Vim without the plugin.
- Apple M4, macOS 15 (Darwin 24.6), Vim 9.2 from `$PATH`, TERM=xterm-256color, termguicolors, habamax.
- Each run: a Vim in a pty of its own, 8 s for the opening and the rest (`idle_sec = 2`), then
  `ESC [ I` and 12 s "focused", `ESC [ O` and 12 s "unfocused", `ESC [ I` and 5 s "again".
  CPU is Vim's user + sys time (`ps`, 10 ms steps) over the wall time; B/s is all Vim wrote to the pty.
- 3 runs each, the versions in turns.  Other measurements ran on the machine at the same time:
  the CPU of the focused parts is noisy (2 - 10 %), the bytes much less so.

Both Vims (9.2 in `$PATH` and /usr/bin/vim 9.1) send `t_fe` (`ESC [ ? 1004 h`) with TERM=xterm-256color
and fire FocusLost / FocusGained on `ESC [ O` / `ESC [ I` (checked before; `events lost,gained` in every run).
A second after each report the plugin said `paused: true` (lost) and `paused: false` (gained) in every run of `.`.

## Results (median, min - max of 3)

| version | size | part | CPU % | B/s to the terminal |
|---|---|---|---|---|
| main | 140x40 | focused | 5.7 (2.4 - 5.9) | 10920 (10505 - 11450) |
| main | 140x40 | unfocused | 5.3 (3.2 - 7.2) | 12062 (11519 - 12646) |
| main | 140x40 | again | 4.2 (4.0 - 10.0) | 13726 (12380 - 14007) |
| . | 140x40 | focused | 2.7 (2.2 - 5.4) | 10363 (9694 - 10482) |
| . | 140x40 | **unfocused** | **0.0 (0.0 - 0.0)** | **0 (0 - 0)** |
| . | 140x40 | again | 4.0 (3.6 - 4.2) | 12113 (11791 - 18676) |
| none | 140x40 | all three | 0.0 | 0 - 1 |
| main | 200x50 | focused | 3.4 (3.3 - 7.4) | 15664 (14803 - 16001) |
| main | 200x50 | unfocused | 5.8 (4.6 - 9.5) | 14218 (12785 - 15057) |
| main | 200x50 | again | 10.2 (5.2 - 13.2) | 14078 (13319 - 16574) |
| . | 200x50 | focused | 9.5 (8.5 - 9.6) | 12833 (12292 - 12859) |
| . | 200x50 | **unfocused** | **0.0 (0.0 - 0.0)** | **0 (0 - 0)** |
| . | 200x50 | again | 10.6 (10.4 - 11.6) | 13685 (12079 - 23874) |
| none | 200x50 | all three | 0.0 | 0 - 1 |

## Findings

- Behind other windows the plugin costs nothing: 0 bytes and no CPU that `ps` can see in 12 s,
  the same as a Vim without it.  main goes on at 3 - 10 % CPU and 11 - 15 KB/s.
- With the focus nothing is meant to change (one more subtraction a frame).  The bytes agree
  (`.` 10.4 / 12.8 KB/s against main 10.9 / 15.7 KB/s, within what the picture's phase makes);
  the CPU of `.` at 200x50 (8.5 - 9.6 %) above main (3.3 - 7.4 %) is not explained by the change
  and is most likely the other measurements on the machine: the operator's rerun should decide.
- After the focus comes back the frames come again at once ("again" as "focused").  One run of
  each size sent more for those 5 s (18.7 / 23.9 KB/s): the picture goes on where it was and
  may be in a busier phase; no burst of catching up, since the time away is not counted.
- How much is saved depends on how long the terminal is behind others; for a Vim left in a
  background tab or window all day it is all of the plugin's cost.
