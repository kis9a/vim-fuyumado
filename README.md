# vim-fuyumado

A winter window for a Vim left open on a December night.

![vim-fuyumado](doc/images/demo.gif)

`:Fuyumado` fills the window with a winter night. It is already snowing when
it starts, slowly and swaying, over the whole window: far flakes small and
dim, near ones bigger and brighter, now and then one seen as a crystal
for a moment. While your hands rest, the snow piles up
along the bottom of the window as a soft bank of points; now and then a gust
lifts fine snow off it and lays it down further on, so the drifts slowly
wander. Among
the snow, points appear here and there (many of them softly colored: pine,
berry, gold, sky) and drift on a slow, swirling flow; after `:Fuyumado` a few
come at first, then more and more.
When your hands rest, the points
gather, each in its own time, into a loose picture: a Christmas tree with
bulbs, a fire in the open with its sparks, a soft light in the snow, a night
sky with a hazy full moon. No outlines: the points give the colors and the
air of a thing. The picture
holds for a while, glimmering, then comes apart from one side and the
points flow again. The next picture is another one, in another place, where
the window has room.

A few seconds after `:Fuyumado`, as soon as you leave the keys, a first
shooting star comes, a big and long one. Then now and then, when your hands rest (every 10 to 30
seconds), a shooting star
crosses the sky, to the right or to the left, shallow or steep, white, bluish
or pale gold; sometimes two or three come almost at once. Every three to six
minutes of rest a shower comes: four to six fan out from one point of the sky. Faint
stars stay high up, each slowly brighter and dimmer, now and then one flaring
bluish white; a falling flake catches the light for a moment, and points on
the snow at the bottom glint. The night itself goes slowly and all the
time from one color to the next (navy, indigo, violet, deep teal, plum,
blue), 15 to 25 seconds each, dark and a little less dark in turn.

No point is ever drawn on a character of code or between two words: there the
points pass behind it. While you type there are fewer points and everything
moves slowly; a fire or a light tints the snow round it amber, the moon silver;
now and then some snow slides off a branch of the tree; coming back loosens the
picture a little. `:FuyumadoStop` scatters the points and puts the screen back as
it was.
The next time, it begins from nothing.

## A closer look

Diagrams of what is drawn and when (in Japanese; the screen itself is coarser,
one point to a cell).

| | |
|---|---|
| ![The six colors of the night](doc/images/01-night.png) | ![Snow at three depths](doc/images/02-depth.png) |
| The night goes from one color to the next | Snow at three depths |
| ![The four pictures](doc/images/03-pictures.png) | ![The life of a picture](doc/images/04-cycle.png) |
| The pictures the points gather into | The life of a picture |
| ![Typing, idle, away, back](doc/images/05-states.png) | ![Shooting stars](doc/images/06-meteors.png) |
| Typing, idle, away and back | Shooting stars and showers |
| ![The bank of snow](doc/images/07-snowbank.png) | ![Never on code](doc/images/08-behind.png) |
| The bank, the wind, the lights | Never drawn on code |
| ![Three layers](doc/images/09-layers.png) | ![The frames](doc/images/10-frames.png) |
| Three layers, back to front | How often a frame comes |
| ![Start and stop](doc/images/11-openclose.png) | |
| From :Fuyumado to :FuyumadoStop | |

## Requirements

Vim 9.1 or later with `+timers`, `+popupwin`, `+textprop`, `+float` and
`+reltime` (the normal, big and huge builds have them), and
`set encoding=utf-8`.

Tested on macOS with Vim 9.1.754 (the one that comes with macOS) and Vim
9.2.750 (Homebrew), in a terminal. gVim, Linux and Windows have not been
tried. It does not run in Neovim, and says so when it is loaded there.

`set termguicolors` is recommended: without it the window does not turn to
night, and the points use the nearest of the 256 colors.

## Install

With [vim-plug](https://github.com/junegunn/vim-plug):

```vim
Plug 'kis9a/vim-fuyumado'
```

With Vim's own packages:

```sh
git clone (the address of this repository) \
  ~/.vim/pack/plugins/start/vim-fuyumado
vim -u NONE -c 'helptags ~/.vim/pack/plugins/start/vim-fuyumado/doc' -c q
```

## Use

```vim
:Fuyumado         " start
:FuyumadoStop     " the points scatter, then everything back as it was
:FuyumadoStop!    " back at once
:FuyumadoStats    " average and maximum time of one frame
```

## Options

The defaults:

```vim
let g:fuyumado_layers = ['stars', 'snow', 'room']
let g:fuyumado_room_items = ['tree', 'fire', 'light', 'stars']
let g:fuyumado_meteor_interval = [10, 30]  " seconds of rest between shooting stars
let g:fuyumado_twinkle = 1             " 0: no faint stars, no glints on the snow
let g:fuyumado_snow_density = 1.0
let g:fuyumado_snow_wind = 1           " gusts that blow fine snow off the bank; 0 turns them off
let g:fuyumado_tempo = 1.0             " 3 runs the phases three times as fast
let g:fuyumado_idle_sec = 30           " when your hands count as at rest
let g:fuyumado_night_bg = '#0b1026'    " '' keeps the colors of the colorscheme
let g:fuyumado_night_shift_sec = [15, 25]  " seconds the night takes to its next color; 0 keeps it still
let g:fuyumado_interval_ms = 120       " time between frames
let g:fuyumado_rest_ms = 240           " ... while the picture is held and your hands rest; 0: always interval_ms
let g:fuyumado_frame_budget_ms = 12    " time the layers may take in one frame
let g:fuyumado_pause_unfocused = 1     " 0 keeps moving while the terminal is behind others
```

See `:help fuyumado` for all of them and for how to write a layer.

Each `:Fuyumado` begins from nothing.

## Known limits

- Points are drawn in the current window only.
- With a light colorscheme the window still turns to night; text colors that
  could not be read there are lifted until they can.
- A mouse click on a point does not move the cursor.
- In tmux, and in terminals without synchronized updates, the cursor is
  replaced by a cell in the colors of `Cursor` while you rest, so that it does
  not blink. `g:fuyumado_cursor` has other ways.
- A cell with a point has the background of `Normal`, also on the cursor line.
- A mark that has no event (a fold, virtual text) may be covered until the
  next frame, 120 ms.

More in `:help fuyumado-limits`.

## Test

```sh
sh test/run.sh            # every file, with the vim in $PATH
sh test/run.sh /usr/bin/vim screen room    # with another, some of them
V=1 sh test/run.sh        # one line per check
```

Is one version heavier than another? `test/bench/run.sh` runs both in turns, in
a terminal of their own, next to a Vim without the plugin, and only calls a
difference one when it is larger than the spread of the runs:

```sh
sh test/bench/run.sh                   # the latest tag (or HEAD~1) and the working tree
sh test/bench/run.sh --quick v1 v2     # any two versions, in about a minute
sh test/bench/run.sh --fail-over 20    # exit 1 when something is heavier by more
```

## License

MIT
