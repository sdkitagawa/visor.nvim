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

local M = {}

M.defaults = {
  key = "<A-b>",
  virtualedit = true,
  pause_autopairs = true,
}

local BLOCK = string.char(22)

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

---@param opts? table
function M.setup(opts)
  opts = vim.tbl_deep_extend("force", M.defaults, opts or {})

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

  return M
end

return M
