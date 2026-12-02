local errors = require "std.errors";
local printing = require "std.con.printing";
local loop = require "std.loop";
local fs = require "std.os.fs";
local ffi = require "nat.ffi";

-- local stderr = _ENV.old_io.stderr;

local function start_lldebugger()
	local dbgenv = setmetatable({
		debug = setmetatable({ traceback = debug.old_traceback }, { __index = debug }),
		io = _ENV.old_io,
	}, { __index = _ENV });

	package.env = dbgenv;
	local has_dbg, dbg = pcall(require, "lldebugger");
	package.env = _ENV;

	if has_dbg then dbg.start() end
end

return function (entry_mod, ...)
	local ok, e = errors.spcall(function (...)
		table.insert(package.roots, fs.path "cwd");
		table.insert(ffi.roots, fs.path "cwd");

		start_lldebugger();

		local entry = require(entry_mod);

		coroutine.running():name "Main thread";

		if type(entry) == "table" then
			if type(entry.__main) == "function" then
				entry.main(...);
			elseif type(entry.main) == "function" then
				entry.main(...);
			end
		else
			entry(...);
		end

		loop.run();

		-- Not sure about this  one...

		-- loop.run();
	end, ...);

	if not ok then
		printing.eprint(tostring(e), nil, function (line) return io.stderr:write(line, "\n") end);
	end
end
