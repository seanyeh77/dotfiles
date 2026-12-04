-- Claude Code IDE integration, on top of LazyVim's ai.claudecode extra (enabled in
-- config/lazy.lua when `claude` is installed).
--
-- nvim runs a small server that Claude Code connects to. Claude then knows which file is open
-- and what is selected, can read nvim's diagnostics, and shows its edits as diffs in nvim.
--   Space a c   open Claude (inside tmux: in a new tmux pane on the right)
--   Space a s   send the selection (visual mode) to Claude
--   Space a b   add the current file to Claude's context
--   Space a a / Space a d   accept / reject a diff Claude proposed
-- A Claude started elsewhere (e.g. tmux prefix + A, which runs `claude --ide`) connects too;
-- in an already running Claude, type /ide and pick Neovim.
if vim.fn.executable("claude") == 0 then
  return {}
end

-- Headless runs (install.sh, CI) start no server
local headless = vim.tbl_contains(vim.v.argv, "--headless")

return {
  "coder/claudecode.nvim",
  -- Load at startup, not on the first Space a key: the server must be running before Claude
  -- connects (/ide or claude --ide), otherwise Claude finds no Neovim
  lazy = headless,
  opts = function(_, opts)
    opts.auto_start = not headless
    if vim.env.TMUX then
      -- Open Claude in a tmux pane next to nvim instead of a terminal inside nvim. tmux starts
      -- the pane, so pass the connection variables (port etc.) to it explicitly.
      opts.terminal = vim.tbl_deep_extend("force", opts.terminal or {}, {
        provider = "external",
        provider_opts = {
          -- - The pane gets nvim's PATH: tmux starts it with the tmux server's environment, and a
          --   server started before `claude` was installed has no ~/.local/bin in PATH.
          -- - If Claude exits with an error, the pane stays open showing it instead of vanishing.
          -- - Works with old tmux too (split-window -e needs 3.0, -l 40% needs 3.1, -p is gone in
          --   3.4): the variables go in front of the command with env(1), and the size flag
          --   depends on the version.
          -- - tmux runs here and now, so a failure (a pane too small to split) is shown instead of
          --   nothing happening; the plugin then only gets a no-op command to start.
          external_terminal_cmd = function(cmd, env)
            local maj, min = vim.fn.system({ "tmux", "-V" }):match("(%d+)%.(%d+)")
            local new = not maj or tonumber(maj) > 3 or (tonumber(maj) == 3 and tonumber(min) >= 1)
            env = vim.tbl_extend("force", { PATH = vim.env.PATH }, env or {})
            local prefix = { "env" }
            for k, v in pairs(env) do
              table.insert(prefix, vim.fn.shellescape(k .. "=" .. tostring(v)))
            end
            local run = table.concat(prefix, " ") .. " " .. cmd
              .. ' || { s=$?; echo; echo "Claude exited with status $s (press Enter to close)"; read -r _; }'
            local args = { "tmux", "split-window", "-h", new and "-l" or "-p", new and "40%" or "40",
              "-c", vim.fn.getcwd(), run }
            local out = vim.fn.system(args)
            if vim.v.shell_error ~= 0 then
              vim.notify("Could not open Claude in a tmux pane: " .. vim.trim(out), vim.log.levels.ERROR)
            end
            return { "true" }
          end,
        },
      })
    end
  end,
}
