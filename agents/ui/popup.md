# Popup Rules

**Scope:** Baseline rules shared across repositories for interactive selection popups.
**Trigger keywords:** popup keys.
**Depends on:** none.
**Conflicts:** none.

## Visual style

1. highlight: `Pmenu`
2. border highlight: `Pmenu`
3. single-line square border style

## Navigation keys

1. `j` or `Down` - move down
2. `k` or `Up` - move up
3. up/down navigation is cyclic: `k`/`Up` on first item goes to last, `j`/`Down`
   on last item goes to first
4. `Enter`, or `CR` - confirm selection
5. `u` - move up by half of the popup visible height (rounded down, at least
   one item); stops at the first item, not cyclic
6. `d` - move down by half of the popup visible height (rounded down, at least
   one item); stops at the last item, not cyclic
7. `g` - move to the first item
8. `G` - move to the last item
