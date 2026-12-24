vim9script
# A layer for the tests: a point in every cell of the window.

export def Init(name: string, ctx: dict<any>)
enddef

export def Update(name: string, ctx: dict<any>)
enddef

export def Cells(name: string, ctx: dict<any>): list<list<any>>
  var out: list<list<any>> = []
  for r in range(-1, ctx.rows)
    for c in range(-1, ctx.cols)
      add(out, [r, c, '•', 'Special'])
    endfor
  endfor
  return out
enddef
