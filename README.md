# lsp-toggle.nvim

Keep Neovim fast: language servers start **off**, and you turn them on per
server from a picker when you need them.

- Opening a file starts no language servers, except the ones in `always_on`.
- `pick()` lists the servers for the current buffer, each shown as on or off.
  - `<CR>` toggles the highlighted server and closes the picker.
  - `<Tab>` toggles it and keeps the picker open.
- Turning a server on attaches it to every open buffer it would have run on.
  Turning it off stops it.
- On/off lasts for the session and applies to all buffers.

It works by wrapping `vim.lsp.start`. A start for a server that isn't on is
skipped and remembered, and turning the server on replays those starts. That
covers servers enabled with `vim.lsp.enable` (nvim-lspconfig, LazyVim) and
servers started by hand with `vim.lsp.start`.

Requires Neovim 0.11+ and [snacks.nvim](https://github.com/folke/snacks.nvim)
for the picker.

## Install (lazy.nvim / LazyVim)

The plugin must load at startup, before any file opens, so it can wrap
`vim.lsp.start` before servers start.

```lua
{
  "jackielii/lsp-toggle.nvim",
  lazy = false,
  dependencies = { "folke/snacks.nvim" },
  keys = {
    { "<leader>ul", function() require("lsp-toggle").pick() end, desc = "Toggle language servers" },
  },
  opts = {
    always_on = { "copilot" },
  },
}
```

In LazyVim, `<leader>ul` is normally the line-number toggle. A key in the
plugin spec's `keys` takes priority, because LazyVim skips its own default
for any key a spec already defines.

## Options

```lua
{
  -- Servers that start as usual. They are still listed and toggleable.
  always_on = { "copilot" },

  -- Filetypes that live inside another language's project. In these buffers
  -- the picker also lists that language's servers, which then run on that
  -- language's files, not on this buffer. Example: a .gsx file in a Go module
  -- lists gopls.
  related = {
    gsx = { ft = "go", markers = { "go.mod", "go.work" } },
  },
}
```

## API

- `require("lsp-toggle").setup(opts)`
- `require("lsp-toggle").pick()`: open the picker.
- `require("lsp-toggle").toggle(name)`, `.enable(name)`, `.disable(name)`,
  `.is_on(name)`
