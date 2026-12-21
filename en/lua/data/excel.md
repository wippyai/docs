---
title: "Excel Spreadsheets"
description: "Read and write Microsoft Excel files (.xlsx). Create workbooks, manage sheets, read cell values, and export reports."
---

# Excel Spreadsheets
<secondary-label ref="function"/>
<secondary-label ref="process"/>
<secondary-label ref="io"/>
<secondary-label ref="external"/>

Read and write Microsoft Excel files (.xlsx). Create workbooks, manage sheets, read cell values, and export reports.

## Loading

```lua
local excel = require("excel")
```

## Creating Workbooks

### New Workbook

Creates an in-memory workbook with one sheet named `Sheet1`. Use `bytes()` or `write_to()` to export it before closing.

```lua
local wb, err = excel.new()
if err then return nil, err end

local err = wb:set_cell_value("Sheet1", "A1", "Title")
if err then wb:close() return nil, err end
local data, err = wb:bytes()
wb:close()
if err then return nil, err end
return data
```

**Returns:** `Workbook, error`

### Open Workbook

Opens a workbook from a reader such as an open file. The whole input is read into memory, so the file can be closed right after opening. A path or a byte string raises an argument error.

```lua
local fs = require("fs")

local vol, err = fs.get("app:data")
if err then
    return nil, err
end

local file, err = vol:open("/reports/sales.xlsx", "r")
if err then
    return nil, err
end

local wb, err = excel.open(file)
local _, close_err = file:close()
if err then return nil, err end
if close_err then wb:close() return nil, close_err end

local rows, err = wb:get_rows("Sheet1")
wb:close()
if err then return nil, err end
return rows
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `reader` | File | Must implement io.Reader (e.g., fs.File) |

**Returns:** `Workbook, error`

## Sheet Operations

### Create Sheet

Creates a sheet and returns its zero-based index. An existing name, compared without case, returns the index of that sheet.

```lua
local wb, err = excel.new()
if err then return nil, err end

local index, err = wb:new_sheet("Summary")
if err then wb:close() return nil, err end
local sheets, err = wb:get_sheet_list()
wb:close()
if err then return nil, err end

-- Sheet1 is first, so Summary has index 1 and occupies sheets[2].
assert(sheets[index + 1] == "Summary")
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `name` | string | Sheet name |

**Returns:** `integer, error`

### List Sheets

Returns list of all sheet names in workbook.

```lua
local wb, err = excel.new()
if err then return nil, err end

for _, name in ipairs({"Sales", "Expenses", "Summary"}) do
    local _, err = wb:new_sheet(name)
    if err then wb:close() return nil, err end
end
local sheets, err = wb:get_sheet_list()
wb:close()
if err then return nil, err end
return sheets  -- {"Sheet1", "Sales", "Expenses", "Summary"}
```

**Returns:** `string[], error`

## Cell Operations

### Set Cell Value

Sets one cell. The only return value is an error, or `nil` on success.

```lua
local wb, err = excel.new()
if err then return nil, err end

local _, err = wb:new_sheet("Data")
if err then wb:close() return nil, err end
for _, cell in ipairs({
    {"A1", "Product"}, {"B1", "Price"}, {"C1", "In Stock"},
    {"A2", "Widget"}, {"B2", 29.99}, {"C2", false},
    {"AA1", "Extended Column"}
}) do
    local write_err = wb:set_cell_value("Data", cell[1], cell[2])
    if write_err then wb:close() return nil, write_err end
end
local data, err = wb:bytes()
wb:close()
if err then return nil, err end
return data
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `sheet` | string | Sheet name |
| `cell` | string | Cell reference ("A1", "B2", "AA100") |
| `value` | any | string, integer, number, or boolean |

**Returns:** `error`

### Get All Rows

Gets all rows from a sheet as 2D array.

```lua
local wb, err = excel.new()
if err then return nil, err end

local _, err = wb:new_sheet("Report")
if err then wb:close() return nil, err end
for _, cell in ipairs({
    {"A1", "Name"}, {"B1", "Score"},
    {"A2", "Alice"}, {"B2", 95}
}) do
    local write_err = wb:set_cell_value("Report", cell[1], cell[2])
    if write_err then wb:close() return nil, write_err end
end
local rows, err = wb:get_rows("Report")
wb:close()
if err then return nil, err end
return rows  -- {{"Name", "Score"}, {"Alice", "95"}}
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `sheet` | string | Sheet name |

**Returns:** `string[][], error`

All cell values are strings; booleans are `"TRUE"` and `"FALSE"`. An empty cell before a filled one is `""`; trailing empty cells are left out.

### Stream Rows

`wb:rows(sheet)` opens a streaming cursor over one sheet. It reads the rows in batches instead of collecting them all in one table as `get_rows` does.

```lua
-- The caller owns the open workbook.
local cursor, err = wb:rows("Report")
if err then
    return nil, err
end

while true do
    local batch, err = cursor:read(500)
    if err then
        cursor:close()
        return nil, err
    end
    if not batch then
        break                       -- end of sheet
    end
    for _, row in ipairs(batch) do
        print(table.concat(row, ", "))
    end
end
local close_err = cursor:close()
if close_err then return nil, close_err end
```

| Method | Description |
|--------|-------------|
| `cursor:read(n?)` | Read the next batch of up to `n` rows (default 1, max 10000). Returns `string[][], error`; `nil, nil` at end of sheet |
| `cursor:close()` | Release the cursor (idempotent; active cursors also close with the workbook) |

Cell values format identically to `get_rows`. Empty rows come back as empty tables, and trailing empty rows are preserved rather than trimmed.

A count that is not a positive integer returns `errors.INVALID` without advancing. After the end of the sheet or a read error, further reads repeat that result. Reading a closed cursor returns an error.

## File Operations

### Write to File

Writes the workbook to an open file. A failed write can leave a partial file.

```lua
local fs = require("fs")
local vol, err = fs.get("app:output")
if err then return nil, err end

local wb, err = excel.new()
if err then return nil, err end

local _, err = wb:new_sheet("Monthly Report")
if err then wb:close() return nil, err end
for _, cell in ipairs({
    {"A1", "Month"}, {"B1", "Revenue"},
    {"A2", "January"}, {"B2", 45000}
}) do
    local write_err = wb:set_cell_value("Monthly Report", cell[1], cell[2])
    if write_err then wb:close() return nil, write_err end
end

local file, err = vol:open("/reports/monthly.xlsx", "w")
if err then wb:close() return nil, err end

local write_err = wb:write_to(file)
local _, close_err = file:close()
wb:close()
if write_err then return nil, write_err end
if close_err then return nil, close_err end
return true
```

| Parameter | Type | Description |
|-----------|------|-------------|
| `writer` | File | Must implement io.Writer (e.g., fs.File) |

**Returns:** `error`

### Serialize to a String

Renders the workbook into an `xlsx` byte string, without a filesystem or a writer. Use it to hand a workbook to an HTTP response, an object store or a queue message.

```lua
local wb, err = excel.new()
if err then return nil, err end

local err = wb:set_cell_value("Sheet1", "A1", 45000)
if err then wb:close() return nil, err end
local data, err = wb:bytes()
wb:close()
if err then return nil, err end
return data
```

**Returns:** `string, error`

The whole workbook is materialized in memory. `write_to` builds the same in-memory buffer and then copies it to the writer, so it saves the Lua string but does not stream a large workbook.

Calling `bytes()` on a closed workbook returns an `errors.INTERNAL` error.

### Close Workbook

Closes workbook and releases resources.

```lua
local wb, err = excel.new()
if err then return nil, err end

local close_err = wb:close()
if close_err then return nil, close_err end
-- Safe to call multiple times
return wb:close()
```

**Returns:** `error`

## Errors

| Condition | Kind | Retryable |
|-----------|------|-----------|
| No context | `errors.INTERNAL` | no |
| Invalid workbook | `errors.INVALID` | no |
| Workbook closed | `errors.INTERNAL` (`errors.INVALID` from `rows`) | no |
| Invalid batch size, or read from a closed cursor | `errors.INVALID` | no |
| `write_to` target is not a userdata | raised as an argument error | no |
| `write_to` target is not writable | `errors.INTERNAL` | no |
| Not a reader (`open`) | raised as an argument error | no |
| Invalid Excel file | `errors.INTERNAL` | no |
| Non-existent sheet | `errors.INTERNAL` (`errors.INVALID` from `rows`) | no |
| Invalid cell reference | `errors.INTERNAL` | no |
| Write failed | `errors.INTERNAL` | no |

See [Error Handling](lua/core/errors.md) for working with errors.

## See Also

- [Filesystem](lua/storage/filesystem.md) - File operations for reading/writing Excel files
