local uname = vim.uv.os_uname()
local is_linux_arm64 = uname.sysname == "Linux" and (uname.machine == "aarch64" or uname.machine == "arm64")
local is_musl = vim.fn.filereadable("/etc/alpine-release") == 1
local function system_bin(name)
  local path = vim.fn.exepath(name)
  return path ~= "" and not path:find("/mason/", 1, true)
end
_G.DOTFILES = _G.DOTFILES or {}
return {
  { "LazyVim/LazyVim", opts = { colorscheme = "catppuccin" } },
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        python = { "ruff_fix", "ruff_format" },
        nginx = { "nginxfmt" },
      },
    },
  },
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      opts.servers = opts.servers or {}
      opts.servers.bashls = vim.tbl_deep_extend("force", {
        settings = {
          bashIde = {
            globPattern = "**/*@(.sh|.inc|.bash|.command|.env)",
            includeAllWorkspaceSymbols = true,
          },
        },
        root_dir = function(bufnr, on_dir)
          local root = vim.fs.root(bufnr, ".git")
          if not root then
            local cwd, file = vim.fn.getcwd(), vim.api.nvim_buf_get_name(bufnr)
            if cwd ~= vim.env.HOME and cwd ~= "/" and file:sub(1, #cwd + 1) == cwd .. "/" then root = cwd end
          end
          on_dir(root) -- nil: a single file on its own
        end,
      }, type(opts.servers.bashls) == "table" and opts.servers.bashls or {})
      if opts.servers.marksman ~= nil and opts.servers.marksman ~= false then
        local m = opts.servers.marksman == true and {} or opts.servers.marksman
        m.cmd_env = vim.tbl_extend("force", m.cmd_env or {}, { DOTNET_SYSTEM_GLOBALIZATION_INVARIANT = "1" })
        if is_musl then
          m.mason = false
          m.enabled = system_bin("marksman")
        end
        opts.servers.marksman = m
      end
      local clangd = opts.servers.clangd
      if clangd ~= nil and clangd ~= false then
        clangd = clangd == true and {} or clangd
        if system_bin("clangd") then
          clangd.mason = false
        elseif is_linux_arm64 or is_musl then
          clangd.enabled = false -- no clangd available on this machine
        end
        opts.servers.clangd = clangd
      end
      if is_musl then
        local lua_ls = opts.servers.lua_ls
        lua_ls = (lua_ls == true or lua_ls == nil) and {} or lua_ls
        lua_ls.mason = false
        lua_ls.enabled = system_bin("lua-language-server")
        opts.servers.lua_ls = lua_ls
      end
    end,
  },
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      opts.PATH = "append"
      opts.ensure_installed = opts.ensure_installed or {}
      opts.ensure_installed = vim.tbl_filter(function(name) return name ~= "codelldb" end, opts.ensure_installed)
      vim.list_extend(opts.ensure_installed, { "typescript-language-server" })
      table.insert(opts.ensure_installed, "nginx-config-formatter")
      if not is_musl then table.insert(opts.ensure_installed, "rust-analyzer") end
      _G.DOTFILES.mason_tools = vim.deepcopy(opts.ensure_installed)
      if vim.env.DOTFILES_HEADLESS_INSTALL == "1" then
        opts.ensure_installed = {}
        opts.max_concurrent_installers = tonumber(vim.env.DOTFILES_MASON_JOBS) or 16
      end
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter",
    opts = function(_, opts)
      opts.ensure_installed = opts.ensure_installed or {}
      vim.list_extend(opts.ensure_installed, { "gitcommit", "nginx" })
      _G.DOTFILES.ts_langs = vim.deepcopy(opts.ensure_installed)
      if vim.env.DOTFILES_HEADLESS_INSTALL == "1" then opts.ensure_installed = {} end
    end,
  },
  {
    "saghen/blink.cmp",
    optional = true,
    opts = function(_, opts)
      opts.sources = opts.sources or {}
      opts.sources.providers = opts.sources.providers or {}
      local p = opts.sources.providers.snippets or {}
      opts.sources.providers.snippets = p
      local prev = p.transform_items
      p.transform_items = function(ctx, items)
        items = prev and prev(ctx, items) or items
        local before = ctx.line:sub(1, ctx.cursor[2])
        local hash = before:match("^%s*()#%s*pragma%s+omp%f[^%w_]")
        if not hash then return items end
        local keep = {}
        for _, item in ipairs(items) do
          if (item.label or ""):match("^omp_") then -- other snippets (switch, for, ...) make no sense here
            local edit = item.textEdit
            if edit and edit.range and (edit.newText or ""):match("^#pragma omp") then
              edit.range.start.character = hash - 1
            end
            keep[#keep + 1] = item
          end
        end
        return keep
      end
    end,
  },
}
