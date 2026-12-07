--!strict
-- Compiles every .luau file under src/ to catch syntax errors. Run: lune run tests/syntax
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local checked, failed = 0, 0
local function walk(dir: string)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			walk(path)
		elseif string.sub(name, -5) == ".luau" then
			checked += 1
			local ok, err = pcall(luau.compile, fs.readFile(path))
			if not ok then
				failed += 1
				print("SYNTAX ERROR " .. path .. "\n  " .. tostring(err))
			end
		end
	end
end
walk("src")
walk("tests")
walk("tools")
print(string.format("%d files compiled, %d failed", checked, failed))
if failed > 0 then
	error("syntax check failed")
end
