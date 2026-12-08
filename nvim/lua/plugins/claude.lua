if vim.fn.executable("claude") == 0 then return {} end

local headless = vim.tbl_contains(vim.v.argv, "--headless")

return {
  "coder/claudecode.nvim",
  lazy = headless,
  opts = function(_, opts)
    opts.auto_start = not headless
    if vim.env.TMUX then
      opts.terminal = vim.tbl_deep_extend("force", opts.terminal or {}, {
        provider = "external",
        provider_opts = {
          external_terminal_cmd = function(cmd, env)
            local maj, min = vim.fn.system({ "tmux", "-V" }):match("(%d+)%.(%d+)")
            local new = not maj or tonumber(maj) > 3 or (tonumber(maj) == 3 and tonumber(min) >= 1)
            env = vim.tbl_extend("force", { PATH = vim.env.PATH }, env or {})
            local prefix = { "env" }
            for k, v in pairs(env) do table.insert(prefix, vim.fn.shellescape(k .. "=" .. tostring(v))) end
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
