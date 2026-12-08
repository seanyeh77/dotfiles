vim.keymap.set("n", "<leader>gc", function()
  if vim.wo.diff then
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)):match("^gitsigns://") then
        pcall(vim.api.nvim_win_close, win, true)
      end
    end
    vim.cmd("diffoff!")
    return
  end
  Snacks.picker.git_log_file({
    title = "Compare with commit",
    confirm = function(picker, item)
      picker:close()
      if item and item.commit then
        vim.schedule(function() require("gitsigns").diffthis(item.commit) end)
      end
    end,
  })
end, { desc = "Compare with a commit (toggle)" })

local function file(fmt) -- the buffer's file name in FMT, or nil (with a warning) when it has none
  local path = vim.fn.expand(fmt)
  if path ~= "" then return path end
  vim.notify("This buffer has no file", vim.log.levels.WARN)
end
local function copy_path(fmt, with_line)
  return function()
    local path = file(fmt)
    if not path then return end
    if with_line then path = path .. ":" .. vim.fn.line(".") end
    vim.fn.setreg("+", path)
    vim.notify("Copied " .. path)
  end
end
vim.keymap.set("n", "<leader>fy", copy_path("%:p"), { desc = "Copy file path" })
vim.keymap.set("n", "<leader>fY", copy_path("%:."), { desc = "Copy relative file path" })
vim.keymap.set("n", "<leader>fl", copy_path("%:p", true), { desc = "Copy file path:line" })

vim.keymap.set("n", "<leader>fo", function()
  local path = file("%:p")
  if not path then return end
  if vim.env.SSH_CONNECTION then
    vim.notify("Over SSH: run `tsz " .. vim.fn.expand("%:.") .. "` in the shell to download it", vim.log.levels.WARN)
    return
  end
  local _, err = vim.ui.open(path)
  if err then vim.notify(err, vim.log.levels.ERROR) end
end, { desc = "Open file in system app" })

local function type_hierarchy(kind)
  return function()
    if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/prepareTypeHierarchy" }) == 0 then
      vim.notify("This file's language server cannot show class inheritance", vim.log.levels.WARN)
      return
    end
    vim.lsp.buf.typehierarchy(kind)
  end
end
vim.keymap.set("n", "<leader>ci", type_hierarchy("supertypes"), { desc = "Parent classes" })
vim.keymap.set("n", "<leader>cI", type_hierarchy("subtypes"), { desc = "Child classes" })
