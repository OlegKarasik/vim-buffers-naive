let s:repo_root = fnamemodify(expand('<sfile>:p'), ':h:h')
set hidden

function! s:cleanup_directory(path) abort
  if isdirectory(a:path)
    call delete(a:path, 'rf')
  endif
endfunction

function! s:create_fixture_directory(name) abort
  let l:path = s:repo_root . '/tests/tmp/' . a:name
  call s:cleanup_directory(l:path)
  call mkdir(l:path, 'p')
  return l:path
endfunction

function! s:close_all_popups() abort
  if !exists('*popup_list')
    return
  endif

  for l:popup_id in popup_list()
    call popup_close(l:popup_id)
  endfor
endfunction

function! s:wipe_file_buffers() abort
  for l:info in getbufinfo({'buflisted': 1})
    if getbufvar(l:info.bufnr, '&buftype') ==# ''
      execute 'silent! bwipeout! ' . l:info.bufnr
    endif
  endfor

  enew
  setlocal buftype=nofile bufhidden=hide noswapfile
endfunction

function! s:reset_ui_state() abort
  call s:close_all_popups()
  call s:wipe_file_buffers()
endfunction

function! s:normalize_path(path) abort
  return fnamemodify(a:path, ':p')
endfunction

function! s:trim_right(text) abort
  return substitute(a:text, '\s\+$', '', '')
endfunction

function! s:get_popup_lines(popup_id) abort
  let l:popup_bufnr = winbufnr(a:popup_id)
  if l:popup_bufnr <= 0
    return []
  endif

  let l:lines = []
  for l:line in getbufline(l:popup_bufnr, 1, '$')
    call add(l:lines, s:trim_right(l:line))
  endfor
  return l:lines
endfunction

function! s:find_buffer_item_by_path(buffers, target_path) abort
  let l:target_path = s:normalize_path(a:target_path)
  for l:item in a:buffers
    if s:normalize_path(get(l:item, 'file_path', '')) ==# l:target_path
      return l:item
    endif
  endfor
  return {}
endfunction

function! s:get_all_items(categories) abort
  return map(copy(a:categories.ALL), {_, v -> v.item})
endfunction

function! s:get_buffer_paths(buffers) abort
  let l:paths = []
  for l:item in a:buffers
    call add(l:paths, s:normalize_path(get(l:item, 'file_path', '')))
  endfor
  return l:paths
endfunction

function! s:open_buffers_list_popup() abort
  call s:close_all_popups()
  let l:before_ids = popup_list()

  silent BuffersList
  let l:after_ids = popup_list()

  for l:popup_id in l:after_ids
    if index(l:before_ids, l:popup_id) < 0
      return l:popup_id
    endif
  endfor

  call assert_false(1, 'Expected BuffersList to open a popup.')
  return -1
endfunction

function! s:autoload_script_local_function(script_local_name) abort
  call vim_buffers_naive#register_plug_mappings()
  let l:function_name = matchstr(execute('function'), '<SNR>\d\+_' . a:script_local_name)
  call assert_notequal('', l:function_name, 'Expected script-local function: ' . a:script_local_name)
  return function(l:function_name)
endfunction

function! s:test_buffers_list_command_is_defined() abort
  call assert_equal(2, exists(':BuffersList'), 'Expected :BuffersList command to be defined.')
endfunction

function! s:test_buffers_list_plug_mapping_is_defined() abort
  call assert_notequal('', maparg('<Plug>(BuffersList)', 'n'), 'Expected <Plug>(BuffersList) mapping to be defined.')
endfunction

function! s:test_buffers_list_plug_mapping_does_not_override_existing_lhs() abort
  silent! nunmap <Plug>(BuffersList)
  execute 'nnoremap <silent> <Plug>(BuffersList) :<C-U>let g:vim_buffers_naive_test_preserved_map = 1<CR>'

  let l:before_rhs = maparg('<Plug>(BuffersList)', 'n')
  call vim_buffers_naive#register_plug_mappings()
  let l:after_rhs = maparg('<Plug>(BuffersList)', 'n')

  call assert_equal(
        \ l:before_rhs,
        \ l:after_rhs,
        \ 'Expected plug mapping registration to preserve existing <Plug>(BuffersList) mapping.')

  silent! nunmap <Plug>(BuffersList)
  call vim_buffers_naive#register_plug_mappings()
  unlet! g:vim_buffers_naive_test_preserved_map
endfunction

function! s:test_get_file_buffers_collects_files_and_marks_active() abort
  let l:fixture_dir = s:create_fixture_directory('get-file-buffers')
  let l:file_one = l:fixture_dir . '/alpha.txt'
  let l:file_two = l:fixture_dir . '/beta.txt'

  try
    call s:reset_ui_state()
    call writefile(['alpha'], l:file_one)
    call writefile(['beta'], l:file_two)

    execute 'edit ' . fnameescape(l:file_one)
    execute 'badd ' . fnameescape(l:file_two)

    let l:buffers = s:get_all_items(vim_buffers_naive#buffers#GetFileBuffers())
    let l:item_one = s:find_buffer_item_by_path(l:buffers, l:file_one)
    let l:item_two = s:find_buffer_item_by_path(l:buffers, l:file_two)

    call assert_false(empty(l:item_one), 'Expected GetFileBuffers to include the first file buffer.')
    call assert_false(empty(l:item_two), 'Expected GetFileBuffers to include the second file buffer.')
    call assert_equal(v:true, l:item_one.is_active, 'Expected current buffer to be marked active.')
    call assert_equal(v:false, l:item_two.is_active, 'Expected non-current buffer to be marked inactive.')
    call assert_equal('alpha.txt', l:item_one.file_name, 'Expected file_name to match first file basename.')
    call assert_equal('beta.txt', l:item_two.file_name, 'Expected file_name to match second file basename.')

    execute 'sbuffer ' . bufnr(l:file_two)
    wincmd p
    let l:buffers = s:get_all_items(vim_buffers_naive#buffers#GetFileBuffers())
    let l:item_two = s:find_buffer_item_by_path(l:buffers, l:file_two)
    call assert_equal(v:true, l:item_two.is_active, 'Expected buffer shown in another window to be marked active.')
  finally
    only
    call s:reset_ui_state()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_get_file_buffers_orders_by_last_used() abort
  let l:fixture_dir = s:create_fixture_directory('get-file-buffers-order')
  let l:file_alpha = l:fixture_dir . '/alpha.txt'
  let l:file_beta = l:fixture_dir . '/beta.txt'
  let l:file_gamma = l:fixture_dir . '/gamma.txt'

  try
    call s:reset_ui_state()
    call writefile(['alpha'], l:file_alpha)
    call writefile(['beta'], l:file_beta)
    call writefile(['gamma'], l:file_gamma)

    execute 'edit ' . fnameescape(l:file_alpha)
    execute 'edit ' . fnameescape(l:file_beta)
    execute 'badd ' . fnameescape(l:file_gamma)

    call assert_equal(
          \ map([l:file_beta, l:file_alpha, l:file_gamma], {_, v -> s:normalize_path(v)}),
          \ s:get_buffer_paths(s:get_all_items(vim_buffers_naive#buffers#GetFileBuffers())),
          \ 'Expected newer buffer first on equal last use, never used buffer last.')

    sleep 1100m
    execute 'buffer ' . bufnr(l:file_alpha)

    call assert_equal(
          \ map([l:file_alpha, l:file_beta, l:file_gamma], {_, v -> s:normalize_path(v)}),
          \ s:get_buffer_paths(s:get_all_items(vim_buffers_naive#buffers#GetFileBuffers())),
          \ 'Expected most recently used buffer first.')
  finally
    call s:reset_ui_state()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_get_file_buffers_rewrites_project_root_prefix() abort
  let l:fixture_dir = s:create_fixture_directory('project-label')
  let l:project_root = l:fixture_dir . '/sample-project'
  let l:file_path = l:project_root . '/src/main.txt'

  try
    call s:reset_ui_state()
    call mkdir(l:project_root . '/.git', 'p')
    call mkdir(fnamemodify(l:file_path, ':h'), 'p')
    call writefile(['main'], l:file_path)
    execute 'edit ' . fnameescape(l:file_path)

    let l:buffers = s:get_all_items(vim_buffers_naive#buffers#GetFileBuffers())
    let l:item = s:find_buffer_item_by_path(l:buffers, l:file_path)

    call assert_false(empty(l:item), 'Expected GetFileBuffers to include the project test file.')
    call assert_equal('src/main.txt', get(l:item.relative_paths, 'PROJECT', ''), 'Expected path relative to the project root.')
  finally
    call s:reset_ui_state()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_get_file_buffers_rewrites_worktree_root_prefix_as_project() abort
  let l:fixture_dir = s:create_fixture_directory('worktree-label')
  let l:main_root = l:fixture_dir . '/main-project'
  let l:worktree_root = l:main_root . '/.worktrees/feature'
  let l:file_path = l:worktree_root . '/src/main.txt'

  try
    call s:reset_ui_state()
    call mkdir(l:main_root . '/.git/worktrees/feature', 'p')
    call mkdir(fnamemodify(l:file_path, ':h'), 'p')
    call writefile(['gitdir: ' . l:main_root . '/.git/worktrees/feature'], l:worktree_root . '/.git')
    call writefile(['main'], l:file_path)
    execute 'edit ' . fnameescape(l:file_path)

    let l:buffers = s:get_all_items(vim_buffers_naive#buffers#GetFileBuffers())
    let l:item = s:find_buffer_item_by_path(l:buffers, l:file_path)

    call assert_false(empty(l:item), 'Expected GetFileBuffers to include the worktree test file.')
    call assert_equal('src/main.txt', get(l:item.relative_paths, 'PROJECT', ''), 'Expected path relative to the worktree root.')
  finally
    call s:reset_ui_state()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_get_file_buffers_lists_file_under_every_matching_root() abort
  let l:fixture_dir = s:create_fixture_directory('cwd-label-inside-project')
  let l:project_root = l:fixture_dir . '/sample-project'
  let l:cwd_root = l:project_root . '/module'
  let l:file_path = l:cwd_root . '/src/main.txt'
  let l:original_cwd = getcwd()

  try
    call s:reset_ui_state()
    call mkdir(l:project_root . '/.git', 'p')
    call mkdir(fnamemodify(l:file_path, ':h'), 'p')
    call writefile(['main'], l:file_path)
    execute 'cd ' . fnameescape(l:cwd_root)
    execute 'edit ' . fnameescape(l:file_path)

    let l:buffers = s:get_all_items(vim_buffers_naive#buffers#GetFileBuffers())
    let l:item = s:find_buffer_item_by_path(l:buffers, l:file_path)

    call assert_false(empty(l:item), 'Expected GetFileBuffers to include the nested project file.')
    call assert_equal('src/main.txt', get(l:item.relative_paths, 'PWD', ''), 'Expected path relative to cwd.')
    call assert_equal('module/src/main.txt', get(l:item.relative_paths, 'PROJECT', ''), 'Expected path relative to the project root.')
    call assert_equal(s:normalize_path(l:file_path), l:item.relative_paths.ALL, 'Expected full path on ALL.')
  finally
    execute 'cd ' . fnameescape(l:original_cwd)
    call s:reset_ui_state()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_buffers_list_shows_empty_state_when_no_file_buffers() abort
  try
    call s:reset_ui_state()
    let l:popup_id = s:open_buffers_list_popup()
    let l:lines = s:get_popup_lines(l:popup_id)
    let l:title = get(popup_getoptions(l:popup_id), 'title', '')

    call assert_equal(['No buffers'], l:lines, 'Expected BuffersList empty state text.')
    call assert_equal('Buffers List: PWD PROJECT HOME [ALL]', l:title, 'Expected BuffersList popup title.')
  finally
    call s:close_all_popups()
    call s:wipe_file_buffers()
  endtry
endfunction

function! s:test_buffers_list_x_closes_highlighted_buffer() abort
  let l:fixture_dir = s:create_fixture_directory('close-buffer-with-x')
  let l:file_one = l:fixture_dir . '/alpha.txt'
  let l:file_two = l:fixture_dir . '/beta.txt'

  try
    call s:reset_ui_state()
    call writefile(['alpha'], l:file_one)
    call writefile(['beta'], l:file_two)

    execute 'edit ' . fnameescape(l:file_one)
    execute 'badd ' . fnameescape(l:file_two)

    let l:popup_id = s:open_buffers_list_popup()
    let l:PopupFilter = s:autoload_script_local_function('OnPopupKeyPress')
    call call(l:PopupFilter, [l:popup_id, 'j'])
    call call(l:PopupFilter, [l:popup_id, 'x'])

    call assert_equal(-1, bufnr(l:file_two) > 0 ? (buflisted(bufnr(l:file_two)) ? 1 : -1) : -1, 'Expected highlighted buffer to be closed.')
    call assert_equal(1, len(getbufline(winbufnr(l:popup_id), 1, '$')), 'Expected one remaining row.')
  finally
    call s:close_all_popups()
    call s:wipe_file_buffers()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_buffers_list_capital_x_keeps_only_active_buffer() abort
  let l:fixture_dir = s:create_fixture_directory('close-others-with-x')
  let l:file_one = l:fixture_dir . '/alpha.txt'
  let l:file_two = l:fixture_dir . '/beta.txt'
  let l:file_three = l:fixture_dir . '/gamma.txt'

  try
    call s:reset_ui_state()
    call writefile(['alpha'], l:file_one)
    call writefile(['beta'], l:file_two)
    call writefile(['gamma'], l:file_three)

    execute 'edit ' . fnameescape(l:file_one)
    execute 'badd ' . fnameescape(l:file_two)
    execute 'badd ' . fnameescape(l:file_three)
    execute 'buffer ' . bufnr(l:file_three)
    call setline(1, 'changed')
    execute 'buffer ' . bufnr(l:file_one)

    let l:popup_id = s:open_buffers_list_popup()
    let l:PopupFilter = s:autoload_script_local_function('OnPopupKeyPress')
    call call(l:PopupFilter, [l:popup_id, 'j'])
    call call(l:PopupFilter, [l:popup_id, 'X'])

    call assert_equal(2, len(getbufline(winbufnr(l:popup_id), 1, '$')), 'Expected active and modified rows to remain.')
    call assert_equal(1, buflisted(bufnr(l:file_one)), 'Expected active buffer to stay.')
    call assert_equal(0, buflisted(bufnr(l:file_two)), 'Expected other buffer to be closed.')
    call assert_equal(1, buflisted(bufnr(l:file_three)), 'Expected modified buffer to be skipped.')
    call assert_equal(s:normalize_path(l:file_one), s:normalize_path(expand('%:p')), 'Expected active buffer to stay shown.')
  finally
    call s:close_all_popups()
    call s:wipe_file_buffers()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_buffers_list_enter_opens_selected_buffer() abort
  let l:fixture_dir = s:create_fixture_directory('open-selected-buffer')
  let l:file_one = l:fixture_dir . '/first.txt'
  let l:file_two = l:fixture_dir . '/second.txt'

  try
    call s:reset_ui_state()
    call writefile(['first'], l:file_one)
    call writefile(['second'], l:file_two)

    execute 'edit ' . fnameescape(l:file_one)
    execute 'badd ' . fnameescape(l:file_two)

    let l:popup_id = s:open_buffers_list_popup()
    let l:PopupFilter = s:autoload_script_local_function('OnPopupKeyPress')
    call call(l:PopupFilter, [l:popup_id, 'j'])
    call call(l:PopupFilter, [l:popup_id, "\<CR>"])

    call assert_equal(
          \ s:normalize_path(l:file_two),
          \ s:normalize_path(expand('%:p')),
          \ 'Expected <CR> on selected row to open that buffer.')
    call assert_true(index(popup_list(), l:popup_id) < 0, 'Expected popup to close after selection confirmation.')
  finally
    call s:close_all_popups()
    call s:wipe_file_buffers()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:open_many_buffers(fixture_dir, count) abort
  for l:i in range(1, a:count)
    let l:file = printf('%s/file%02d.txt', a:fixture_dir, l:i)
    call writefile(['x'], l:file)
    execute 'edit ' . fnameescape(l:file)
  endfor
endfunction

function! s:test_buffers_list_marks_modified_buffers() abort
  let l:fixture_dir = s:create_fixture_directory('modified')

  try
    call s:reset_ui_state()
    call s:open_many_buffers(l:fixture_dir, 2)
    call setline(1, 'changed')
    let l:popup_id = s:open_buffers_list_popup()

    let l:lines = s:get_popup_lines(l:popup_id)
    call assert_match('^1 +\* .*file02\.txt', l:lines[0], 'Expected modified active row to show +*.')
    call assert_match('^2    .*file01\.txt', l:lines[1], 'Expected unmodified row to have no flags.')
    call popup_close(l:popup_id)
  finally
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_buffers_list_aligns_rows_with_multi_digit_indexes() abort
  let l:fixture_dir = s:create_fixture_directory('alignment')

  try
    call s:reset_ui_state()
    call s:open_many_buffers(l:fixture_dir, 12)
    call setline(1, 'changed')
    let l:popup_id = s:open_buffers_list_popup()

    let l:lines = s:get_popup_lines(l:popup_id)
    call assert_equal(10, len(l:lines), 'Expected at most 10 visible rows.')
    for l:line in l:lines
      call assert_match('^\d\d [ +][ *] tests/', l:line, 'Expected zero-padded index, flags column and path.')
    endfor
    call assert_match('^01 +\* ', l:lines[0], 'Expected modified active row to show +*.')
    call assert_equal(1, len(uniq(map(copy(l:lines), 'stridx(v:val, "tests/")'))), 'Expected paths to start in the same column.')
    call popup_close(l:popup_id)
  finally
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_buffers_list_navigation_wraps_and_scrolls() abort
  let l:fixture_dir = s:create_fixture_directory('navigation')

  try
    call s:reset_ui_state()
    call s:open_many_buffers(l:fixture_dir, 18)

    let l:popup_id = s:open_buffers_list_popup()
    let l:PopupFilter = s:autoload_script_local_function('OnPopupKeyPress')

    let l:lines = s:get_popup_lines(l:popup_id)
    call assert_equal(10, len(l:lines), 'Expected at most 10 visible rows.')
    call assert_match('^01  \* .*file18\.txt$', l:lines[0])
    call assert_equal(1, line('.', l:popup_id))

    call call(l:PopupFilter, [l:popup_id, 'k'])
    let l:lines = s:get_popup_lines(l:popup_id)
    call assert_match('^18   .*file01\.txt$', l:lines[-1], 'Expected k on first row to wrap to last row.')
    call assert_equal(10, line('.', l:popup_id))

    call call(l:PopupFilter, [l:popup_id, "\<Down>"])
    let l:lines = s:get_popup_lines(l:popup_id)
    call assert_match('^01  \* ', l:lines[0], 'Expected Down on last row to wrap to first row.')
    call assert_equal(1, line('.', l:popup_id))

    call call(l:PopupFilter, [l:popup_id, "\<PageDown>"])
    let l:lines = s:get_popup_lines(l:popup_id)
    call assert_match('^01  \* ', l:lines[0], 'Expected PageDown to be ignored.')
    call assert_equal(1, line('.', l:popup_id))

    call call(l:PopupFilter, [l:popup_id, 'u'])
    call assert_match('^01  \* ', s:get_popup_lines(l:popup_id)[0], 'Expected u on first row to stay.')
    call assert_equal(1, line('.', l:popup_id))

    call call(l:PopupFilter, [l:popup_id, 'd'])
    call assert_equal(6, line('.', l:popup_id), 'Expected d to move down half page.')

    call call(l:PopupFilter, [l:popup_id, 'd'])
    call call(l:PopupFilter, [l:popup_id, 'd'])
    call call(l:PopupFilter, [l:popup_id, 'd'])
    let l:lines = s:get_popup_lines(l:popup_id)
    call assert_match('^18 ', l:lines[-1], 'Expected d to stop at last row.')
    call assert_equal(10, line('.', l:popup_id))

    call call(l:PopupFilter, [l:popup_id, 'u'])
    call assert_equal(5, line('.', l:popup_id), 'Expected u to move up half page.')

    call call(l:PopupFilter, [l:popup_id, 'g'])
    call assert_match('^01  \* ', s:get_popup_lines(l:popup_id)[0], 'Expected g to go to first row.')
    call assert_equal(1, line('.', l:popup_id))

    call call(l:PopupFilter, [l:popup_id, 'G'])
    call assert_match('^18 ', s:get_popup_lines(l:popup_id)[-1], 'Expected G to go to last row.')
    call assert_equal(10, line('.', l:popup_id))
  finally
    call s:close_all_popups()
    call s:wipe_file_buffers()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_buffers_list_esc_closes_popup_and_enter_opens_scrolled_selection() abort
  let l:fixture_dir = s:create_fixture_directory('esc-and-enter')

  try
    call s:reset_ui_state()
    call s:open_many_buffers(l:fixture_dir, 18)

    let l:popup_id = s:open_buffers_list_popup()
    let l:PopupFilter = s:autoload_script_local_function('OnPopupKeyPress')
    call call(l:PopupFilter, [l:popup_id, "\<Esc>"])
    call assert_true(index(popup_list(), l:popup_id) < 0, 'Expected Esc to close popup.')

    let l:popup_id = s:open_buffers_list_popup()
    call call(l:PopupFilter, [l:popup_id, 'k'])
    call call(l:PopupFilter, [l:popup_id, "\<CR>"])
    call assert_equal('file01.txt', expand('%:t'), 'Expected Enter to open the buffer selected after scrolling.')
    call assert_equal([], popup_list(), 'Expected popup to close after Enter.')
  finally
    call s:close_all_popups()
    call s:wipe_file_buffers()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_buffers_list_tabs_filter_by_category() abort
  let l:fixture_dir = s:create_fixture_directory('tabs')
  let l:home_dir = l:fixture_dir . '/home'
  let l:project_dir = l:home_dir . '/project'
  let l:cwd_dir = l:project_dir . '/module'
  let l:home_file = l:home_dir . '/h.txt'
  let l:project_file = l:project_dir . '/p.txt'
  let l:cwd_file = l:cwd_dir . '/c.txt'
  let l:original_cwd = getcwd()
  let l:original_home = $HOME

  try
    call s:reset_ui_state()
    call mkdir(l:fixture_dir . '/.git', 'p')
    call mkdir(l:project_dir . '/.git', 'p')
    call mkdir(l:cwd_dir, 'p')
    call writefile(['h'], l:home_file)
    call writefile(['p'], l:project_file)
    call writefile(['c'], l:cwd_file)
    let $HOME = l:home_dir
    execute 'cd ' . fnameescape(l:cwd_dir)

    execute 'edit ' . fnameescape(l:home_file)
    execute 'edit ' . fnameescape(l:project_file)
    execute 'edit ' . fnameescape(l:cwd_file)

    let l:popup_id = s:open_buffers_list_popup()
    let l:PopupFilter = s:autoload_script_local_function('OnPopupKeyPress')
    call assert_equal('Buffers List: [PWD] PROJECT HOME ALL', popup_getoptions(l:popup_id).title, 'Expected popup to open on the first tab of the active file.')
    call assert_equal(['1  * c.txt'], s:get_popup_lines(l:popup_id), 'Expected rows of the PWD tab.')

    let l:expected = [
          \ ['t', 'Buffers List: PWD [PROJECT] HOME ALL', ['1  * module/c.txt', '2    p.txt', '3    home/h.txt']],
          \ ['t', 'Buffers List: PWD PROJECT [HOME] ALL', ['1  * project/module/c.txt', '2    project/p.txt', '3    h.txt']],
          \ ['t', 'Buffers List: PWD PROJECT HOME [ALL]', []],
          \ ['t', 'Buffers List: [PWD] PROJECT HOME ALL', ['1  * c.txt']],
          \ ['T', 'Buffers List: PWD PROJECT HOME [ALL]', []],
          \ ['T', 'Buffers List: PWD PROJECT [HOME] ALL', ['1  * project/module/c.txt', '2    project/p.txt', '3    h.txt']],
          \ ['T', 'Buffers List: PWD [PROJECT] HOME ALL', ['1  * module/c.txt', '2    p.txt', '3    home/h.txt']],
          \ ]
    for [l:key, l:title, l:lines] in l:expected
      call call(l:PopupFilter, [l:popup_id, l:key])
      call assert_equal(l:title, popup_getoptions(l:popup_id).title, 'Expected title after ' . l:key)
      if !empty(l:lines)
        call assert_equal(l:lines, s:get_popup_lines(l:popup_id), 'Expected rows of tab ' . l:title)
      endif
    endfor

    call call(l:PopupFilter, [l:popup_id, 'j'])
    call call(l:PopupFilter, [l:popup_id, "\<CR>"])
    call assert_equal(s:normalize_path(l:project_file), s:normalize_path(expand('%:p')), 'Expected Enter to open the active tab selection.')

    let l:popup_id = s:open_buffers_list_popup()
    call assert_equal('Buffers List: PWD [PROJECT] HOME ALL', popup_getoptions(l:popup_id).title, 'Expected popup to open on the first tab of the active file.')
    call call(l:PopupFilter, [l:popup_id, 'T'])
    call assert_equal(['1    c.txt'], s:get_popup_lines(l:popup_id), 'Expected rows of the PWD tab.')
    call call(l:PopupFilter, [l:popup_id, 'x'])
    call assert_equal(0, buflisted(bufnr(l:cwd_file)), 'Expected x to close the PWD tab selection.')
    call assert_equal(['No buffers'], s:get_popup_lines(l:popup_id), 'Expected empty PWD tab.')

    call call(l:PopupFilter, [l:popup_id, 't'])
    call call(l:PopupFilter, [l:popup_id, 'X'])
    call assert_equal(0, buflisted(bufnr(l:home_file)), 'Expected X to close other PROJECT tab buffers.')
    call assert_equal(1, buflisted(bufnr(l:project_file)), 'Expected X to keep the active buffer.')
    call assert_equal(['1  * p.txt'], s:get_popup_lines(l:popup_id), 'Expected only the active buffer to remain.')
  finally
    let $HOME = l:original_home
    execute 'cd ' . fnameescape(l:original_cwd)
    call s:close_all_popups()
    call s:wipe_file_buffers()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_get_file_buffers_sets_display_path_per_tab() abort
  let l:fixture_dir = s:create_fixture_directory('display-path')
  let l:project_root = l:fixture_dir . '/sample-project'
  let l:file_path = l:project_root . '/src/main.txt'

  try
    call s:reset_ui_state()
    call mkdir(l:project_root . '/.git', 'p')
    call mkdir(fnamemodify(l:file_path, ':h'), 'p')
    call writefile(['main'], l:file_path)
    execute 'edit ' . fnameescape(l:file_path)

    let l:result = vim_buffers_naive#buffers#GetFileBuffers()
    let l:all = filter(copy(l:result.ALL), {_, v -> s:normalize_path(v.item.file_path) ==# s:normalize_path(l:file_path)})
    let l:project = filter(copy(get(l:result, 'PROJECT', [])), {_, v -> s:normalize_path(v.item.file_path) ==# s:normalize_path(l:file_path)})

    call assert_equal(1, len(l:all), 'Expected the file on the ALL tab.')
    call assert_equal(1, len(l:project), 'Expected the file on the PROJECT tab.')
    call assert_equal(s:normalize_path(l:file_path), l:all[0].path, 'Expected full path on the ALL tab.')
    call assert_equal('src/main.txt', l:project[0].path, 'Expected relative path on the PROJECT tab.')
  finally
    call s:reset_ui_state()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:assert_popup_size(width, height, message) abort
  let l:popup_id = s:open_buffers_list_popup()
  let l:options = popup_getoptions(l:popup_id)
  call assert_equal([a:width, a:width, a:height, a:height],
        \ [l:options.minwidth, l:options.maxwidth, l:options.minheight, l:options.maxheight],
        \ a:message)
  return l:popup_id
endfunction

function! s:test_buffers_list_popup_size_fits_content() abort
  let l:fixture_dir = s:create_fixture_directory('popup-size')
  let l:short_file = l:fixture_dir . '/a.txt'
  let l:long_file = l:fixture_dir . '/' . repeat('l', 160) . '.txt'
  let l:title_width = strdisplaywidth('Buffers List: PWD PROJECT HOME [ALL]')
  let l:original_columns = &columns

  try
    call s:reset_ui_state()
    let &columns = 200
    call popup_close(s:assert_popup_size(l:title_width, 1, 'Expected title width and one row when empty.'))
    let &columns = 50
    call popup_close(s:assert_popup_size(30, 1, 'Expected screen cap to win over title width.'))

    let &columns = 200
    call writefile(['a'], l:short_file)
    execute 'edit ' . fnameescape(l:short_file)
    execute 'badd ' . fnameescape(l:fixture_dir . '/b.txt')
    call writefile(['b'], l:fixture_dir . '/b.txt')
    let l:width = min([100, strdisplaywidth('1  * ' . s:normalize_path(l:short_file))])
    let l:popup_id = s:assert_popup_size(l:width, 2, 'Expected size to fit the widest and longest tab.')
    let l:PopupFilter = s:autoload_script_local_function('OnPopupKeyPress')
    call call(l:PopupFilter, [l:popup_id, 't'])
    let l:options = popup_getoptions(l:popup_id)
    call assert_equal([l:width, 2], [l:options.minwidth, l:options.minheight], 'Expected tab switch to keep the size.')
    call call(l:PopupFilter, [l:popup_id, 'j'])
    call call(l:PopupFilter, [l:popup_id, 'x'])
    call assert_equal(1, popup_getoptions(l:popup_id).minheight, 'Expected x to recompute the height.')
    call popup_close(l:popup_id)

    call writefile(['l'], l:long_file)
    execute 'edit ' . fnameescape(l:long_file)
    let l:popup_id = s:assert_popup_size(100, 2, 'Expected maximum width of 100.')
    call call(l:PopupFilter, [l:popup_id, 'T'])
    call assert_match('\.\.\.$', s:get_popup_lines(l:popup_id)[0], 'Expected long row to be truncated.')
    call popup_close(l:popup_id)
    let &columns = 100
    call popup_close(s:assert_popup_size(80, 2, 'Expected width capped by screen width minus 20.'))
  finally
    let &columns = l:original_columns
    call s:close_all_popups()
    call s:wipe_file_buffers()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! s:test_buffers_list_truncates_directories_preserving_file_name() abort
  let l:fixture_dir = s:create_fixture_directory('popup-truncate')
  let l:dir_a = repeat('a', 20)
  let l:dir_b = repeat('b', 40)
  let l:dir_c = repeat('c', 40)
  let l:dir_d = repeat('d', 80)
  let l:deep_file = l:fixture_dir . '/' . l:dir_a . '/' . l:dir_b . '/' . l:dir_c . '/f.txt'
  let l:wide_file = l:fixture_dir . '/' . l:dir_a . '/' . l:dir_d . '/g.txt'
  let l:original_cwd = getcwd()
  let l:original_columns = &columns

  try
    call s:reset_ui_state()
    let &columns = 200
    for l:file in [l:deep_file, l:wide_file]
      call mkdir(fnamemodify(l:file, ':h'), 'p')
      call writefile(['x'], l:file)
    endfor
    execute 'cd ' . fnameescape(l:fixture_dir)
    execute 'edit ' . fnameescape(l:deep_file)
    execute 'badd ' . fnameescape(l:wide_file)

    let l:popup_id = s:open_buffers_list_popup()
    let l:lines = s:get_popup_lines(l:popup_id)
    call assert_equal(100, popup_getoptions(l:popup_id).minwidth, 'Expected maximum width of 100.')
    call assert_equal([
          \ '1  * ' . l:dir_a . '/' . l:dir_b . '/.../f.txt',
          \ '2    ' . l:dir_a . '/.../g.txt',
          \ ], l:lines, 'Expected deepest directories replaced with ... and file names preserved.')
  finally
    let &columns = l:original_columns
    execute 'cd ' . fnameescape(l:original_cwd)
    call s:close_all_popups()
    call s:wipe_file_buffers()
    call s:cleanup_directory(l:fixture_dir)
  endtry
endfunction

function! VimBuffersNaiveTestRunAll() abort
  call s:test_buffers_list_command_is_defined()
  call s:test_buffers_list_plug_mapping_is_defined()
  call s:test_buffers_list_plug_mapping_does_not_override_existing_lhs()
  call s:test_get_file_buffers_collects_files_and_marks_active()
  call s:test_get_file_buffers_orders_by_last_used()
  call s:test_get_file_buffers_rewrites_project_root_prefix()
  call s:test_get_file_buffers_rewrites_worktree_root_prefix_as_project()
  call s:test_get_file_buffers_lists_file_under_every_matching_root()
  call s:test_buffers_list_shows_empty_state_when_no_file_buffers()
  call s:test_buffers_list_x_closes_highlighted_buffer()
  call s:test_buffers_list_capital_x_keeps_only_active_buffer()
  call s:test_buffers_list_enter_opens_selected_buffer()
  call s:test_buffers_list_marks_modified_buffers()
  call s:test_buffers_list_aligns_rows_with_multi_digit_indexes()
  call s:test_buffers_list_navigation_wraps_and_scrolls()
  call s:test_buffers_list_esc_closes_popup_and_enter_opens_scrolled_selection()
  call s:test_buffers_list_tabs_filter_by_category()
  call s:test_get_file_buffers_sets_display_path_per_tab()
  call s:test_buffers_list_popup_size_fits_content()
  call s:test_buffers_list_truncates_directories_preserving_file_name()
  call s:cleanup_directory(s:repo_root . '/tests/tmp')
endfunction
