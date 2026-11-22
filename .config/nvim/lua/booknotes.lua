-- booknotes.lua -- quick notes while reading, one file per book.
--
-- Launching asks the one question that matters: a new note, or one of the
-- existing ones. After that it is an ordinary markdown buffer, so nothing
-- here is needed to read the notes back -- they are plain files in
-- ~/notes/books/ and will outlive this config.
--
-- Opening a note appends a dated heading and drops you at the end in insert
-- mode, so the gap between "I want to write this down" and typing is one
-- keypress. If you write nothing, the empty heading is stripped on save.
--
--   Notes:   ~/notes/books/      (override with $BOOK_NOTES_DIR)
--   Toggle:  $mod+t  (i3 scratchpad, see ~/.config/i3/booknote.sh)

local M = {}

M.config = {
  dir = vim.env.BOOK_NOTES_DIR or (vim.env.HOME .. '/notes/books'),
  ext = '.md',
}

---------------------------------------------------------------------------
-- files
---------------------------------------------------------------------------

local function ensure_dir() vim.fn.mkdir(M.config.dir, 'p') end

local function today() return os.date '%Y-%m-%d' end

--- "Atomic Habits" -> "atomic-habits"
local function slugify(title)
  local s = title:lower()
  s = s:gsub('[^%w%s%-]', '')
  s = s:gsub('%s+', '-')
  s = s:gsub('%-+', '-')
  s = s:gsub('^%-', ''):gsub('%-$', '')
  return s
end

--- The '# Heading' on line one, falling back to the filename.
local function title_of(path)
  local f = io.open(path, 'r')
  if f then
    for _ = 1, 5 do
      local line = f:read 'l'
      if not line then break end
      local heading = line:match '^#%s+(.+)$'
      if heading then
        f:close()
        return vim.trim(heading)
      end
    end
    f:close()
  end
  return (vim.fs.basename(path):gsub('%' .. M.config.ext .. '$', ''))
end

local function ago(mtime)
  local days = math.floor((os.time() - mtime) / 86400)
  if days <= 0 then return 'today' end
  if days == 1 then return 'yesterday' end
  if days < 7 then return days .. 'd ago' end
  if days < 30 then return math.floor(days / 7) .. 'w ago' end
  return math.floor(days / 30) .. 'mo ago'
end

--- Every note, most recently edited first.
function M.list()
  ensure_dir()
  local out = {}
  for name, kind in vim.fs.dir(M.config.dir) do
    if kind == 'file' and name:sub(-#M.config.ext) == M.config.ext then
      local path = M.config.dir .. '/' .. name
      local st = vim.uv.fs_stat(path)
      table.insert(out, { path = path, name = name, title = title_of(path), mtime = st and st.mtime.sec or 0 })
    end
  end
  table.sort(out, function(a, b) return a.mtime > b.mtime end)
  return out
end

local function is_note(path)
  if path == '' then return false end
  return vim.fs.normalize(path):sub(1, #vim.fs.normalize(M.config.dir)) == vim.fs.normalize(M.config.dir)
end

---------------------------------------------------------------------------
-- the dated-heading convention
---------------------------------------------------------------------------

local DATE_HEADING = '^##%s+%d%d%d%d%-%d%d%-%d%d%s*$'

local function last_nonblank(lines)
  for i = #lines, 1, -1 do
    if vim.trim(lines[i]) ~= '' then return i end
  end
  return 0
end

--- Append today's heading unless it is already there. Returns the line to sit on.
local function ensure_today(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local heading = '## ' .. today()
  for i = #lines, 1, -1 do
    if vim.trim(lines[i]) == heading then return #lines end
  end
  local keep = last_nonblank(lines)
  local out = vim.list_slice(lines, 1, keep)
  vim.list_extend(out, { '', heading, '', '' })
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, out)
  return #out
end

--- Drop a dated heading nobody wrote under, plus trailing blank lines.
local function tidy(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local i = last_nonblank(lines)
  if i > 0 and lines[i]:match(DATE_HEADING) then
    lines = vim.list_slice(lines, 1, i - 1)
    i = last_nonblank(lines)
  end
  lines = vim.list_slice(lines, 1, i)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
end

---------------------------------------------------------------------------
-- actions
---------------------------------------------------------------------------

--- Open a note, ready to type at the bottom.
function M.open(path, opts)
  opts = opts or {}
  vim.cmd.edit(vim.fn.fnameescape(path))
  local buf = vim.api.nvim_get_current_buf()
  local line = ensure_today(buf)
  vim.api.nvim_win_set_cursor(0, { math.max(1, line), 0 })
  if opts.insert ~= false then vim.cmd 'startinsert!' end
end

function M.new(opts)
  opts = opts or {}
  vim.ui.input({ prompt = 'Book / note title: ' }, function(title)
    if not title or vim.trim(title) == '' then return end
    title = vim.trim(title)
    local slug = slugify(title)
    if slug == '' then slug = os.date '%Y%m%d-%H%M%S' end
    local path = M.config.dir .. '/' .. slug .. M.config.ext
    if vim.uv.fs_stat(path) then
      vim.notify('A note by that name exists -- opening it', vim.log.levels.WARN)
      return M.open(path, opts)
    end
    ensure_dir()
    vim.fn.writefile({ '# ' .. title, '' }, path)
    M.open(path, opts)
  end)
end

function M.pick(opts)
  local list = M.list()
  if #list == 0 then return M.new(opts) end
  vim.ui.select(list, {
    prompt = 'Open note',
    format_item = function(n) return ('%-40s %s'):format(n.title, ago(n.mtime)) end,
  }, function(choice)
    if choice then M.open(choice.path, opts) end
  end)
end

--- Full-text search across every note.
function M.search()
  ensure_dir()
  local ok = pcall(function() require('telescope.builtin').live_grep { prompt_title = 'Search notes', cwd = M.config.dir } end)
  if not ok then
    vim.ui.input({ prompt = 'Search notes: ' }, function(q)
      if not q or q == '' then return end
      vim.cmd(('silent! grep! %s %s'):format(vim.fn.shellescape(q), vim.fn.fnameescape(M.config.dir .. '/*' .. M.config.ext)))
      vim.cmd 'copen'
    end)
  end
end

--- Insert a heading for today wherever the cursor is.
function M.today_heading()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  vim.api.nvim_buf_set_lines(0, row, row, false, { '', '## ' .. today(), '' })
  vim.api.nvim_win_set_cursor(0, { row + 3, 0 })
  vim.cmd 'startinsert!'
end

function M.rename()
  local old = vim.api.nvim_buf_get_name(0)
  if not is_note(old) then return vim.notify('Not a note', vim.log.levels.WARN) end
  vim.ui.input({ prompt = 'New title: ', default = title_of(old) }, function(title)
    if not title or vim.trim(title) == '' then return end
    title = vim.trim(title)
    local slug = slugify(title)
    if slug == '' then return vim.notify('That title has no usable characters', vim.log.levels.ERROR) end
    local new = M.config.dir .. '/' .. slug .. M.config.ext
    if new ~= old and vim.uv.fs_stat(new) then return vim.notify('A note by that name already exists', vim.log.levels.ERROR) end

    -- Rewrite the '# Heading' line so the title and the filename agree.
    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    for i, l in ipairs(lines) do
      if l:match '^#%s+' then
        vim.api.nvim_buf_set_lines(0, i - 1, i, false, { '# ' .. title })
        break
      end
    end
    vim.cmd 'silent write'
    if new ~= old then
      local ok, err = vim.uv.fs_rename(old, new)
      if not ok then return vim.notify('Rename failed: ' .. tostring(err), vim.log.levels.ERROR) end
      vim.cmd.edit(vim.fn.fnameescape(new))
      vim.api.nvim_buf_delete(vim.fn.bufnr(old), { force = true })
    end
    vim.notify('Renamed to ' .. title)
  end)
end

function M.delete()
  local path = vim.api.nvim_buf_get_name(0)
  if not is_note(path) then return vim.notify('Not a note', vim.log.levels.WARN) end
  local name = title_of(path)
  vim.ui.select({ 'No, keep it', 'Yes, delete it' }, { prompt = 'Delete "' .. name .. '"?' }, function(choice)
    if choice ~= 'Yes, delete it' then return end
    local buf = vim.api.nvim_get_current_buf()
    local ok, err = vim.uv.fs_unlink(path)
    if not ok then return vim.notify('Delete failed: ' .. tostring(err), vim.log.levels.ERROR) end
    vim.api.nvim_buf_delete(buf, { force = true })
    vim.notify('Deleted ' .. name)
    M.pick { insert = false }
  end)
end

--- The launcher question: new note, or one of the old ones.
function M.start()
  ensure_dir()
  local list = M.list()
  -- Asked every time, even with nothing to open yet: a predictable first
  -- question beats a shortcut that changes what the key does.
  vim.ui.select({ 'new', 'open' }, {
    prompt = 'Book notes',
    format_item = function(c)
      if c == 'new' then return '+  New note' end
      if #list == 0 then return '>  Open an existing note  (none yet)' end
      return ('>  Open an existing note  (%d)'):format(#list)
    end,
  }, function(choice)
    if choice == 'new' then
      M.new()
    elseif choice == 'open' then
      M.pick()
    else
      vim.notify '<leader>nn new note   <leader>no open   <leader>nf search'
    end
  end)
end

--- Called by the i3 toggle before hiding the window. Writes every modified
--- note without touching modes, so an open prompt or picker survives.
function M.stash()
  pcall(function() vim.cmd 'silent! wall' end)
  return 'ok'
end

---------------------------------------------------------------------------
-- wiring
---------------------------------------------------------------------------

function M.attach(buf)
  local function map(lhs, fn, desc) vim.keymap.set('n', lhs, fn, { buffer = buf, desc = desc }) end
  map('<leader>nt', M.today_heading, 'Heading for today')
  map('<leader>nr', M.rename, 'Rename note')
  map('<leader>nd', M.delete, 'Delete note')

  vim.bo[buf].textwidth = 0
  vim.wo.wrap = true
  vim.wo.linebreak = true -- wrap on words, not mid-word
  vim.wo.spell = true
  vim.wo.conceallevel = 2

  vim.api.nvim_create_autocmd('BufWritePre', {
    buffer = buf,
    group = vim.api.nvim_create_augroup('booknotes-tidy-' .. buf, { clear = true }),
    desc = 'Drop an unused dated heading before saving',
    callback = function() tidy(buf) end,
  })
end

function M.setup(opts)
  M.config = vim.tbl_deep_extend('force', M.config, opts or {})

  vim.keymap.set('n', '<leader>nn', function() M.new() end, { desc = 'New note' })
  vim.keymap.set('n', '<leader>no', function() M.pick() end, { desc = 'Open note' })
  vim.keymap.set('n', '<leader>nf', M.search, { desc = 'Search notes' })

  vim.api.nvim_create_user_command('Note', function(a)
    if a.args ~= '' then
      ensure_dir()
      M.open(M.config.dir .. '/' .. slugify(a.args) .. M.config.ext)
    else
      M.start()
    end
  end, { nargs = '?', desc = 'Open the book notes' })

  local ok, wk = pcall(require, 'which-key')
  if ok then wk.add { { '<leader>n', group = 'Notes' } } end

  vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufNewFile' }, {
    pattern = M.config.dir .. '/*' .. M.config.ext,
    group = vim.api.nvim_create_augroup('booknotes', { clear = true }),
    callback = function(ev) M.attach(ev.buf) end,
  })
end

return M
