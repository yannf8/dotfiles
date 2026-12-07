-- "Hard mode" for cplings: inside ~/cplings there is no LSP, no autocompletion and
-- no inline diagnostics, so you learn from the compiler output instead.
-- Syntax highlighting (treesitter) stays on.
--
-- Escape hatch: start nvim with `CPLINGS_LSP=1 nvim ...` to get everything back.

if vim.env.CPLINGS_LSP == '1' then return end

local cplings_root = vim.fs.normalize '~/cplings'

local function in_cplings(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == '' then name = vim.fn.getcwd() end
  name = vim.fs.normalize(name)
  return name == cplings_root or vim.startswith(name, cplings_root .. '/')
end

local group = vim.api.nvim_create_augroup('cplings-hard-mode', { clear = true })

-- Detach any language server (clangd) that tries to attach to a cplings buffer.
vim.api.nvim_create_autocmd('LspAttach', {
  group = group,
  callback = function(ev)
    if not in_cplings(ev.buf) then return end
    vim.schedule(function()
      if vim.api.nvim_buf_is_valid(ev.buf) then vim.lsp.buf_detach_client(ev.buf, ev.data.client_id) end
      -- Shut the server down entirely once no buffers use it anymore.
      local client = vim.lsp.get_client_by_id(ev.data.client_id)
      if client and vim.tbl_isempty(client.attached_buffers) then client:stop() end
    end)
  end,
})

-- Turn off blink.cmp completion and diagnostics for cplings buffers.
vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufNewFile', 'BufEnter' }, {
  group = group,
  callback = function(ev)
    if not in_cplings(ev.buf) then return end
    vim.b[ev.buf].completion = false -- blink.cmp's default `enabled` checks this
    vim.diagnostic.enable(false, { bufnr = ev.buf })
  end,
})
