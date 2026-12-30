-- Persistent stdio JSON-lines RPC client for `python -u -m learn.worker`.
-- Keeps Python, SQLite, Curriculum, and Kokoro TTS hot in memory for <5ms responses.
local M = {}

local _job_id = nil
local _job_root = nil
local _next_id = 1
local _pending = {}
local _buf_partial = ""
local _status_cb = nil
local _last_status = { message = "", busy = false }

local function fd()
  return require("frenchdeck")
end

--- Register a listener for live worker status updates (`{ message = ..., busy = ... }`).
---@param cb fun(ev: {message: string, busy: boolean})|nil
function M.set_status_listener(cb)
  _status_cb = cb
end

function M.last_status()
  return _last_status
end

local function handle_line(line)
  if not line or line == "" then
    return
  end
  local ok, msg = pcall(vim.json.decode, line)
  if not ok or type(msg) ~= "table" then
    return
  end
  if msg.event == "status" then
    _last_status = { message = msg.message or "", busy = msg.busy == true }
    if _status_cb then
      pcall(_status_cb, _last_status)
    end
    return
  end
  if msg.id ~= nil then
    local cb = _pending[msg.id]
    _pending[msg.id] = nil
    if cb then
      cb(msg.ok == true, msg.result, msg.error)
    end
  end
end

--- Ensure the persistent background worker is running for `root`.
---@param root string
---@return boolean
function M.ensure(root)
  root = vim.fs.normalize(root)
  if _job_id and _job_root == root and vim.fn.jobwait({ _job_id }, 0)[1] == -1 then
    return true
  end
  M.stop()
  _job_root = root
  _buf_partial = ""
  _pending = {}

  local py = fd().find_python(root)
  local cmd = { py, "-u", "-m", "learn.worker" }
  _job_id = vim.fn.jobstart(cmd, {
    cwd = root,
    stdout_buffered = false,
    on_stdout = function(_, data)
      if not data then
        return
      end
      for i, chunk in ipairs(data) do
        chunk = chunk:gsub("\r$", "")
        if i == 1 then
          _buf_partial = _buf_partial .. chunk
        else
          local complete = _buf_partial
          _buf_partial = chunk
          vim.schedule(function()
            handle_line(complete)
          end)
        end
      end
    end,
    on_exit = function()
      local old = _pending
      _pending = {}
      _job_id = nil
      vim.schedule(function()
        for _, cb in pairs(old) do
          cb(false, nil, "frenchdeck worker exited")
        end
      end)
    end,
  })

  if not _job_id or _job_id <= 0 then
    _job_id = nil
    return false
  end
  return true
end

--- Send an async RPC request to the persistent hot worker.
---@param root string
---@param method string
---@param params table|nil
---@param cb fun(ok: boolean, result: table|nil, err: string|nil)|nil
function M.call(root, method, params, cb)
  if not M.ensure(root) then
    if cb then
      cb(false, nil, "Failed to start frenchdeck worker")
    end
    return
  end
  local id = _next_id
  _next_id = _next_id + 1
  if cb then
    _pending[id] = cb
  end
  local payload = vim.json.encode({ id = id, method = method, params = params or vim.empty_dict() })
  vim.fn.chansend(_job_id, payload .. "\n")
end

--- Synchronous convenience wrapper (only for fast <10ms RPCs like opening a unit picker).
---@param root string
---@param method string
---@param params table|nil
---@param timeout_ms integer|nil
---@return boolean ok, table|nil result, string|nil err
function M.call_sync(root, method, params, timeout_ms)
  local done, r_ok, r_res, r_err = false, false, nil, "timeout"
  M.call(root, method, params, function(ok, res, err)
    r_ok, r_res, r_err = ok, res, err
    done = true
  end)
  vim.wait(timeout_ms or 4000, function()
    return done
  end, 10)
  return r_ok, r_res, r_err
end

function M.stop()
  if _job_id and _job_id > 0 then
    pcall(vim.fn.chansend, _job_id, '{"id":0,"method":"shutdown"}\n')
    pcall(vim.fn.jobstop, _job_id)
  end
  _job_id = nil
  _job_root = nil
  _pending = {}
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("FrenchDeckWorkerCleanup", { clear = true }),
  callback = function()
    M.stop()
  end,
})

return M
