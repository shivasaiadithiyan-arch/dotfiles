-- sticky.lua -- one sticky note per day.
--
-- $mod+n asks the only two questions worth asking: today's note, or an older
-- one by date. "Today" opens the note for today, creating it from a dated
-- template if this is the first time you have reached for it. "Browse" takes a
-- date and opens that day, or tells you plainly that nothing was written then.
--
-- Storage is deliberately boring: one small markdown file per day, named
-- dd-mm-yy, in a single flat folder. A day's note is typically under a
-- kilobyte of text, which is also the cheapest thing it can be -- see the
-- comment above M.archive for where the real disk cost hides and what the
-- archive does about it.
--
--   Notes:   ~/notes/sticky/     (override with $STICKY_DIR)
--   Files:   ~/notes/sticky/23-11-26.md
--   Toggle:  $mod+n  (i3 scratchpad, see ~/.config/i3/sticky.sh)

local M = {}

M.config = {
  dir = vim.env.STICKY_DIR or (vim.env.HOME .. '/notes/sticky'),
  ext = '.md',
  -- Whole months this far back (or further) are fair game for :StickyArchive.
  -- 2 keeps the current month and the one before it loose and editable.
  archive_after_months = 2,
}

local function archive_dir() return M.config.dir .. '/archive' end

---------------------------------------------------------------------------
-- dates
---------------------------------------------------------------------------

--- Noon, so a DST shift can never roll the date over.
local function at_noon(y, m, d) return os.time { year = y, month = m, day = d, hour = 12 } end

local function today() return at_noon(tonumber(os.date '%Y'), tonumber(os.date '%m'), tonumber(os.date '%d')) end

local function ordinal(n)
  local suffix = 'th'
  if n % 100 < 11 or n % 100 > 13 then
    local last = n % 10
    if last == 1 then
      suffix = 'st'
    elseif last == 2 then
      suffix = 'nd'
    elseif last == 3 then
      suffix = 'rd'
    end
  end
  return n .. suffix
end

--- "23rd, Nov 2026" -- the form already used by hand in the old single note.
local function long_date(t) return ('%s, %s %s'):format(ordinal(tonumber(os.date('%d', t))), os.date('%b', t), os.date('%Y', t)) end

local function fname(t) return os.date('%d-%m-%y', t) .. M.config.ext end

local function path_for(t) return M.config.dir .. '/' .. fname(t) end

--- dd-mm-yy.md -> the timestamp it stands for, or nil if the name is something else.
local function date_of_name(name)
  local d, m, y = name:match('^(%d%d)%-(%d%d)%-(%d%d)%' .. M.config.ext .. '$')
  if not d then return nil end
  return at_noon(2000 + tonumber(y), tonumber(m), tonumber(d))
end

local MONTHS = {
  jan = 1,
  feb = 2,
  mar = 3,
  apr = 4,
  may = 5,
  jun = 6,
  jul = 7,
  aug = 8,
  sep = 9,
  oct = 10,
  nov = 11,
  dec = 12,
}

--- Reject a date the calendar does not have: os.time happily turns 31-02 into
--- the 3rd of March, and silently opening the wrong day is worse than an error.
local function exact(y, m, d)
  local t = at_noon(y, m, d)
  if tonumber(os.date('%d', t)) ~= d or tonumber(os.date('%m', t)) ~= m or tonumber(os.date('%Y', t)) ~= y then return nil end
  return t
end

--- Accepts what you would actually type: 23-11-26, 23/11/2026, 231126,
--- 2026-11-23, a bare 23 for this month, 23 nov, nov 23, today, yesterday, -3.
function M.parse_date(s)
  s = vim.trim((s or ''):lower())
  if s == '' then return nil end

  if s == 'today' or s == 't' then return today() end
  if s == 'yesterday' or s == 'y' then return today() - 86400 end
  if s == 'tomorrow' then return today() + 86400 end

  local back = s:match '^%-(%d+)$'
  if back then return today() - tonumber(back) * 86400 end

  local now_y, now_m = tonumber(os.date '%Y'), tonumber(os.date '%m')

  -- dd-mm-yy / dd-mm-yyyy, with - / . or a space between
  local d, m, y = s:match '^(%d%d?)[-/.%s](%d%d?)[-/.%s](%d%d%d?%d?)$'
  if d then
    y = tonumber(y)
    if y < 100 then y = 2000 + y end
    return exact(y, tonumber(m), tonumber(d))
  end

  -- yyyy-mm-dd, for when muscle memory hands over an ISO date
  y, m, d = s:match '^(%d%d%d%d)[-/.](%d%d?)[-/.](%d%d?)$'
  if y then return exact(tonumber(y), tonumber(m), tonumber(d)) end

  -- ddmmyy, typed without separators
  d, m, y = s:match '^(%d%d)(%d%d)(%d%d)$'
  if d then return exact(2000 + tonumber(y), tonumber(m), tonumber(d)) end

  -- "23 nov" / "nov 23", with or without a year
  local day_part, mon_part, year_part = s:match '^(%d%d?)%s+(%a%a%a)%a*%s*(%d*)$'
  if not day_part then
    mon_part, day_part, year_part = s:match '^(%a%a%a)%a*%s+(%d%d?)%s*(%d*)$'
  end
  if day_part and MONTHS[mon_part] then
    y = tonumber(year_part) or now_y
    if year_part == '' then y = now_y end
    if y < 100 then y = 2000 + y end
    return exact(y, MONTHS[mon_part], tonumber(day_part))
  end

  -- a bare day number means this month
  d = s:match '^(%d%d?)$'
  if d then return exact(now_y, now_m, tonumber(d)) end

  return nil
end

---------------------------------------------------------------------------
-- files
---------------------------------------------------------------------------

local function ensure_dir() vim.fn.mkdir(M.config.dir, 'p') end

local function is_sticky(path)
  if path == '' then return false end
  return date_of_name(vim.fs.basename(path)) ~= nil and vim.fs.normalize(vim.fs.dirname(path)) == vim.fs.normalize(M.config.dir)
end

--- Every loose day note, newest first.
function M.list()
  ensure_dir()
  local out = {}
  for name, kind in vim.fs.dir(M.config.dir) do
    if kind == 'file' then
      local t = date_of_name(name)
      if t then table.insert(out, { path = M.config.dir .. '/' .. name, name = name, time = t }) end
    end
  end
  table.sort(out, function(a, b) return a.time > b.time end)
  return out
end

local function count_boxes(lines)
  local done, total = 0, 0
  for _, l in ipairs(lines) do
    local box = l:match '^%s*[-*+]%s+%[(.)%]'
    if box then
      total = total + 1
      if box ~= ' ' then done = done + 1 end
    end
  end
  return done, total
end

--- A fresh day: its heading and one empty box to type into.
local function template(t) return { '# ' .. long_date(t), '', '- [ ] ', '' } end

---------------------------------------------------------------------------
-- opening
---------------------------------------------------------------------------

--- Sit on the first empty checkbox if the day is still blank, otherwise at the
--- end -- the two places you ever want to be when a sticky note opens.
local function place_cursor(insert)
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  for i, l in ipairs(lines) do
    if l:match '^%s*[-*+]%s+%[ %]%s*$' then
      vim.api.nvim_win_set_cursor(0, { i, #l })
      if insert then vim.cmd 'startinsert!' end
      return
    end
  end
  vim.api.nvim_win_set_cursor(0, { #lines, 0 })
  if insert then vim.cmd 'startinsert!' end
end

--- Open the note for a day. create = true writes the template first.
function M.open(t, opts)
  opts = opts or {}
  local path = path_for(t)
  if not vim.uv.fs_stat(path) then
    if not opts.create then return false end
    ensure_dir()
    vim.fn.writefile(template(t), path)
  end
  vim.cmd.edit(vim.fn.fnameescape(path))
  place_cursor(opts.insert ~= false)
  return true
end

--- Today's note, created on the spot if this is the first look at it.
function M.today(opts)
  opts = vim.tbl_extend('force', { create = true }, opts or {})
  local fresh = not vim.uv.fs_stat(path_for(today()))
  M.open(today(), opts)
  if fresh then vim.notify('New sticky for ' .. long_date(today())) end
end

--- Is this day sitting in a month archive?
local function archived_path(t)
  local tar = archive_dir() .. '/' .. os.date('%Y-%m', t) .. '.tar.gz'
  if not vim.uv.fs_stat(tar) then return nil end
  local listed = vim.fn.systemlist { 'tar', '-tzf', tar }
  if vim.v.shell_error ~= 0 then return nil end
  for _, entry in ipairs(listed) do
    if vim.fs.basename(entry) == fname(t) then return tar, entry end
  end
  return nil
end

--- Pull one day back out of its month archive so it can be read and edited.
local function restore(t)
  local tar, entry = archived_path(t)
  if not tar then return false end
  ensure_dir()
  vim.fn.system { 'tar', '-xzf', tar, '-C', M.config.dir, entry }
  if vim.v.shell_error ~= 0 then return false end
  -- tar may have recreated a folder around it; flatten that back out.
  local extracted = M.config.dir .. '/' .. entry
  if entry ~= fname(t) and vim.uv.fs_stat(extracted) then vim.uv.fs_rename(extracted, path_for(t)) end
  return vim.uv.fs_stat(path_for(t)) ~= nil
end

--- The browse half of the launcher: a date in, that day's note out.
function M.browse()
  vim.ui.input({ prompt = 'Date (dd-mm-yy)' }, function(answer)
    if not answer or vim.trim(answer) == '' then return end
    local t = M.parse_date(answer)
    if not t then return vim.notify(('Not a date I understand: %q'):format(answer), vim.log.levels.ERROR) end

    if M.open(t) then return end
    if archived_path(t) and restore(t) then
      M.open(t, { insert = false })
      return vim.notify('Restored ' .. long_date(t) .. ' from the archive')
    end
    -- Exactly what was asked for: say it is not there, and do not invent it.
    vim.notify(('Not found -- no sticky for %s'):format(long_date(t)), vim.log.levels.WARN)
  end)
end

--- The same thing as browse, for when you would rather see the days you have.
function M.pick()
  local list = M.list()
  if #list == 0 then return vim.notify('No stickies yet', vim.log.levels.WARN) end
  vim.ui.select(list, {
    prompt = 'Sticky notes',
    format_item = function(n)
      local lines = vim.fn.readfile(n.path)
      local done, total = count_boxes(lines)
      local tally = total > 0 and ('%d/%d done'):format(done, total) or ''
      return ('%-18s %-10s %s'):format(long_date(n.time), os.date('%a', n.time), tally)
    end,
  }, function(choice)
    if choice then M.open(choice.time, { insert = false }) end
  end)
end

--- Full-text search across every day.
function M.search()
  ensure_dir()
  local ok = pcall(function() require('telescope.builtin').live_grep { prompt_title = 'Search stickies', cwd = M.config.dir } end)
  if ok then return end
  vim.ui.input({ prompt = 'Search stickies' }, function(q)
    if not q or q == '' then return end
    vim.cmd(('silent! grep! %s %s'):format(vim.fn.shellescape(q), vim.fn.fnameescape(M.config.dir .. '/*' .. M.config.ext)))
    vim.cmd 'copen'
  end)
end

---------------------------------------------------------------------------
-- inside a note
---------------------------------------------------------------------------

--- [ ] <-> [x] on the current line, and a plain bullet becomes a box.
function M.toggle_box()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local line = vim.api.nvim_buf_get_lines(0, row - 1, row, false)[1] or ''
  local out
  if line:match '^%s*[-*+]%s+%[ %]' then
    out = line:gsub('%[ %]', '[x]', 1)
  elseif line:match '^%s*[-*+]%s+%[.%]' then
    out = line:gsub('%[.%]', '[ ]', 1)
  elseif line:match '^%s*[-*+]%s+' then
    out = line:gsub('^(%s*[-*+]%s+)', '%1[ ] ', 1)
  else
    return
  end
  vim.api.nvim_buf_set_lines(0, row - 1, row, false, { out })
end

--- Unfinished business from the last day you wrote anything, appended here.
--- Not automatic: a day's note should say what you chose to carry, not what
--- an editor decided to drag along behind you.
function M.carry_over()
  local path = vim.api.nvim_buf_get_name(0)
  if not is_sticky(path) then return vim.notify('Not a sticky note', vim.log.levels.WARN) end
  local mine = date_of_name(vim.fs.basename(path))

  local prev
  for _, n in ipairs(M.list()) do
    if n.time < mine then
      prev = n
      break
    end
  end
  if not prev then return vim.notify('No earlier sticky to carry from', vim.log.levels.WARN) end

  -- An unchecked item plus whatever is indented under it.
  local picked, taking, base = {}, false, 0
  for _, l in ipairs(vim.fn.readfile(prev.path)) do
    local indent = #(l:match '^%s*')
    if l:match '^%s*[-*+]%s+%[ %]' then
      taking, base = true, indent
      table.insert(picked, l)
    elseif taking and vim.trim(l) ~= '' and indent > base then
      table.insert(picked, l)
    else
      taking = false
    end
  end
  if #picked == 0 then return vim.notify(('Nothing open on %s'):format(long_date(prev.time))) end

  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local keep = #lines
  while keep > 0 and vim.trim(lines[keep]) == '' do
    keep = keep - 1
  end
  local out = vim.list_slice(lines, 1, keep)
  vim.list_extend(out, { '', ('## Carried from %s'):format(long_date(prev.time)) })
  vim.list_extend(out, picked)
  table.insert(out, '')
  vim.api.nvim_buf_set_lines(0, 0, -1, false, out)
  vim.notify(('Carried %d open item%s from %s'):format(#picked, #picked == 1 and '' or 's', long_date(prev.time)))
end

--- Step to the previous (-1) or next (1) day that actually has a note.
function M.hop(step)
  local path = vim.api.nvim_buf_get_name(0)
  local mine = is_sticky(path) and date_of_name(vim.fs.basename(path)) or today()
  local list = M.list() -- newest first
  local target
  if step < 0 then
    for _, n in ipairs(list) do
      if n.time < mine then
        target = n
        break
      end
    end
  else
    for i = #list, 1, -1 do
      if list[i].time > mine then
        target = list[i]
        break
      end
    end
  end
  if not target then return vim.notify(step < 0 and 'No earlier sticky' or 'No later sticky', vim.log.levels.WARN) end
  M.open(target.time, { insert = false })
end

---------------------------------------------------------------------------
-- disk
---------------------------------------------------------------------------

--- Where the cost actually is.
---
--- A day's note is a few hundred bytes of text, but a filesystem hands out
--- space in blocks -- 4 KiB on ext4 -- so every day costs 4 KiB whatever it
--- says. Gzipping each note on its own would therefore save nothing at all:
--- a 400-byte file and a 250-byte file both occupy one block.
---
--- Rolling a whole month into one .tar.gz is where it pays: 30 blocks become
--- one small file, so a year of notes lands at tens of kilobytes instead of
--- 1.4 MB. Browse still finds an archived day and restores it on demand, so
--- nothing becomes unreachable.
function M.archive()
  ensure_dir()
  local cutoff = os.time { year = tonumber(os.date '%Y'), month = tonumber(os.date '%m') - (M.config.archive_after_months - 1), day = 1, hour = 12 }
  local months = {}
  for _, n in ipairs(M.list()) do
    if n.time < cutoff then
      local key = os.date('%Y-%m', n.time)
      months[key] = months[key] or {}
      table.insert(months[key], n.name)
    end
  end
  if vim.tbl_isempty(months) then return vim.notify 'Nothing old enough to archive' end

  vim.fn.mkdir(archive_dir(), 'p')
  local packed, freed = 0, 0
  for key, names in pairs(months) do
    local tar = archive_dir() .. '/' .. key .. '.tar.gz'
    -- -u is not available for compressed archives, so an existing month is
    -- unpacked alongside and repacked whole.
    if vim.uv.fs_stat(tar) then vim.fn.system { 'tar', '-xzf', tar, '-C', M.config.dir } end
    local all = {}
    for name in vim.fs.dir(M.config.dir) do
      local t = date_of_name(name)
      if t and os.date('%Y-%m', t) == key then table.insert(all, name) end
    end
    table.sort(all)
    local args = { 'tar', '-czf', tar, '-C', M.config.dir }
    vim.list_extend(args, all)
    vim.fn.system(args)
    if vim.v.shell_error ~= 0 then
      vim.notify('Archiving ' .. key .. ' failed; left the notes alone', vim.log.levels.ERROR)
    else
      for _, name in ipairs(all) do
        local st = vim.uv.fs_stat(M.config.dir .. '/' .. name)
        freed = freed + ((st and st.blocks or 0) * 512)
        vim.uv.fs_unlink(M.config.dir .. '/' .. name)
        packed = packed + 1
      end
    end
  end
  vim.notify(('Archived %d note%s, freeing %.0f KB'):format(packed, packed == 1 and '' or 's', freed / 1024))
end

--- What the stickies really cost, text and blocks side by side.
function M.stats()
  ensure_dir()
  local list = M.list()
  local text, blocks = 0, 0
  for _, n in ipairs(list) do
    local st = vim.uv.fs_stat(n.path)
    if st then
      text = text + st.size
      blocks = blocks + st.blocks * 512
    end
  end

  local arch_count, arch_bytes = 0, 0
  if vim.uv.fs_stat(archive_dir()) then
    for name, kind in vim.fs.dir(archive_dir()) do
      if kind == 'file' and name:sub(-7) == '.tar.gz' then
        local st = vim.uv.fs_stat(archive_dir() .. '/' .. name)
        arch_count = arch_count + 1
        arch_bytes = arch_bytes + (st and st.size or 0)
      end
    end
  end

  local out = {
    ('Sticky notes in %s'):format(M.config.dir),
    ('  loose days   %d'):format(#list),
    ('  text         %.1f KB  (%.0f bytes/day average)'):format(text / 1024, #list > 0 and text / #list or 0),
    ('  on disk      %.1f KB  (4 KB block minimum per file)'):format(blocks / 1024),
  }
  if arch_count > 0 then
    table.insert(out, ('  archives     %d month%s, %.1f KB total'):format(arch_count, arch_count == 1 and '' or 's', arch_bytes / 1024))
  end
  table.insert(out, ('  :StickyArchive rolls months older than %d into one .tar.gz each'):format(M.config.archive_after_months))
  vim.notify(table.concat(out, '\n'))
end

---------------------------------------------------------------------------
-- launcher
---------------------------------------------------------------------------

--- The question $mod+n asks on a cold start.
function M.start()
  ensure_dir()
  local has_today = vim.uv.fs_stat(path_for(today())) ~= nil
  local count = #M.list()
  vim.ui.select({ 'today', 'browse' }, {
    prompt = 'Sticky note',
    format_item = function(c)
      if c == 'today' then return ('*  Today  --  %s%s'):format(long_date(today()), has_today and '' or '  (new)') end
      return ('>  Browse by date  (%d day%s saved)'):format(count, count == 1 and '' or 's')
    end,
  }, function(choice)
    if choice == 'today' then
      M.today()
    elseif choice == 'browse' then
      M.browse()
    else
      vim.notify '<leader>jj today   <leader>jb browse   <leader>jl list   <leader>jf search'
    end
  end)
end

--- Called by the i3 toggle before hiding the window. Saves without touching
--- modes, so an open prompt or picker survives being stashed away.
function M.stash()
  pcall(function() vim.cmd 'silent! wall' end)
  return 'ok'
end

---------------------------------------------------------------------------
-- wiring
---------------------------------------------------------------------------

local function winbar(buf)
  local t = date_of_name(vim.fs.basename(vim.api.nvim_buf_get_name(buf)))
  if not t then return end
  local done, total = count_boxes(vim.api.nvim_buf_get_lines(buf, 0, -1, false))
  local right = total > 0 and ('%d/%d done'):format(done, total) or 'no items'
  if total > 0 and done == total then right = right .. '  *' end
  vim.wo.winbar = ('%%#Title# %s %%#Comment#(%s)%%=%%#Title#%s '):format(long_date(t), os.date('%A', t), right)
end

function M.attach(buf)
  local function map(lhs, fn, desc) vim.keymap.set('n', lhs, fn, { buffer = buf, desc = desc }) end
  map('<leader>jx', M.toggle_box, 'Toggle checkbox')
  map('<leader>jc', M.carry_over, 'Carry over unfinished')
  map('[d', function() M.hop(-1) end, 'Previous sticky day')
  map(']d', function() M.hop(1) end, 'Next sticky day')

  -- A day note is a scratch list, not source you will bisect later: skipping
  -- the undo file keeps a few KB per day out of ~/.local/state/nvim/undo.
  vim.bo[buf].undofile = false
  vim.bo[buf].textwidth = 0

  local group = vim.api.nvim_create_augroup('sticky-buf-' .. buf, { clear = true })
  vim.api.nvim_create_autocmd({ 'BufWinEnter', 'BufEnter' }, {
    buffer = buf,
    group = group,
    desc = 'Window-local options are per window, so set them each time this buffer is shown',
    callback = function()
      vim.wo.wrap = true
      vim.wo.linebreak = true
      vim.wo.cursorline = true
      vim.wo.conceallevel = 2
      winbar(buf)
    end,
  })
  vim.api.nvim_create_autocmd({ 'TextChanged', 'TextChangedI', 'BufWritePost' }, {
    buffer = buf,
    group = group,
    desc = 'Keep the checkbox tally in the winbar current',
    callback = function() winbar(buf) end,
  })
  vim.api.nvim_create_autocmd('BufWritePre', {
    buffer = buf,
    group = group,
    desc = 'Trim trailing blank lines so a day note stays as small as it reads',
    callback = function()
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      local keep = #lines
      while keep > 0 and vim.trim(lines[keep]) == '' do
        keep = keep - 1
      end
      if keep < #lines then vim.api.nvim_buf_set_lines(buf, keep, -1, false, {}) end
    end,
  })
end

function M.setup(opts)
  M.config = vim.tbl_deep_extend('force', M.config, opts or {})

  vim.keymap.set('n', '<leader>jj', function() M.today() end, { desc = "Today's sticky" })
  vim.keymap.set('n', '<leader>jb', M.browse, { desc = 'Browse sticky by date' })
  vim.keymap.set('n', '<leader>jl', M.pick, { desc = 'List stickies' })
  vim.keymap.set('n', '<leader>jf', M.search, { desc = 'Search stickies' })

  vim.api.nvim_create_user_command('Sticky', function(a)
    if a.args == '' then return M.start() end
    local t = M.parse_date(a.args)
    if not t then return vim.notify(('Not a date I understand: %q'):format(a.args), vim.log.levels.ERROR) end
    if M.open(t, { create = t == today() }) then return end
    if archived_path(t) and restore(t) then return M.open(t, { insert = false }) end
    vim.notify(('Not found -- no sticky for %s'):format(long_date(t)), vim.log.levels.WARN)
  end, { nargs = '?', desc = 'Open a sticky note by date' })

  vim.api.nvim_create_user_command('StickyArchive', M.archive, { desc = 'Roll old months into one .tar.gz each' })
  vim.api.nvim_create_user_command('StickyStats', M.stats, { desc = 'What the sticky notes cost on disk' })

  local ok, wk = pcall(require, 'which-key')
  if ok then wk.add { { '<leader>j', group = 'Sticky' } } end

  vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufNewFile' }, {
    pattern = M.config.dir .. '/*' .. M.config.ext,
    group = vim.api.nvim_create_augroup('sticky', { clear = true }),
    callback = function(ev)
      if date_of_name(vim.fs.basename(vim.api.nvim_buf_get_name(ev.buf))) then M.attach(ev.buf) end
    end,
  })
end

return M
