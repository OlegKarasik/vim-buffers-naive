scriptencoding utf-8

let s:separator = exists('+shellslash') && !&shellslash ? '\' : '/'

function! s:IsProjectBoundary(path) abort
  let l:type = getftype(a:path)
  if l:type ==# 'dir'
    return v:true
  endif
  if l:type ==# 'file'
    let l:name = fnamemodify(a:path, ':t')
    if l:name ==# '.git'
      let l:lines = readfile(a:path, '', 1)
      return !empty(l:lines) && l:lines[0] =~# '^gitdir:'
    endif
    return v:false
  endif
  return v:false
endfunction

function! s:FindProjectRoot(path, cache) abort
  let l:current_path = fnamemodify(a:path, ':p')
  let l:directory = getftype(l:current_path) ==# 'dir' 
      \ ? l:current_path 
      \ : fnamemodify(l:current_path, ':h')

  let l:visited = []
  let l:root = ''

  while !empty(l:directory)
    if has_key(a:cache, l:directory)
      let l:root = a:cache[l:directory]
      break
    endif
    call add(l:visited, l:directory)

    if s:IsProjectBoundary(fnamemodify(l:directory . '/.git', ':p'))
      let l:root = fnamemodify(l:directory, ':p')
      break
    endif

    let l:parent = fnamemodify(l:directory, ':h')
    if l:parent ==# l:directory
      break
    endif
    let l:directory = l:parent
  endwhile

  for l:dir in l:visited
    let a:cache[l:dir] = l:root
  endfor

  return l:root
endfunction

function! s:FindFileBuffers() abort
  let l:buffers  = []

  let l:cwd_path  = fnamemodify(getcwd(), ':p')
  let l:home_path = fnamemodify(expand('~'), ':p')

  let l:project_cache = {}

  for l:info in getbufinfo({'buflisted': 1})
    if getbufvar(l:info.bufnr, '&buftype') !=# ''
      continue
    endif

    let l:name = l:info.name
    if empty(l:name)
      continue
    endif

    let l:file_path = fnamemodify(l:name, ':p')
    let l:file_type = getftype(l:file_path)

    if l:file_type !=# 'file' && l:file_type !=# 'link'
      continue
    endif

    let l:project_path = s:FindProjectRoot(l:file_path, l:project_cache)

    call add(l:buffers, {
          \ 'bufnr': l:info.bufnr,
          \ 'lused': l:info.lastused,
          \ 'cwd_path': l:cwd_path,
          \ 'home_path': l:home_path,
          \ 'project_path': l:project_path,
          \ 'file_path': l:file_path,
          \ 'file_name': fnamemodify(l:file_path, ':t'),
          \ })
  endfor

  call sort(l:buffers, {x, y -> x.lused != y.lused
        \ ? (x.lused > y.lused ? -1 : 1)
        \ : (x.bufnr > y.bufnr ? -1 : (x.bufnr < y.bufnr ? 1 : 0))})

  return l:buffers
endfunction

function! s:EnrichFileBufferWithRelativePath(item) abort
  let l:file_path      = a:item.file_path
  let l:relative_paths = #{ ALL: l:file_path }

  let l:shortcuts = [
        \ a:item.cwd_path,     'PWD',
        \ a:item.project_path, 'PROJECT',
        \ a:item.home_path,    'HOME',
        \ ]

  let l:i = 0
  while l:i < len(l:shortcuts)
    let l:root = l:shortcuts[l:i]
    let l:name = l:shortcuts[l:i + 1]

    if !empty(l:root) && stridx(l:file_path, l:root) ==# 0
      let l:relative_paths[l:name] = l:file_path[strlen(l:root):]
    endif

    let l:i += 2
  endwhile

  let a:item.relative_paths = l:relative_paths
  return a:item
endfunction

function! s:EnrichFileBufferWithActiveFlag(item) abort
  if !empty(win_findbuf(a:item.bufnr))
    let a:item.is_active = v:true
  else
    let a:item.is_active = v:false
  endif
  return a:item
endfunction

function! s:EnrichFileBufferWithModifiedFlag(item) abort
  let a:item.is_modified = getbufvar(a:item.bufnr, '&modified') == 1 ? v:true : v:false
  return a:item
endfunction

function! vim_buffers_naive#buffers#GetFileBuffers() abort
  let l:buffers = s:FindFileBuffers()

  for i in range(0, len(l:buffers) - 1)
    let l:buffers[i] = s:EnrichFileBufferWithActiveFlag(l:buffers[i])
    let l:buffers[i] = s:EnrichFileBufferWithModifiedFlag(l:buffers[i])
    let l:buffers[i] = s:EnrichFileBufferWithRelativePath(l:buffers[i])
  endfor

  let l:idx_format  = '%0' . len(string(len(l:buffers))) . 'd'

  let l:output = {}
  for i in range(0, len(l:buffers) - 1)
    let l:relative_paths = l:buffers[i].relative_paths

    for [key, path] in items(l:relative_paths)
      if !has_key(l:output, key)
        let l:output[key] = []
      endif
      call add(
            \ l:output[key],
            \ #{
            \     idx: printf(l:idx_format, len(l:output[key]) + 1),
            \     path: path,
            \     item: l:buffers[i]
            \  })
    endfor
  endfor

  return l:output
endfunction
