local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

local spec = {
  { "LazyVim/LazyVim", import = "lazyvim.plugins" },
  { import = "lazyvim.plugins.extras.lang.python" },
  { import = "lazyvim.plugins.extras.lang.clangd" },
  { import = "lazyvim.plugins.extras.lang.typescript" },
  { import = "lazyvim.plugins.extras.lang.rust" },
  { import = "lazyvim.plugins.extras.lang.json" },
  { import = "lazyvim.plugins.extras.lang.yaml" },
  { import = "lazyvim.plugins.extras.lang.toml" },
  { import = "lazyvim.plugins.extras.lang.docker" },
  { import = "lazyvim.plugins.extras.lang.markdown" },
  { import = "lazyvim.plugins.extras.lang.cmake" },
  { import = "lazyvim.plugins.extras.formatting.prettier" },
}
local function go_ok()
  local exe = vim.fn.exepath("go")
  if exe == "" then return false end
  local real = vim.uv.fs_realpath(exe) or exe
  local f = io.open(vim.fs.dirname(vim.fs.dirname(real)) .. "/VERSION", "r")
  local v = f and f:read("*l") or nil
  if f then f:close() end
  if not v or not v:match("^go%d") then v = vim.trim(vim.fn.system({ exe, "env", "GOVERSION" })) end
  local major, minor = v:match("^go(%d+)%.(%d+)")
  if not major then return true end -- unknown (e.g. a devel build): let Mason try
  return tonumber(major) > 1 or tonumber(minor) >= 21
end
if go_ok() then table.insert(spec, { import = "lazyvim.plugins.extras.lang.go" }) end
if vim.fn.executable("claude") == 1 then table.insert(spec, { import = "lazyvim.plugins.extras.ai.claudecode" }) end
table.insert(spec, { import = "plugins" })

require("lazy").setup({
  spec = spec,
  defaults = {
    lazy = false,
    version = false, -- always use the latest git commit
  },
  lockfile = vim.fn.stdpath("data") .. "/lazy-lock.json",
  install = { colorscheme = { "catppuccin", "habamax" } },
  checker = { enabled = true, notify = false }, -- check for plugin updates in the background
  performance = {
    cache = { enabled = vim.env.DOTFILES_HEADLESS_INSTALL ~= "1" },
    rtp = {
      disabled_plugins = { "gzip", "tarPlugin", "tohtml", "tutor", "zipPlugin" },
    },
  },
})
