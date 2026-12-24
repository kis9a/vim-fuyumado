vim9script
# A layer for the tests: fails where it is told to.

export def Init(name: string, ctx: dict<any>)
  Do('Init')
enddef

export def Update(name: string, ctx: dict<any>)
  Do('Update')
enddef

export def Cells(name: string, ctx: dict<any>): list<list<any>>
  Do('Cells')
  return get(g:, 'bad_cells', [])
enddef

export def BackKey(name: string, ctx: dict<any>): string
  return ''
enddef

export def Back(name: string, ctx: dict<any>): list<list<any>>
  return []
enddef

export def Event(name: string, event: string, info: dict<any>)
  Do('Event')
enddef

export def Clear(name: string)
  Do('Clear')
enddef

def Do(where: string)
  if get(g:, 'bad_in', '') == where
    throw 'bad ' .. where
  endif
enddef
