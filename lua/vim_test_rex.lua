local M = {}

local config = {
  split = 'right',
  ratio = 50,
}

local block_id = nil

local function err(msg)
  vim.api.nvim_echo({ { 'vim-test-rex: ' .. msg, 'ErrorMsg' } }, true, {})
end

local function rex(args)
  local cmd = vim.list_extend({ 'rex', '-s', vim.env.REX_BLOCK }, args)
  local result = vim.system(cmd, { text = true }):wait()
  local output = (result.stdout or '') .. (result.stderr or '')
  return output, result.code
end

local function split()
  local output, code = rex({
    'split',
    '-b', vim.env.REX_BLOCK,
    '--split=' .. config.split,
    '--ratio', tostring(config.ratio),
    '--focus=false',
    '-c', vim.fn.getcwd(),
    '--json',
  })

  if code ~= 0 then
    err('failed to split pane\n' .. output)
    return false
  end

  local ok, decoded = pcall(vim.json.decode, output)
  local id = ok and type(decoded) == 'table' and type(decoded.block_ids) == 'table' and decoded.block_ids[1]
  if not id or id == '' then
    err('unexpected split output\n' .. output)
    return false
  end

  block_id = id
  return true
end

function M.run(cmd)
  if not vim.env.REX_BLOCK or vim.env.REX_BLOCK == '' then
    err('REX_BLOCK is not set')
    return
  end

  -- A trailing newline submits the line, so one send replaces send + send-key.
  local prefix = vim.g['test#preserve_screen'] == 0 and 'clear\n' or ''
  local input = prefix .. cmd .. '\n'

  -- Send straight to the known pane; split a new one only if that fails (pane closed).
  if block_id then
    local _, code = rex({ 'send', '-b', block_id, input })
    if code == 0 then
      return
    end
  end

  if split() then
    rex({ 'send', '-b', block_id, input })
  end
end

function M.close()
  if block_id then
    rex({ 'block', 'close', block_id })
    block_id = nil
  end
end

function M.setup(opts)
  config = vim.tbl_extend('force', config, opts or {})

  vim.cmd([[
    function! RexStrategy(cmd) abort
      call v:lua.require('vim_test_rex').run(a:cmd)
    endfunction
    let g:test#custom_strategies = get(g:, 'test#custom_strategies', {})
    let g:test#custom_strategies.rex = function('RexStrategy')
  ]])

  vim.api.nvim_create_user_command('RexCloseRunner', function()
    M.close()
  end, {})
end

return M
