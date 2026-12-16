-- C:\GOST\gost-clean.lua

-- 1. Удаляем все горизонтальные разделители (---, ***, ___)
function HorizontalRule()
  return {}
end

-- 1b. Инлайновый код (`...` внутри абзаца) печатаем обычным текстом:
-- без стилевого VerbatimChar, чтобы имена-идентификаторы в теле отчёта
-- не выделялись моноширинным. Блоки кода (```-ограждение, CodeBlock)
-- не затрагиваются и остаются листингом.
function Code(el)
  return pandoc.Str(el.text)
end

-- 2. Умный расчёт ширины столбцов таблиц для DOCX
function Table(tbl)
  local ncols = #tbl.colspecs
  if ncols <= 1 then
    return tbl
  end

  local max_word = {}
  local max_cell = {}
  for i = 1, ncols do
    max_word[i] = 4
    max_cell[i] = 4
  end

  local function scan_rows(rows)
    if not rows then return end
    for _, row in ipairs(rows) do
      if #row.cells == ncols then
        for i, cell in ipairs(row.cells) do
          if cell.col_span == 1 then
            local text = pandoc.utils.stringify(cell.contents)
            local clen = utf8.len(text) or #text
            if clen > max_cell[i] then
              max_cell[i] = clen
            end
            for token in string.gmatch(text, "%S+") do
              local tlen = utf8.len(token) or #token
              if tlen > max_word[i] then
                max_word[i] = tlen
              end
            end
          end
        end
      end
    end
  end

  if tbl.head then
    scan_rows(tbl.head.rows)
  end
  if tbl.bodies then
    for _, body in ipairs(tbl.bodies) do
      scan_rows(body.head)
      scan_rows(body.body)
    end
  end

  local scores = {}
  local total = 0
  for i = 1, ncols do
    local s = math.max(max_word[i], math.min(max_cell[i], 26) * 0.5) + 5
    scores[i] = s
    total = total + s
  end

  if total <= 0 then
    return tbl
  end

  local min_w = math.min(0.095, 0.85 / ncols)
  local raw = {}
  local fixed_sum = 0
  local flex_sum = 0

  for i = 1, ncols do
    local w = scores[i] / total
    if w <= min_w then
      raw[i] = min_w
      fixed_sum = fixed_sum + min_w
    else
      raw[i] = w
      flex_sum = flex_sum + w
    end
  end

  local remain = 1.0 - fixed_sum
  for i = 1, ncols do
    local final_w = raw[i]
    if raw[i] > min_w and flex_sum > 0 then
      final_w = (raw[i] / flex_sum) * remain
    end
    tbl.colspecs[i] = {tbl.colspecs[i][1], final_w}
  end

  return tbl
end

-- 3. Альтернативный стиль: обычные лапки "..." вместо вложенных „...“
-- (стиль берётся из переменной окружения GOST_STYLE, ставит build_gost.ps1).
if (os.getenv("GOST_STYLE") == "alt") then
  function Str(el)
    local t = el.text
    if t:find("„") or t:find("“") or t:find("”") then
      t = t:gsub("„", '"'):gsub("“", '"'):gsub("”", '"')
      return pandoc.Str(t)
    end
    return nil
  end
end