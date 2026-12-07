<div align="center">
    <img src="./docs/assets/svg/visor.svg?raw=true" width="550" alt="visor.nvim" />
    <br /><br />
</div>

# Visor.nvim

VS Code-style column (block) selection for Neovim, on one chord.

A thin wrapper over Neovim's native blockwise Visual mode. It adds no selection
engine of its own, just a portable trigger, the `virtualedit=block` guard,
literal multi-line typing, and one-chord wrapping, so the behavior is identical
on LazyVim, NvChad, and plain Neovim.

## Triggers

| Chord | Mode | Action |
| --- | --- | --- |
| `<A-b>` | Normal / Visual / Insert | Start a block; in a block, pressed again, type on every line |
| `<A-s>` | Normal / Visual | Surround: press, then type the pair character |

Two chords total. `<A-s>` reads one character and applies the matching pair, so
there is one chord for every bracket and quote type.

- **Normal**: `Alt+b` starts the rectangle; `Alt+s` surrounds the current line.
- **Visual**: `Alt+b` makes the selection blockwise, a second press starts typing on every line; `Alt+s` surrounds the selection.
- **Insert**: `Alt+b` leaves Insert, then starts the rectangle.

### Select, then type

The point of the plugin is to pick lines and then type on all of them:

```
Alt+b    -> block selection starts
j / k    -> grow the selection over the lines you want
Alt+b    -> typing now applies to every line
"",      -> appears on line 1 only while typing
Esc      -> written to all selected lines
```

The text shows on the first line while you type and is applied to the whole
block when you press `Esc`. That is native Neovim behavior, not a limitation of
the plugin.

### Surround every line on one chord

Select the lines, press `Alt+s`, then the pair character:

```
Alt+b    -> block selection
j j      -> cover the three lines
Alt+s "  -> every line becomes "b"
```

| You type after `Alt+s` | Every line gets |
| --- | --- |
| `"` | `"b"` |
| `'` | `'b'` |
| `` ` `` | `` `b` `` |
| `(` or `)` | `(b)` |
| `[` or `]` | `[b]` |
| `{` or `}` | `{b}` |
| `<` or `>` | `<b>` |
| any other printable char | that char on both sides (`*b*`) |

`Esc` at the prompt cancels. The character is consumed by the prompt, so it is
never inserted as text.

What it surrounds depends on the selection:

- **Block selection**: the selected columns on every row. Selecting the `b` in
  `foo b bar` gives `foo "b" bar`.
- **Linewise (`V`) or Normal mode**: each line's text, keeping indentation and
  trailing spaces outside: `    b  ` becomes `    "b"  `.
- **Empty line or zero-width block**: the pair itself, `""` on every line.

The surround writes both characters with the buffer API in a single buffer
change. It never enters Insert mode, so auto-pairs cannot desync the rows, and
one `u` undoes the whole operation. Tabs and wide characters are measured by
display column, so alignment is preserved.

### Filling an array

For example, to turn this:

```js
data = [
         "",
]
```

into ten empty-string entries, the quickest way is to duplicate the line. Put
the cursor on the `""` line and press:

```
yy9p
```

That copies the line nine times, indentation and comma included.

If you want to type the content yourself, create the lines first (`9o`, then
`Esc`), select them with `Alt+b` and `j`, press `Alt+b` again, type, and `Esc`.
Start the block on a line whose text already sits at the column where you want
the new text. On a line that contains only indentation, the cursor sits on the
last space, so the text is inserted just before it; native `A` (append at the
right edge of the block) puts it after the indentation instead.

If the lines are completely empty, `virtualedit=block` pads them with spaces up
to the cursor column, so the text still lines up.

### Auto-pairs are paused while typing on a block

Block typing copies the characters you type to every line. Auto-pair plugins
only act on the line you are typing on, so the rows can end up different, for
example, `"",` on the first line and `",` on the rest.

To prevent that, starting the block insert with the second `Alt+b` sets
`vim.b.minipairs_disable` for the duration of that insert and restores it on
`InsertLeave`. In practice:

| You type while the block is selected | Every line gets |
| --- | --- |
| `"` | `"` |
| `""` | `""` |
| `"",` | `"",` |
| `[` | `[` |
| `(` | `(` |

Normal Insert mode is untouched: outside a block, `mini.pairs` still auto-closes
as usual. Set `pause_autopairs = false` to opt out.

This uses the buffer flag documented by `mini.pairs`, so it is a no-op if
`mini.pairs` is not installed. If you use a different auto-pair plugin, set
`pause_autopairs = false` and handle it in your own config.

Once the block is selected, these native keys also work:

| Key | Action |
| --- | --- |
| `I` | insert at the left edge of every line |
| `A` | append at the right edge of every line |
| `c` | change the block on every line |
| `d` | delete the block |
| `r` | replace each character in the block |
| `>` / `<` | indent / outdent the block |

No clipboard is involved; `I`/`A`/`c` apply your typing to every line in the
rectangle at once.

## Why `<A-b>`?

Neovim's own block-selection command is `<C-V>`, but most terminals intercept
`Ctrl+V` for paste before Neovim ever sees it. A substitute chord is needed, and
it must survive Insert mode without colliding with typed text, so it has to be
a modifier chord or a function key.

`<A-b>` is free in both LazyVim and NvChad. So is `<A-s>`; LazyVim's only
Alt bindings are `<A-j>`/`<A-k>` for moving lines. `<A-b>` is specifically
**not** `<A-v>`, because NvChad v2.5 already binds `<A-v>` in Normal/Terminal
mode:

```lua
-- nvim-data/lazy/NvChad/lua/nvchad/mappings.lua
map({ "n", "t" }, "<A-v>", function()
  require("nvchad.term").toggle { pos = "vsp", id = "vtoggleTerm" }
end, { desc = "terminal toggleable vertical term" })
```

NvChad also takes `<A-h>` and `<A-i>` for terminal toggles. Prefer a function
key if you want to avoid Alt entirely:

```lua
opts = { key = "<F8>" }
```

## Requirements

- Neovim 0.10+ (`vim.keymap.set`, `virtcol2col()`)
- lazy.nvim (LazyVim and NvChad v2.x both use it)

## Install

The spec is the same everywhere; only the directory differs.

### LazyVim

Create `lua/plugins/visor.lua` (`~/.config/nvim/lua/plugins/`, or
`%LOCALAPPDATA%\nvim-lazyvim\lua\plugins\` on Windows):

```lua
return {
  {
    "sdkitagawa/visor.nvim",
    lazy = false,
    opts = {}, -- key defaults to "<A-b>"
  },
}
```

### NvChad (v2.5)

NvChad v2.x is lazy.nvim-based and imports every module under `lua/plugins/`
(the build's `init.lua` calls `require("lazy").setup{ ..., { import = "plugins" } }`).
Create `lua/plugins/visor.lua` (`~/.config/nvim/lua/plugins/`, or
`%LOCALAPPDATA%\nvim\lua\plugins\` on Windows):

```lua
return {
  {
    "sdkitagawa/visor.nvim",
    lazy = false,
    opts = {}, -- key defaults to "<A-b>"
  },
}
```

You do not need to edit `lua/mappings.lua` or `lua/options.lua`, the plugin
installs its own mapping and option guard in `setup()`. Just make sure you have
not rebound the same chord there yourself.

Note that NvChad does not set `virtualedit=block`, so the plugin's guard does
real work on that distro.

### Plain lazy.nvim

Same spec, in whichever file your plugin list lives:

```lua
return {
  { "sdkitagawa/visor.nvim", lazy = false, opts = {} },
}
```

### Local checkout

Useful before publishing, or for development. `dir` loads the checkout in place
and lazy.nvim creates no copy in its data directory:

```lua
return {
  {
    dir = "/path/to/visor.nvim",
    name = "visor",
    main = "visor",
    lazy = false,
    opts = {},
  },
}
```

On Windows, use forward slashes in `dir`:

```lua
dir = "C:/Users/you/ai_oc/nvim_temp/visor.nvim",
```

## Options

```lua
opts = {
  key = "<A-b>",          -- block selection / typing on all lines
  wrap_key = "<A-s>",     -- surround: press, then the pair character
  virtualedit = true,     -- ensure 'virtualedit' contains "block"
  pause_autopairs = true, -- literal typing on a block (mini.pairs)
}
```

`wrap_key` is a single chord for every pair type; the pair is chosen by the
character you type after it:

```
Alt+s "   ->  "..."
Alt+s (   ->  (...)
Alt+s [   ->  [...]
Alt+s {   ->  {...}
Alt+s <   ->  <...>
```

The `key` is used verbatim in Normal, Visual, and Insert mode. In Insert it must
be a chord that cannot be typed as text, a modifier chord (`<A-…>`, `<C-…>`) or
a function key (`<F8>`). Plain sequences such as `gV` are fine in Normal/Visual
but will fire while typing if mapped in Insert.

In Visual mode the mapping is state-aware: on a characterwise selection it
converts to a block, and on an existing block it behaves like `I`. That second
press is what lets you type on every line without a separate key.

## Notes

- `pause_autopairs` only sets the buffer variable documented by `mini.pairs`.
  The plugin does not require `mini.pairs`; if it is absent, the flag is inert.
- The auto-pair pause is applied when the insert is started with the second
  `Alt+b`. Starting the insert with native `I` leaves auto-pairs active.
- `Alt+s` is mapped in Normal and Visual only, so it never interferes with
  typing. It reads one character in the prompt and never enters Insert mode, so
  auto-pairs cannot desync the rows. One `u` undoes the whole surround.
- `Alt+s` works on block, linewise, and charwise selections; charwise and
  linewise selections surround each line's text rather than a column range.
- `Esc` at the `Wrap with:` prompt cancels and leaves Visual mode.
- `virtualedit=block` lets the rectangle extend past end-of-line. If your distro
  already sets it (LazyVim does), the plugin leaves it untouched.
- On macOS, enable "Use Option as Meta" (Terminal.app) or set Option to `Esc+`
  (iTerm2/WezTerm), otherwise Option+b produces `∫` and Option+s produces `ß`
  instead of `<A-b>` and `<A-s>`.
- Insert-mode `<C-V>` means "insert the next character literally" in Neovim,
  which is why the Insert mapping exits Insert first.
- The plugin does not touch `mousemodel` or any other option; it only ensures
  `virtualedit` and the mappings.
- `I`, `A`, `c`, `d` and `r` are still native after selecting a block, the
  second `Alt+b` is a shortcut to `I` that also pauses auto-pairs for that
  insert.
