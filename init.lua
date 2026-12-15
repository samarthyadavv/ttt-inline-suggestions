local ttt = require("ttt")
local decorations = require("ttt.decorations")
local editor = require("ttt.editor")
local events = require("ttt.events")
local json = require("ttt.json")
local net = require("ttt.net")

local function request_completion(prefix, suffix, callback)
  local body = {
    model = "qwen2.5-coder:1.5b-base",
    prompt = "<|fim_prefix|>" .. prefix .. "<|fim_suffix|>" .. suffix .. "<|fim_middle|>",
    raw = true,
    stream = false,
    options = {
      num_predict = 64,
      temperature = 0,
      stop = { "\n", "\r", "<|endoftext|>", "<|fim_pad|>" },
    },
  }

  net.post_async("http://127.0.0.1:11434/api/generate", {
    headers = { ["Content-Type"] = "application/json" },
    body = json.encode(body),
  }, function(response)
    local decoded = response.status == 200 and json.decode(response.body)
    if type(decoded) ~= "table" or type(decoded.response) ~= "string" then
      callback(nil, "Ollama request failed. Check that Ollama is running and qwen2.5-coder:1.5b-base is installed.")
      return
    end
    callback(decoded.response)
  end)
end

local PREFIX_BYTES, SUFFIX_BYTES = 2048, 1024

local function is_continuation(byte)
  return byte and byte >= 128 and byte < 192
end

local function get_context(anchor)
  local offset = editor.col_to_byte(anchor.text, anchor.col)
  local prefix = anchor.text:sub(math.max(1, offset - PREFIX_BYTES), offset - 1)
  -- Keep one lookahead byte to detect a partial UTF-8 character at the end.
  local suffix = anchor.text:sub(offset, offset + SUFFIX_BYTES)

  -- Walk outwards, counting each newline before reading another line.
  for index = anchor.line - 1, math.max(1, anchor.line - 12), -1 do
    local room = PREFIX_BYTES - #prefix
    if room <= 0 then break end
    prefix = "\n" .. prefix
    if room == 1 then break end
    prefix = editor.get_line(index):sub(1 - room) .. prefix
  end
  for index = anchor.line + 1, math.min(editor.line_count(), anchor.line + 6) do
    local room = SUFFIX_BYTES - #suffix
    if room <= 0 then break end
    suffix = suffix .. "\n"
    if room == 1 then break end
    suffix = suffix .. editor.get_line(index):sub(1, room)
  end

  -- Byte limits may land inside the first or last UTF-8 code point.
  local first = 1
  while is_continuation(prefix:byte(first)) do
    first = first + 1
  end
  local last = math.min(#suffix, SUFFIX_BYTES)
  while last > 0 and is_continuation(suffix:byte(last + 1)) do
    last = last - 1
  end
  return prefix:sub(first), suffix:sub(1, last)
end

local function current_anchor()
  local path = editor.file_path()
  local cursor = editor.cursor()
  if not path or path == "" or not cursor or editor.selection().active or #editor.get_cursors() ~= 1 then
    return nil
  end
  return { path = path, line = cursor.line, col = cursor.col, text = editor.current_line() }
end

local function matches(anchor)
  local current = current_anchor()
  return current and current.path == anchor.path and current.line == anchor.line
    and current.col == anchor.col and current.text == anchor.text
end

local generation = 0
local ready
local preview
local in_flight = false
local accepting = false
local reported_error = false

local function invalidate()
  generation = generation + 1
  ready = nil
  if preview then
    decorations.clear(preview.anchor.path)
    preview = nil
  end
end

local function dispatch()
  if in_flight or not ready then
    return
  end
  local anchor = ready
  ready = nil
  if not matches(anchor) then
    return
  end
  local prefix, suffix = get_context(anchor)
  if not prefix:match("%S") then
    return
  end

  in_flight = true
  local requested_generation = generation
  request_completion(prefix, suffix, function(text, err)
    in_flight = false
    if err then
      if not reported_error then
        ttt.log("warn", err)
        reported_error = true
      end
    else
      reported_error = false
      if requested_generation == generation and matches(anchor) then
        text = text:match("^[^\r\n]*")
        if #text <= 512 and text:match("%S") and not text:find("%c") then
          decorations.set(anchor.path, { { line = anchor.line, col = anchor.col, ghost_text = text } })
          preview = { anchor = anchor, text = text }
        end
      end
    end
    dispatch()
  end)
end

local schedule, cancel = ttt.debounce(300, function(path)
  local anchor = current_anchor()
  if anchor and anchor.path == path then
    ready = anchor
    dispatch()
  end
end)

local function dismiss()
  cancel()
  invalidate()
end

ttt.register({})
events.on("editor.change", function(path)
  dismiss()
  if not accepting and path ~= "" then
    schedule(path)
  end
end)
events.on("tab.change", dismiss)
events.on("cursor.change", function()
  invalidate()
end)
events.on("key.press", function(event)
  if event.mod then
    return false
  end
  if event.key == "Esc" or event.key == "Escape" then
    local visible = preview ~= nil and matches(preview.anchor)
    dismiss()
    return visible
  end
  if event.key ~= "Tab" or not preview then
    return false
  end

  local suggestion = preview
  dismiss()
  local anchor = suggestion.anchor
  if not matches(anchor) then
    return false
  end
  accepting = true
  editor.begin_undo_group()
  editor.insert(anchor.line, anchor.col, suggestion.text)
  editor.set_cursor(anchor.line, anchor.col + editor.byte_to_col(suggestion.text, #suggestion.text + 1) - 1)
  editor.end_undo_group()
  accepting = false
  return true
end)
