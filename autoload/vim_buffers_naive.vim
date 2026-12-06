scriptencoding utf-8

let s:constant_tabs = ['PWD', 'PROJECT', 'HOME', 'ALL']
let s:constant_titles = [
      \ 'Buffers List: [PWD] PROJECT HOME ALL',
      \ 'Buffers List: PWD [PROJECT] HOME ALL',
      \ 'Buffers List: PWD PROJECT [HOME] ALL',
      \ 'Buffers List: PWD PROJECT HOME [ALL]',
      \ ]
let s:constant_all_tab_idx = index(s:constant_tabs, 'ALL')
let s:constant_empty_text = 'No buffers'
let s:constant_title_width = max(map(copy(s:constant_titles), 'strdisplaywidth(v:val)'))
let s:constant_popup_max_width = 100
let s:constant_popup_max_height = 10
let s:constant_popup_width_margin = 20
let s:constant_path_separator = exists('+shellslash') && !&shellslash ? '\' : '/'
let s:constant_ellipsis = '...'

let s:constant_key_cursor = {
      \ 'j': 1,
      \ "\<Down>": 1,
      \ 'k': -1,
      \ "\<Up>": -1,
      \ }

let s:constant_key_jump = {
      \ 'u': 'half_up',
      \ 'd': 'half_down',
      \ 'g': 'first',
      \ 'G': 'last',
      \ }

let s:constant_key_tabs = {
      \ 't': 1,
      \ 'T': -1,
      \ }

function! s:ResetState() abort
  let s:popup_id = -1
  let s:source_winid = -1
  let s:tab_idx = s:constant_all_tab_idx
  let s:all_buffers = {}
  let s:all_lines = {}
  let s:selected_idx = 0
  let s:top_idx = 0
  let s:popup_width = 1
  let s:popup_height = 1
endfunction

function! s:BuildLines() abort
  let s:all_buffers = vim_buffers_naive#buffers#GetFileBuffers()
  let s:all_lines = {}

  let l:all_rows = {}
  for l:tab in s:constant_tabs
    let l:entries = get(s:all_buffers, l:tab, [])
    let l:all_rows[l:tab] = empty(l:entries) ? [[s:constant_empty_text, '']] : map(copy(l:entries),
          \ {_, e -> [printf('%s %s%s ', e.idx,
          \     e.item.is_modified ? '+' : ' ',
          \     e.item.is_active ? '*' : ' '), e.path]})
  endfor

  let l:max_width = max([1, min([s:constant_popup_max_width, &columns - s:constant_popup_width_margin])])
  let l:min_width = min([s:constant_title_width, l:max_width])
  let l:content_width = 0
  let l:content_height = 0
  for l:rows in values(l:all_rows)
    let l:content_width = max([l:content_width] + map(copy(l:rows), 'strdisplaywidth(v:val[0] . v:val[1])'))
    let l:content_height = max([l:content_height, len(l:rows)])
  endfor
  let s:popup_width = max([l:min_width, min([l:max_width, l:content_width])])
  let s:popup_height = min([s:constant_popup_max_height, l:content_height])

  for [l:tab, l:rows] in items(l:all_rows)
    let s:all_lines[l:tab] = map(l:rows, {_, r -> s:FitLine(r[0], r[1])})
  endfor
endfunction

function! s:FitLine(prefix, path) abort
  let l:line = a:prefix . a:path
  if strdisplaywidth(l:line) > s:popup_width
    let l:segments = split(a:path, '\V' . escape(s:constant_path_separator, '\'), 1)
    let l:name = remove(l:segments, -1)
    let l:keep = len(l:segments) - 1
    while l:keep >= 0 && strdisplaywidth(l:line) > s:popup_width
      let l:kept = l:keep > 0 ? l:segments[: l:keep - 1] : []
      let l:line = a:prefix . join(l:kept + [s:constant_ellipsis, l:name], s:constant_path_separator)
      let l:keep -= 1
    endwhile
  endif
  if strdisplaywidth(l:line) > s:popup_width
    let l:width = max([0, s:popup_width - strdisplaywidth(s:constant_ellipsis)])
    let l:line = strcharpart(l:line, 0, l:width)
    while strdisplaywidth(l:line) > l:width
      let l:line = strcharpart(l:line, 0, strchars(l:line) - 1)
    endwhile
    let l:line .= s:constant_ellipsis
  endif
  return l:line . repeat(' ', max([0, s:popup_width - strdisplaywidth(l:line)]))
endfunction

function! s:GetActiveBuffers() abort
  return get(s:all_buffers, s:constant_tabs[s:tab_idx], [])
endfunction

function! s:GetActiveLines() abort
  return s:all_lines[s:constant_tabs[s:tab_idx]]
endfunction

function! s:GetActivePopupOptions() abort
  return {
        \ 'title': s:constant_titles[s:tab_idx],
        \ 'minwidth': s:popup_width,
        \ 'maxwidth': s:popup_width,
        \ 'minheight': s:popup_height,
        \ 'maxheight': s:popup_height,
        \ }
endfunction

function! s:ActionMoveActiveTab(delta) abort
  let l:count = len(s:constant_tabs)
  let s:tab_idx = (s:tab_idx + a:delta + l:count) % l:count
  let s:selected_idx = 0
  let s:top_idx = 0
  call s:RenderPopup()
endfunction

function! s:ActionMoveActiveSelection(delta) abort
  let l:buffers = s:GetActiveBuffers()
  let l:count = len(l:buffers)
  if l:count == 0
    return
  endif

  let l:index = (s:selected_idx + a:delta + l:count) % l:count

  if l:index !=# s:selected_idx
    let s:selected_idx = l:index
    call s:RenderPopup()
  endif
endfunction

function! s:ActionJumpActiveSelection(jump) abort
  let l:count = len(s:GetActiveBuffers())
  if l:count == 0
    return
  endif

  let l:half = max([1, s:popup_height / 2])
  if a:jump ==# 'half_up'
    let l:index = s:selected_idx - l:half
  elseif a:jump ==# 'half_down'
    let l:index = s:selected_idx + l:half
  elseif a:jump ==# 'first'
    let l:index = 0
  else
    let l:index = l:count - 1
  endif
  let l:index = max([0, min([l:index, l:count - 1])])

  if l:index !=# s:selected_idx
    let s:selected_idx = l:index
    call s:RenderPopup()
  endif
endfunction

function! s:ActionOpenSelectedBuffer() abort
  let l:buffers = s:GetActiveBuffers()
  if empty(l:buffers)
    echohl WarningMsg
    echomsg 'No file buffers available'
    echohl None
    return
  endif

  let l:bufnr = l:buffers[s:selected_idx].item.bufnr
  let l:winid = s:source_winid
  call popup_close(s:popup_id)

  if l:winid > 0
    call win_gotoid(l:winid)
  endif
  execute 'buffer ' . l:bufnr
endfunction

function! s:ActionCloseSelectedBuffer() abort
  let l:buffers = s:GetActiveBuffers()
  if empty(l:buffers)
    return
  endif

  let l:bufnr = l:buffers[s:selected_idx].item.bufnr
  try
    execute 'bdelete ' . l:bufnr
  catch
    echohl WarningMsg
    echomsg substitute(v:exception, '^Vim\%((\a\+)\)\=:', '', '')
    echohl None
    return
  endtry

  call s:BuildLines()
  let s:selected_idx = max([0, min([s:selected_idx, len(s:GetActiveBuffers()) - 1])])
  call s:RenderPopup()
endfunction

function! s:ActionCloseOtherBuffers() abort
  let l:failed = 0
  for l:entry in s:GetActiveBuffers()
    let l:buf = l:entry.item
    if l:buf.is_active || l:buf.is_modified
      continue
    endif
    try
      execute 'bdelete ' . l:buf.bufnr
    catch
      let l:failed += 1
    endtry
  endfor

  if l:failed > 0
    echohl WarningMsg
    echomsg printf('%d buffer(s) could not be closed', l:failed)
    echohl None
  endif

  call s:BuildLines()
  let s:selected_idx = 0
  call s:RenderPopup()
endfunction

function! s:OnPopupClosed(id, result) abort
  call s:ResetState()
endfunction

function! s:OnPopupKeyPress(id, key) abort
  if a:key ==# "\<Esc>"
    call popup_close(a:id)
  elseif a:key ==# 'x'
    call s:ActionCloseSelectedBuffer()
  elseif a:key ==# 'X'
    call s:ActionCloseOtherBuffers()
  elseif a:key ==# "\<CR>"
    call s:ActionOpenSelectedBuffer()
  elseif has_key(s:constant_key_tabs, a:key)
    call s:ActionMoveActiveTab(s:constant_key_tabs[a:key])
  elseif has_key(s:constant_key_cursor, a:key)
    call s:ActionMoveActiveSelection(s:constant_key_cursor[a:key])
  elseif has_key(s:constant_key_jump, a:key)
    call s:ActionJumpActiveSelection(s:constant_key_jump[a:key])
  endif

  return 1
endfunction

function! s:RenderPopup() abort
  if s:popup_id <= 0
    return
  endif

  let l:top = min([s:top_idx, s:selected_idx])
  let l:top = max([l:top, s:selected_idx - s:popup_height + 1])
  let s:top_idx = max([0, l:top])

  let l:lines = s:GetActiveLines()[s:top_idx : s:top_idx + s:popup_height - 1]
  let l:cursorline = empty(s:GetActiveBuffers()) ? 1 : s:selected_idx - s:top_idx + 1

  call popup_settext(s:popup_id, l:lines)
  call popup_setoptions(s:popup_id, s:GetActivePopupOptions())
  call win_execute(s:popup_id, printf('call cursor(%d, 1)', l:cursorline))
endfunction

function! s:OpenPopup() abort
  if !exists('*popup_create')
    echoerr 'vim-buffers-naive: popup support is required (missing popup_create())'
    return
  endif

  if s:popup_id > 0
    call popup_close(s:popup_id)
  endif

  call s:ResetState()

  let s:source_winid = win_getid()
  let s:popup_id = popup_create([], extend(s:GetActivePopupOptions(), {
        \ 'pos': 'center',
        \ 'padding': [0, 0, 0, 0],
        \ 'border': [1, 1, 1, 1],
        \ 'borderchars': ['─', '│', '─', '│', '┌', '┐', '┘', '└'],
        \ 'mapping': 0,
        \ 'filter': function('s:OnPopupKeyPress'),
        \ 'callback': function('s:OnPopupClosed'),
        \ 'highlight': 'Pmenu',
        \ 'cursorline': 1,
        \ 'zindex': 200,
        \ }))

  call win_execute(s:popup_id, 'setlocal winhighlight=Normal:Pmenu,CursorLine:PmenuSel')

  call s:BuildLines()

  let l:source_bufnr = winbufnr(s:source_winid)
  for l:entry in get(s:all_buffers, 'ALL', [])
    if l:entry.item.bufnr ==# l:source_bufnr
      for l:tab_idx in range(len(s:constant_tabs))
        if has_key(l:entry.item.relative_paths, s:constant_tabs[l:tab_idx])
          let s:tab_idx = l:tab_idx
          break
        endif
      endfor
      break
    endif
  endfor

  call s:RenderPopup()
endfunction

function! vim_buffers_naive#BuffersList() abort
  call s:OpenPopup()
endfunction

function! vim_buffers_naive#register_plug_mappings() abort
  call s:register_plug_mapping('<Plug>(BuffersList)', ':<C-U>call vim_buffers_naive#BuffersList()<CR>')
endfunction

function! s:register_plug_mapping(lhs, rhs) abort
  if empty(maparg(a:lhs, 'n'))
    execute 'nnoremap <silent> ' . a:lhs . ' ' . a:rhs
  endif
endfunction

call s:ResetState()
