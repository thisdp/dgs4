-- The old version allows setting the sort column before adding columns (the wiki DgsGridListSetSortColumn example).
-- The written column index should read back, sorting by that column after adding columns/rows, and it must not error just because there were no columns at the time.
local grid = dgsCreateGridList(100, 100, 300, 200, false)
local sortfnc = [[
	local arg = {...}
	local a = arg[1]
	local b = arg[2]
	local column = dgsElementData[self].sortColumn
	local texta, textb = a[column][1], b[column][1]
	return texta < textb
]]

dgsGridListSetSortFunction(grid, sortfnc)
dgsGridListSetSortColumn(grid, 2)
note("get before columns", dgsGridListGetSortColumn(grid))

dgsGridListAddColumn(grid, "name", 0.5)
dgsGridListAddColumn(grid, "score", 0.5)
for _, row in ipairs({ { "b", "2" }, { "c", "3" }, { "a", "1" } }) do
	local r = dgsGridListAddRow(grid)
	dgsGridListSetItemText(grid, r, 1, row[1])
	dgsGridListSetItemText(grid, r, 2, row[2])
end

dgsGridListSetAutoSortEnabled(grid, false)
note("sort", dgsGridListSort(grid))
note("after sort", dgsGridListGetSortColumn(grid),
	dgsGridListGetItemText(grid, 1, 2), dgsGridListGetItemText(grid, 2, 2), dgsGridListGetItemText(grid, 3, 2))
note("errors", tostring(Sim.errors or 0))
