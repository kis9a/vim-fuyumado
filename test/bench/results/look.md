# look: fire, light, moon, shooting stars, a quicker night

Condition: `env -u TMUX -u TMUX_PANE python3 test/bench/bench.py --reps 3 --sizes 140x40,200x50 main .`
on macOS, Vim 9.2.750, old = main (dd420d5), new = this branch (abf8a51), 3 runs each,
180 s. Other workers ran benches at the same time: the numbers are a rough guide.
"spread" is how much runs of the same version differ; a difference smaller than it is none.

| size | metric | old | new | diff | spread | verdict |
|---|---|---:|---:|---:|---:|---|
| 140x40 | hold frame p95 ms | 7.11 | 6.57 | -8% | 0.41 | lighter |
| 140x40 | bank frame median ms | 6.19 | 5.87 | -5% | 0.25 | lighter |
| 140x40 | meteor frame median ms | 6.84 | 6.85 | +0% | 0.63 | none |
| 140x40 | meteor frame p95 ms | 12.78 | 13.55 | +6% | 3.30 | none |
| 140x40 | rest sent B/s | 36181 | 42266 | +17% | 1920 | heavier |
| 140x40 | rest largest frame B | 43070 | 39810 | -8% | 2375 | lighter |
| 140x40 | typing sent B/s | 27136 | 25215 | -7% | 2083 | none |
| 140x40 | cpu % | 10.98 | 12.96 | +18% | 4.80 | none |
| 200x50 | hold frame median ms | 8.67 | 8.47 | -2% | 0.38 | none |
| 200x50 | meteor frame median ms | 9.29 | 9.46 | +2% | 0.20 | none |
| 200x50 | meteor frame p95 ms | 11.86 | 11.80 | -0% | 3.32 | none |
| 200x50 | rest sent B/s | 36965 | 47351 | +28% | 2365 | heavier |
| 200x50 | rest largest frame B | 56709 | 57138 | +1% | 1004 | none |
| 200x50 | typing sent B/s | 33633 | 34304 | +2% | 23242 | none |
| 200x50 | cpu % | 12.57 | 13.37 | +6% | 4.39 | none |

All: heavier 2, lighter 5, no difference 73.

## Notes

- The only heavier numbers are the bytes sent at rest.  That is what was asked for:
  the night drifts twice as fast and may step every 1.5 s instead of 2 s, and
  each step makes the terminal draw the whole screen again (it is not cleared
  first).  At rest the steps are about 1.3 to 2 times as many; the rest of the
  frames are the same.  While typing the drift waits, and there is no difference.
- The time of a frame did not change: the fire, the light and the moon have
  about as many points as the hearth and the window had (the arch and the
  frame are gone, the sparks and the ring of the moon are new).
- Shooting stars: 2 or 3 now and then fly at once and they come every 10 - 30 s
  instead of 20 - 40 s.  The frame time while one flies is the same within the
  spread; the max of a meteor frame (+25%) is a single frame and lies inside a
  spread of 10 - 12 ms.
- If the bytes at rest matter, `g:fuyumado_night_drift = 0` keeps the night
  still, as before.
