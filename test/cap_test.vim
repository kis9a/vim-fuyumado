execute 'source' fnameescape(expand('<sfile>:p:h') . '/helper.vim')

" A frame may change only so many cells.  What is in front (a shooting star)
" comes first, but it must not take them all: the snow behind it would stand
" still while the star flies.
func s:Main() abort
  enew!
  call setline(1, ['x'])
  redraw
  let ctx = fuyumado#screen#Look()
  call fuyumado#overlay#HideAll()
  let front = map(range(40), '[2 + v:val / 20, 10 + v:val % 20, "*", "Normal", 80]')
  let back = map(range(20), '[12 + v:val / 10, 10 + v:val % 10, "·", "Normal", 10]')
  let n = fuyumado#overlay#Draw(ctx, front + back, 20)
  call Check('the front is all drawn', n >= 40, n)
  call Check('and the back still gets two thirds of the cap', n >= 40 + 13, n)
  " (from nothing again: after a hide all would come back at once)
  call fuyumado#overlay#Close()
  let n = fuyumado#overlay#Draw(ctx, map(range(5), '[2, 10 + v:val, "*", "Normal", 80]') + back, 20)
  call Check('with a little in front, the cap is as it was', n == 20, n)
  " after a hide, all comes back at once
  call fuyumado#overlay#HideAll()
  let n = fuyumado#overlay#Draw(ctx, front + back, 20)
  call Check('after a hide, all at once', n == 60, n)
  call fuyumado#overlay#Close()
endfunc

call Main(function('s:Main'))
