-- Run the real plugin through its edit handler without starting ttt or Ollama.
local lines, row, col, reads, prompt
local handlers = {}
package.loaded["ttt"] = {
  register = function() end,
  debounce = function(_, callback) return callback, function() end end,
}
package.loaded["ttt.events"] = { on = function(name, fn) handlers[name] = fn end }
package.loaded["ttt.decorations"] = {}
package.loaded["ttt.editor"] = {
  file_path = function() return "notes" end,
  cursor = function() return { line = row, col = col } end,
  selection = function() return { active = false } end,
  get_cursors = function() return { {} } end,
  current_line = function() return lines[row] end,
  line_count = function() return #lines end,
  -- Tests place the cursor after ASCII text. Non-ASCII data lives on adjacent lines.
  col_to_byte = function(_, position) return position end,
  get_line = function(index)
    reads = reads + 1
    return assert(lines[index])
  end,
}
package.loaded["ttt.json"] = {
  encode = function(body) return body.prompt end,
  decode = function() return { response = "" } end,
}
package.loaded["ttt.net"] = {
  post_async = function(_, options, callback)
    prompt = options.body
    callback({ status = 200, body = "{}" })
  end,
}
dofile("init.lua")

local function check(name, source, line, column, prefix, suffix, expected_reads)
  lines, row, col, reads, prompt = source, line, column, 0, nil
  handlers["editor.change"]("notes")
  local expected = "<|fim_prefix|>" .. prefix .. "<|fim_suffix|>" .. suffix .. "<|fim_middle|>"
  assert(prompt == expected, name .. ": unexpected fill-in-the-middle context")
  assert(reads == expected_reads, name .. ": read " .. reads .. " adjacent lines, expected " .. expected_reads)
end

check("blank lines", {"a", "", "bc", "", "d"}, 3, 2, "a\n\nb", "c\n\nd", 4)
local many = {}
for i = 1, 23 do many[i] = tostring(i) end
check("line limits", many, 15, 1, table.concat(many, "\n", 3, 14) .. "\n",
  table.concat(many, "\n", 15, 21), 18)

local left, right = string.rep("a", 2048), string.rep("b", 1024)
check("full current line", {"unused", left .. right, "unused"}, 2, 2049, left, right, 0)
check("oversized current line", {"unused", "!" .. left .. right .. "!", "unused"}, 2, 2050, left, right, 0)
check("only newlines fit", {"a", left:sub(2) .. right:sub(2), "b"}, 2, 2048,
  "\n" .. left:sub(2), right:sub(2) .. "\n", 0)
check("cut through UTF-8", {"unused", "雪" .. left:sub(4), "X", right:sub(4) .. "雪", "unused"},
  3, 2, left:sub(4) .. "\nX", "\n" .. right:sub(4), 2)
check("whole UTF-8", {"雪" .. left:sub(6), "X", right:sub(5) .. "雪"},
  2, 2, "雪" .. left:sub(6) .. "\nX", "\n" .. right:sub(5) .. "雪", 2)
print("Context tests passed")
