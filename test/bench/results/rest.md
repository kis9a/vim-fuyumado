# g:fuyumado_rest_ms

While the room's picture is held (phase `hold`), the hands rest (idle or
away) and no shooting star is in the sky, the timer runs at `rest_ms` (240)
instead of `interval_ms` (120).  The snow takes a step twice as long, so it
falls as fast.  A key, a shooting star or the picture falling apart bring
120 ms back at once (`test/rest_test.vim`).

## Conditions

- `env -u TMUX -u TMUX_PANE python3 test/bench/rest.py --reps 3` (`test/bench/rest.vim` is the scenario).
- One Vim per run in a pty, `-Nu test/bench/rest.vim -i NONE -n`, habamax, termguicolors, 300 lines of text. All three layers, `idle_sec` 0, `room_hold_sec` 100000; after 2 s the room is put into `hold`, after 12 s the 20 s of measuring begin. The plugin's own timer runs, shooting stars on (10 to 30 s apart).
- off = `rest_ms` 0, on = the default. Median of 3, the runs in brackets. Vim 9.2, macOS arm64.

## Numbers

| size | trial | | CPU % | B/s | frames/s | ms/frame | state, phase, timer | night steps/min |
|---|---|---|---|---|---|---|---|---|
| 140x40 | rest | off | 10.8 (10.7/11.8/10.8) | 26761 (28723/26761/26318) | 7.5 (7.5/7.5/7.6) | 11.80 (11.78/13.04/11.80) | idle hold 120 | 21/21/21 |
| 140x40 | rest | on | 7.6 (7.7/7.4/7.6) | 22277 (21080/22299/22277) | 4.5 (4.4/4.6/4.5) | 13.92 (14.11/12.84/13.92) | idle hold 240 | 21/21/21 |
| 200x50 | rest | off | 13.1 (12.7/15.3/13.1) | 37929 (37799/37929/38274) | 7.4 (7.4/7.2/7.4) | 14.56 (14.19/17.49/14.56) | idle hold 120 | 21/21/21 |
| 200x50 | rest | on | 8.8 (9.9/8.5/8.8) | 30022 (30171/30022/29600) | 4.3 (4.2/4.3/4.3) | 16.98 (18.74/16.03/16.98) | idle hold 240 | 18/21/21 |

## Findings

- About a third less CPU (10.8 → 7.6 %, 13.1 → 8.8 %) and 17–21 % fewer bytes.
- The work of one frame grows a little (the snow moves two steps' worth), there are fewer of them.
- Fewer bytes are saved than the frames suggest: the night's drift (21 steps a minute) redraws the whole terminal each step, at any rate.
