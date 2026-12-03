-- lsp-toggle.nvim: language servers start off; turn them on per server from a
-- picker of the servers for the current buffer.
--
-- How: vim.lsp.start is wrapped. A start for a server that isn't on is
-- skipped and remembered (config + buffer), so turning the server on later
-- replays exactly the starts that were skipped. This covers servers started
-- by vim.lsp.enable (lspconfig/LazyVim) and by hand with vim.lsp.start.

local M = {}

---@class lsp_toggle.Related
---@field ft string filetype whose servers to list
---@field markers string[] root markers that put this buffer in that project

---@class lsp_toggle.Config
---@field always_on? string[] servers that start as usual (still toggleable)
---@field related? table<string, lsp_toggle.Related> per buffer filetype
local defaults = {
  always_on = { "copilot" },
  related = {},
}

M.config = vim.deepcopy(defaults)

---@type table<string, boolean>
local on = {}

---@type table<integer, table<string, {config:table, opts:table}>>
local skipped = {}

local start ---@type fun(config:table, opts?:table):integer?

local function install()
  if start then
    return
  end
  start = vim.lsp.start
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.lsp.start = function(config, opts)
    opts = opts or {}
    local name = config and config.name
    if not name or on[name] then
      return start(config, opts)
    end
    local buf = opts.bufnr or vim.api.nvim_get_current_buf()
    if buf == 0 then
      buf = vim.api.nvim_get_current_buf()
    end
    skipped[buf] = skipped[buf] or {}
    skipped[buf][name] = { config = config, opts = opts }
  end

  vim.api.nvim_create_autocmd("BufWipeout", {
    group = vim.api.nvim_create_augroup("lsp_toggle", { clear = true }),
    callback = function(args)
      skipped[args.buf] = nil
    end,
  })
end

---@param opts? lsp_toggle.Config
function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})
  for _, name in ipairs(M.config.always_on) do
    on[name] = true
  end
  install()
end

---@param name string
function M.is_on(name)
  return on[name] == true
end

---@param name string
function M.enable(name)
  on[name] = true
  for buf, by_name in pairs(skipped) do
    local s = by_name[name]
    if s and vim.api.nvim_buf_is_loaded(buf) then
      by_name[name] = nil
      start(s.config, vim.tbl_extend("force", s.opts, { bufnr = buf }))
    end
  end
end

---@param name string
function M.disable(name)
  on[name] = nil
  for _, client in ipairs(vim.lsp.get_clients({ name = name })) do
    -- remember where it ran so turning it back on reattaches there
    for buf in pairs(client.attached_buffers) do
      skipped[buf] = skipped[buf] or {}
      skipped[buf][name] = { config = client.config, opts = { bufnr = buf } }
    end
    client:stop()
  end
end

---@param name string
function M.toggle(name)
  if on[name] then
    M.disable(name)
  else
    M.enable(name)
  end
end

-- Enabled configs that handle filetype `ft`.
local function servers_for(ft)
  local names = {}
  for name in pairs(vim.lsp._enabled_configs or {}) do
    local fts = (vim.lsp.config[name] or {}).filetypes
    if fts and vim.tbl_contains(fts, ft) then
      names[#names + 1] = name
    end
  end
  return names
end

---@param buf integer
function M.items(buf)
  local names = {} ---@type table<string, string|false> name -> note (false: this buffer)
  for name in pairs(skipped[buf] or {}) do
    names[name] = false
  end
  for _, c in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
    names[c.name] = false
  end
  local rel = M.config.related[vim.bo[buf].filetype]
  if rel and vim.fs.root(buf, rel.markers) then
    for _, name in ipairs(servers_for(rel.ft)) do
      if names[name] == nil then
        names[name] = "for ." .. rel.ft .. " files"
      end
    end
  end
  local list = {}
  for name, note in pairs(names) do
    local running = #vim.lsp.get_clients({ bufnr = buf, name = name }) > 0
    list[#list + 1] = { text = name, name = name, on = on[name] == true, running = running, note = note }
  end
  table.sort(list, function(a, b)
    return a.name < b.name
  end)
  return list
end

-- Picker of the current buffer's servers (snacks.nvim):
--   <CR> toggle and close, <Tab> toggle and keep the picker open.
function M.pick()
  if not start then
    M.setup()
  end
  local buf = vim.api.nvim_get_current_buf()
  Snacks.picker({
    title = "LSP (<CR> toggle · <Tab> toggle, stay)",
    layout = { preset = "select" },
    finder = function()
      return M.items(buf)
    end,
    format = function(item)
      local state = item.on and "on" or "off"
      if item.note then
        state = state .. " · " .. item.note
      elseif item.on and not item.running then
        state = "starting"
      end
      return {
        { item.on and "● " or "○ ", item.on and "DiagnosticOk" or "Comment" },
        { item.name },
        { "  " .. state, "Comment" },
      }
    end,
    confirm = function(picker, item)
      picker:close()
      if item then
        M.toggle(item.name)
      end
    end,
    actions = {
      lsp_toggle_stay = function(picker, item)
        if item then
          M.toggle(item.name)
          vim.defer_fn(function()
            picker:refresh()
          end, 200)
        end
      end,
    },
    win = {
      input = { keys = { ["<Tab>"] = { "lsp_toggle_stay", mode = { "i", "n" } } } },
      list = { keys = { ["<Tab>"] = "lsp_toggle_stay" } },
    },
  })
end

return M
