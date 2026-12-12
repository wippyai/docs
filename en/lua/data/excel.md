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

Pass a readable file object to `excel.open`. The workbook loader reads the XLSX input into memory. Limit the input size before opening large workbooks. A path or binary string raises an argument error. A reader containing malformed data can return `nil, err`. The caller remains responsible for closing the file.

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

The returned sheet index starts at zero. The Lua array from `get_sheet_list()` starts at one. Use `sheets[index + 1]` to look up the name. Calling `new_sheet` again with the same name returns the existing index, even if only the case differs. Check for collisions before writing to a sheet that must be new.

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

Set one cell using an A1 reference. Capture the single returned error. Success returns `nil`.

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

Cells are strings. Parse `"TRUE"` and `"FALSE"` explicitly because both strings are truthy in Lua. A blank between populated cells can appear as `""`. Trailing blank cells can be omitted, so check each required position.

### Stream Rows

`wb:rows(sheet)` opens a streaming cursor over one sheet. Process and release each batch before requesting another to avoid building a Lua table for the entire sheet. The batch size limits row count. Memory also depends on row width, the open workbook and data your code retains.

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

Cell values use the same string representation as `get_rows`. Empty rows appear as empty tables. A cursor can preserve explicitly represented trailing blank rows that `get_rows` trims.

Pass a finite positive integer. On an active cursor, fractions, nonpositive numbers and strings return `nil` and an error of kind `errors.INVALID` without advancing. Correct the count before reading again. Requests above 10,000 whole rows are capped at 10,000. Keep reading until `nil, nil` even when a batch is shorter than requested.

After end of sheet or a terminal read failure, further reads repeat that outcome until you close the cursor. Reading an explicitly closed cursor returns an error. `cursor:close()` returns a single error value or `nil` on success.

## File Operations

### Write to File

Pass a writable file. Keep the destination private until both writing and file close succeed. A failed write may leave partial data. This example assumes a single writer to the staging path.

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

local file, err = vol:open("/reports/monthly-stage.xlsx", "w")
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
| Invalid count on an active cursor or read after explicit close | `errors.INVALID` | no |
| Non-userdata destination (`write_to`) | raised as an argument error | no |
| Userdata without a writer (`write_to`) | `errors.INTERNAL` | no |
| Not a reader (`open`) | raised as an argument error | no |
| Invalid Excel file | `errors.INTERNAL` | no |
| Non-existent sheet | `errors.INTERNAL` (`errors.INVALID` from `rows`) | no |
| Invalid cell reference | `errors.INTERNAL` | no |
| Write failed | `errors.INTERNAL` | no |

See [Error Handling](lua/core/errors.md) for working with errors.

## See Also

- [Filesystem](lua/storage/filesystem.md) - File operations for reading/writing Excel files
