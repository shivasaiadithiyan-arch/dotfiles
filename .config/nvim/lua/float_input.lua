-- float_input.lua -- make vim.ui.input a visible window.
--
-- telescope-ui-select replaces vim.ui.select but leaves vim.ui.input as the
-- bare one-line cmdline prompt at the bottom of the screen, which is easy to
-- miss entirely in a floating scratchpad window. This replaces it with a
-- centred float that matches the telescope dropdowns.
--
-- It also unblocks the editor: vim.fn.input() halts nvim until you answer, so
-- a --remote-expr from outside (the $mod+t save-and-hide toggle) would hang.
-- A float is an ordinary buffer, so nvim keeps serving its socket.

local M = {}

function M.input(opts, on_confirm)
  opts = opts or {}
  on_confirm = on_confirm or function() end

  local prompt = (opts.prompt or 'Input'):gsub('%s*:%s*$', '')
  local default = opts.default or ''

  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'wipe'
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { default })

  local width = math.max(#prompt + 6, math.min(60, vim.o.columns - 8))
  local win = vim.api.nvim_open_win(buf, true, {
    relative = 'editor',
    width = width,
    height = 1,
    row = math.max(0, math.floor(vim.o.lines / 2) - 2),
    col = math.max(0, math.floor((vim.o.columns - width) / 2)),
    style = 'minimal',
    border = 'rounded',
    title = ' ' .. prompt .. ' ',
    title_pos = 'center',
  })

  local answered = false
  local function finish(value)
    if answered then return end
    answered = true
    vim.cmd 'stopinsert'
    if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, true) end
    -- Deferred so the window is really gone before the callback opens another.
    vim.schedule(function() on_confirm(value) end)
  end

  local function confirm() finish(vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or '') end
  local function cancel() finish(nil) end

  vim.keymap.set({ 'i', 'n' }, '<CR>', confirm, { buffer = buf, nowait = true })
  vim.keymap.set({ 'i', 'n' }, '<Esc>', cancel, { buffer = buf, nowait = true })
  vim.keymap.set('n', 'q', cancel, { buffer = buf, nowait = true })
  vim.api.nvim_create_autocmd({ 'BufLeave', 'WinLeave' }, {
    buffer = buf,
    once = true,
    callback = cancel,
  })

  vim.cmd 'startinsert!'
end

function M.setup() vim.ui.input = M.input end

return M
