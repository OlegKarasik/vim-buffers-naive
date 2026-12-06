# Command Reference

## `:BuffersList`

Opens the popup file-buffer picker.
The popup is list-and-select only: no interactive search/filter mode.

### Row format

Rows are rendered as `<number> <flags> <file-name>`. `<flags>` is two fixed columns: `+` (first) marks a modified buffer and `*` (second) marks an active buffer (one displayed in any window), so a modified active buffer shows `+*`. Rows wider than the popup are shortened preserving the file name: directories are replaced with `...` starting from the deepest one (`/a/b/c/file.cs` -> `/a/b/.../file.cs` -> `/a/.../file.cs` -> `/.../file.cs` -> `.../file.cs`); if the row still does not fit, it is truncated at the end. Numbers are zero-padded to the width of the total file buffer count.

### Row order

Rows are ordered by last use, most recently used first. Buffers with equal last-use time (it has 1-second resolution) are ordered by buffer number, newest first; buffers never displayed (for example added with `:badd`) come last.

### Popup size

The popup size fits the largest tab, so switching tabs does not resize it. The size is recomputed when the popup opens and after `x` / `X`.

- Width: the widest row of all tabs, at least the title width and at most `100` columns or the screen width minus `20`, whichever is smaller (the screen limit also wins over the title width).
- Height: the row count of the longest tab, at most `10` rows; longer lists scroll.

### Tabs

The popup title shows the tabs `PWD PROJECT HOME ALL`; the active one is wrapped in brackets, for example `Buffers List: PWD PROJECT [HOME] ALL`. `t` from `ALL` wraps to `PWD`.

- `PWD` - buffers under `getcwd()`.
- `PROJECT` - buffers under their project root: the nearest parent directory containing a `.git` directory or a `.git` file with a `gitdir:` line (git worktree).
- `HOME` - buffers under the user home directory.
- `ALL` - every file buffer, shown with its full path.

A buffer appears on every tab whose root contains it. On `PWD`, `PROJECT`, and `HOME`, paths are shown relative to the tab root. Row numbers restart from `1` within each tab; an empty tab shows `No buffers`.

The popup opens on the first tab (in the order `PWD`, `PROJECT`, `HOME`) containing the buffer of the current window; otherwise it opens on `ALL`.

All action keys operate on the active tab only.

### Popup keys

- `j` / `Down`, `k` / `Up` - move selection (cyclic).
- `u` / `d` - move selection up / down by half a page (stops at first / last row).
- `g` / `G` - move selection to the first / last row.
- `t` / `T` - switch to the next / previous tab (cyclic); selection resets to the first row.
- `Enter` - open the selected buffer.
- `x` - close (`:bdelete`) the highlighted buffer and refresh the list; the popup stays open. Buffers with unsaved changes are not closed and a warning is shown.
- `X` - close (`:bdelete`) all buffers of the active tab except active ones (marked `*`); the popup stays open. Buffers with unsaved changes are skipped silently; if any other buffer cannot be closed, a warning is shown.
- `Esc` - close the popup.
