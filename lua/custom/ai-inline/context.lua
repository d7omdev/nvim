local M = {}

local CONTEXT_LINES = 40
local MAX_NODE_LINES = 200
local NODE_KINDS = {
  "function",
  "method",
  "class",
  "struct",
  "impl",
  "interface",
  "trait",
  "enum",
  "module",
  "declaration",
  "definition",
}
local ROOT_MARKERS = {
  "package.json",
  "tsconfig.json",
  "composer.json",
  "artisan",
  "Cargo.toml",
  "go.mod",
  "pyproject.toml",
  "project.godot",
  "CMakeLists.txt",
  ".git",
}
local SEVERITY = { "ERROR", "WARN", "INFO", "HINT" }

---0-based inclusive line range of the visual selection (or last one); leaves visual mode.
function M.visual_range()
  local s, e
  if vim.fn.mode():match("^[vV\22]") then
    s, e = vim.fn.line("v"), vim.fn.line(".")
    vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  else
    s, e = vim.fn.line("'<"), vim.fn.line("'>")
  end
  if s > e then
    s, e = e, s
  end
  return math.max(s - 1, 0), math.max(e - 1, 0)
end

local function is_block(node)
  local t = node:type()
  for _, k in ipairs(NODE_KINDS) do
    if t:find(k, 1, true) then
      return true
    end
  end
end

---Enclosing multi-line function/class-like treesitter node containing [s,e], as 0-based inclusive lines.
function M.enclosing_node(buf, s, e)
  local ok, parser = pcall(vim.treesitter.get_parser, buf, nil, { error = false })
  if not ok or not parser then
    return nil
  end
  pcall(parser.parse, parser, true)
  local first = vim.api.nvim_buf_get_lines(buf, s, s + 1, false)[1] or ""
  local okn, node = pcall(vim.treesitter.get_node, { bufnr = buf, pos = { s, #(first:match("^%s*")) } })
  node = okn and node or nil
  while node do
    local ns, _, ne, nec = node:range()
    if nec == 0 and ne > ns then
      ne = ne - 1
    end
    if ne > ns and ns <= s and ne >= e and is_block(node) then
      return ns, ne
    end
    node = node:parent()
  end
end

function M.indent_of(line)
  return (line or ""):match("^%s*")
end

function M.common_indent(lines)
  local min
  for _, l in ipairs(lines) do
    if l:find("%S") then
      local ws = M.indent_of(l)
      if not min or #ws < #min then
        min = ws
      end
    end
  end
  return min or ""
end

function M.reindent(lines, base)
  local cur = M.common_indent(lines)
  if cur == base then
    return lines
  end
  return vim.tbl_map(function(l)
    return l:find("%S") and (base .. l:sub(#cur + 1)) or ""
  end, lines)
end

---Indent for code generated below `row`: deeper of the cursor line and the next non-blank line.
function M.insert_indent(buf, row)
  local cur = M.indent_of(vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1])
  for _, l in ipairs(vim.api.nvim_buf_get_lines(buf, row + 1, row + 20, false)) do
    if l:find("%S") then
      local nxt = M.indent_of(l)
      return #nxt > #cur and nxt or cur
    end
  end
  return cur
end

local function project_hints(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  local root = vim.fs.root(name ~= "" and name or vim.fn.getcwd(), ROOT_MARKERS)
  if not root then
    return nil
  end
  local found = vim.tbl_filter(function(m)
    return vim.uv.fs_stat(root .. "/" .. m) ~= nil
  end, ROOT_MARKERS)
  return string.format("%s (markers: %s)", vim.fn.fnamemodify(root, ":~"), table.concat(found, ", "))
end

local function numbered(buf, from, to, s, e)
  local out = {}
  for i, l in ipairs(vim.api.nvim_buf_get_lines(buf, from, to + 1, false)) do
    local n = from + i - 1
    table.insert(out, string.format("%s%4d| %s", (n >= s and n <= e) and ">" or " ", n + 1, l))
  end
  return table.concat(out, "\n")
end

local function diagnostics(buf, s, e)
  local out = {}
  for _, d in ipairs(vim.diagnostic.get(buf)) do
    if d.lnum <= e and (d.end_lnum or d.lnum) >= s then
      table.insert(
        out,
        string.format(
          "- line %d [%s] %s%s",
          d.lnum + 1,
          SEVERITY[d.severity] or "?",
          d.message,
          d.source and (" (" .. d.source .. ")") or ""
        )
      )
    end
  end
  return out
end

---@param sess {buf: integer, kind: string, original: string[], turns: {prompt: string, result: string[]}[]}
function M.build(sess, s, e, instruction)
  local buf = sess.buf
  local ft = vim.bo[buf].filetype
  local name = vim.api.nvim_buf_get_name(buf)
  local count = vim.api.nvim_buf_line_count(buf)
  local from, to = math.max(0, s - CONTEXT_LINES), math.min(count - 1, e + CONTEXT_LINES)
  local ns, ne = M.enclosing_node(buf, s, e)
  if ns and ne - ns <= MAX_NODE_LINES then
    from, to = math.min(from, ns), math.max(to, ne)
  end

  local parts = {
    "You are an inline code assistant embedded in Neovim.",
    string.format(
      "File: %s (filetype: %s)",
      name ~= "" and vim.fn.fnamemodify(name, ":~:.") or "[No Name]",
      ft ~= "" and ft or "text"
    ),
  }
  local hints = project_hints(buf)
  if hints then
    table.insert(parts, "Project root: " .. hints)
  end
  local diags = diagnostics(buf, s, e)
  if #diags > 0 then
    table.insert(parts, "Diagnostics on the target lines:\n" .. table.concat(diags, "\n"))
  end
  table.insert(
    parts,
    string.format(
      "Surrounding code (lines %d-%d, target lines marked with '>', for reference only):\n```%s\n%s\n```",
      from + 1,
      to + 1,
      ft,
      numbered(buf, from, to, s, e)
    )
  )

  local target = table.concat(sess.original, "\n")
  if sess.kind == "insert" then
    table.insert(parts, string.format("Insert new code directly BELOW line %d:\n```%s\n%s\n```", e + 1, ft, target))
  else
    table.insert(parts, string.format("Target (lines %d-%d):\n```%s\n%s\n```", s + 1, e + 1, ft, target))
  end

  for i, t in ipairs(sess.turns) do
    table.insert(
      parts,
      string.format(
        "Attempt %d instruction: %s\nAttempt %d result:\n<<<CODE>>>\n%s\n<<<END_CODE>>>",
        i,
        t.prompt,
        i,
        table.concat(t.result, "\n")
      )
    )
  end
  table.insert(
    parts,
    (#sess.turns > 0 and "Follow-up instruction (revise the last attempt): " or "Instruction: ") .. instruction
  )

  if sess.kind == "explain" then
    table.insert(
      parts,
      "Explain the target code concisely in Markdown: what it does, notable pitfalls or bugs. Do not rewrite it."
    )
  else
    table.insert(
      parts,
      table.concat({
        "Output rules (strict):",
        sess.kind == "insert" and "- Output ONLY the new code to insert; do not repeat the existing line."
          or "- Output ONLY the complete replacement for the target lines; nothing outside them.",
        "- Wrap it exactly like this, with nothing before or after:",
        "<<<CODE>>>",
        "<code>",
        "<<<END_CODE>>>",
        "- No markdown fences, no line numbers, no explanations.",
        "- Keep the file's existing indentation style and conventions.",
      }, "\n")
    )
  end
  return table.concat(parts, "\n\n")
end

return M
