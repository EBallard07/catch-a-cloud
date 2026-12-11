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
			local source = fs.readFile(path)
			local ok, err = pcall(luau.compile, source)
			if not ok then
				failed += 1
				print("SYNTAX ERROR " .. path .. "\n  " .. tostring(err))
			end
			-- A line that starts with "(" right after a call is read as one
			-- call: `f()` then `(Remotes.get(...))...` becomes `f()(Remotes...)`.
			-- It compiles, then fails at run time. Ending the line before with
			-- ";" keeps them apart. StyLua joins them, so check for the join.
			local line = 0
			for text in string.gmatch(source .. "\n", "([^\n]*)\n") do
				line += 1
				if string.find(text, "%)%(Remotes%.get%(") then
					failed += 1
					print(string.format("JOINED CALL %s:%d (end the line before with ';')", path, line))
				end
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
