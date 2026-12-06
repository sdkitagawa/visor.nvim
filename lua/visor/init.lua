-- visor.nvim
-- VS Code-style column (block) selection for Neovim, on a single chord.
--
-- This is a thin wrapper over Neovim's native blockwise Visual mode. It adds
-- no selection engine of its own; it only:
--   1. guarantees 'virtualedit' includes "block"
--   2. maps one chord to start a block, and — pressed again — to start typing
--      on every line of it
--   3. pauses auto-pairs while that typing session runs, so each line receives
--      exactly the characters you typed
--   4. maps one chord to surround the current line or selection, then reads
--      the pair character

local M = {}

M.defaults = {
  key = "<A-b>",
  wrap_key = "<A-s>",
  virtualedit = true,
  pause_autopairs = true,
}

local BLOCK = string.char(22)
local SELECT_BLOCK = string.char(19)
local ESC = string.char(27)

--- Opening and closing character for every supported pair. A closer is
--- accepted too and resolves to the same pair.
local PAIRS = {
  ['"'] = { '"', '"' },
  ["'"] = { "'", "'" },
  ["`"] = { "`", "`" },
  ["("] = { "(", ")" },
  [")"] = { "(", ")" },
  ["["] = { "[", "]" },
  ["]"] = { "[", "]" },
  ["{"] = { "{", "}" },
  ["}"] = { "{", "}" },
  ["<"] = { "<", ">" },
  [">"] = { "<", ">" },
}

--- Pause mini.pairs for the current buffer until Insert mode ends.
---
--- The flag is buffer-local and harmless when mini.pairs is not installed.
--- The previous value is restored on InsertLeave, so a user who disabled
--- mini.pairs themselves stays disabled.
local function pause_autopairs()
  local buf = vim.api.nvim_get_current_buf()
  local previous = vim.b[buf].minipairs_disable
  vim.b[buf].minipairs_disable = true

  vim.api.nvim_create_autocmd("InsertLeave", {
    once = true,
    buffer = buf,
    desc = "visor: restore auto-pairs",
    callback = function()
      if not vim.api.nvim_buf_is_valid(buf) then
        return
      end
      vim.b[buf].minipairs_disable = previous or false
    end,
  })
end

--- Start typing on every line of the current block selection.
---@param opts table
---@return string
local function start_block_insert(opts)
  if opts.pause_autopairs then
    pause_autopairs()
  end
  return "I"
end

--- Byte length of the UTF-8 character starting at 0-based byte index `idx`.
---@param line string
---@param idx integer
---@return integer
local function char_len_at(line, idx)
  local b = line:byte(idx + 1)
  if not b then
    return 1
  end
  if b >= 0xF0 then
    return 4
  end
  if b >= 0xE0 then
    return 3
  end
  if b >= 0xC0 then
    return 2
  end
  return 1
end

--- Bounds of a whole line, keeping indentation and trailing space outside.
---@param line string
---@return integer left 0-based byte offset
---@return integer right 0-based exclusive byte offset
local function line_bounds(line)
  local first = line:find("%S")
  if not first then
    return #line, #line
  end
  local last = #line
  while last >= first and line:sub(last, last):match("%s") do
    last = last - 1
  end
  return first - 1, last
end

--- Bounds of the block columns on one row, as 0-based byte offsets.
---@param win integer
---@param row integer
---@param line string
---@param vstart integer
---@param vend integer
---@return integer left
---@return integer right
local function block_bounds(win, row, line, vstart, vend)
  local width = vim.fn.strdisplaywidth(line)
  if vstart > width then
    return #line, #line
  end

  local left = math.max(0, vim.fn.virtcol2col(win, row, vstart) - 1)
  local right
  if vend >= width then
    right = #line
  else
    local idx = math.max(0, vim.fn.virtcol2col(win, row, vend) - 1)
    right = idx + char_len_at(line, idx)
  end

  if left > right then
    left = right
  end
  return left, right
end

--- Force a new undo block.
---
--- Buffer API changes can join the previous change when it has not been
--- synced yet; setting 'undolevels' to its current value syncs the undo state
--- so the wrap becomes exactly one undo step.
local function sync_undo()
  vim.o.undolevels = vim.o.undolevels
end

--- Wrap the current line or the Visual selection in open/close, once per line.
---
--- Block selections wrap the selected columns on every row; linewise and
--- charwise selections wrap each line's text, leaving indentation outside.
---@param open string
---@param close string
function M.wrap(open, close)
  local mode = vim.fn.mode()
  local first = mode:sub(1, 1)
  local visual = first == "v"
    or first == "V"
    or first == "s"
    or first == "S"
    or first == BLOCK
    or first == SELECT_BLOCK

  local row1, row2, kind, vstart, vend
  if visual then
    local anchor = vim.fn.getpos("v")
    local cur = vim.fn.getpos(".")
    vstart = math.min(vim.fn.virtcol("v"), vim.fn.virtcol("."))
    vend = math.max(vim.fn.virtcol("v"), vim.fn.virtcol("."))
    row1 = math.min(anchor[2], cur[2])
    row2 = math.max(anchor[2], cur[2])
    kind = (first == BLOCK or first == SELECT_BLOCK) and "block" or "line"
    vim.api.nvim_feedkeys(
      vim.api.nvim_replace_termcodes("<Esc>", true, false, true),
      "nx",
      false
    )
  else
    row1 = vim.fn.line(".")
    row2 = row1
    kind = "line"
  end

  local buf = vim.api.nvim_get_current_buf()
  local win = vim.api.nvim_get_current_win()
  local lines = vim.api.nvim_buf_get_lines(buf, row1 - 1, row2, false)
  local cursor_col = 0

  for i, line in ipairs(lines) do
    local row = row1 + i - 1
    local left, right
    if kind == "block" then
      left, right = block_bounds(win, row, line, vstart, vend)
    else
      left, right = line_bounds(line)
    end

    lines[i] = line:sub(1, left)
      .. open
      .. line:sub(left + 1, right)
      .. close
      .. line:sub(right + 1)

    if row == row1 then
      cursor_col = left + #open
    end
  end

  -- One buffer change for the whole range: a single undo entry.
  sync_undo()
  vim.api.nvim_buf_set_lines(buf, row1 - 1, row2, false, lines)
  vim.api.nvim_win_set_cursor(win, { row1, cursor_col })
end

--- Read one character and resolve it to a pair.
---
--- Esc, a control key, or a special-key sequence cancels. Any other printable
--- character is used on both sides, so `*b*` and `_b_` work too.
---@return string|nil open
---@return string|nil close
local function read_pair()
  vim.api.nvim_echo({ { "Wrap with: " } }, false, {})
  local ok, char = pcall(vim.fn.getcharstr)
  vim.api.nvim_echo({ { "" } }, false, {})

  if not ok or not char or char == "" then
    return nil
  end

  local first = char:byte(1)
  if not first or first < 32 or first == 0x80 then
    return nil
  end

  local pair = PAIRS[char]
  if pair then
    return pair[1], pair[2]
  end
  return char, char
end

---@param opts? table
function M.setup(opts)
  opts = opts or {}
  opts = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts)

  -- Block selection can extend past end-of-line only with "block".
  if opts.virtualedit then
    local ve = vim.o.virtualedit
    if not ve:find("block", 1, true) then
      vim.o.virtualedit = ve == "" and "block" or (ve .. ",block")
    end
  end

  -- Normal: start the rectangle.
  vim.keymap.set("n", opts.key, "<C-V>", {
    desc = "Block selection",
    silent = true,
  })

  -- Visual: the first press makes the selection blockwise; a second press
  -- starts typing on every line of the block (native "I", applied on <Esc>).
  vim.keymap.set("x", opts.key, function()
    if vim.fn.mode() == BLOCK then
      return start_block_insert(opts)
    end
    return "<C-V>"
  end, {
    desc = "Block selection / type on all lines",
    expr = true,
    silent = true,
  })

  -- Insert: leave Insert first, because Insert-mode <C-V> inserts a literal
  -- character instead of starting Visual block mode.
  vim.keymap.set("i", opts.key, "<Esc><C-V>", {
    desc = "Block selection",
    silent = true,
  })

  -- One chord: read the pair character, then wrap the selection or the
  -- current line. No per-pair mappings.
  vim.keymap.set({ "n", "x" }, opts.wrap_key, function()
    local visual = vim.fn.mode():sub(1, 1) ~= "n"
    local open, close = read_pair()
    if not open then
      if visual then
        vim.api.nvim_feedkeys(
          vim.api.nvim_replace_termcodes("<Esc>", true, false, true),
          "nx",
          false
        )
      end
      return
    end
    M.wrap(open, close)
  end, {
    desc = "Surround line/selection",
    silent = true,
  })

  return M
end

return M
