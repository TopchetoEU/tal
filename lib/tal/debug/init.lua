-- Pre-compiler module: Don't use non-standard syntax

-- Since our compiler supports columns, we need to patch lua's debug library to use our mappings

local mapping = require "tal.debug.mapping";
local buffer = require "string.buffer";
local package = require "tal.package";
local sig = require "tal.sig";

local old_getinfo = debug.getinfo;
local old_sethook = debug.sethook;
local old_traceback = debug.traceback;

--- @class debuginfo
--- @field currentcol integer?
--- @field coldefined integer?
--- @field lastcoldefined integer?
--- @field activecols integer[]?

local debug = {
	debug = debug.debug,
	getfenv = debug.getfenv,
	gethook = debug.gethook,
	getinfo = debug.getinfo,
	getlocal = debug.getlocal,
	getmetatable = debug.getmetatable,
	getregistry = debug.getregistry,
	getupvalue = debug.getupvalue,
	getuservalue = debug.getuservalue,
	setcstacklimit = debug.setcstacklimit,
	setfenv = debug.setfenv,
	sethook = debug.sethook,
	setlocal = debug.setlocal,
	setmetatable = debug.setmetatable,
	setupvalue = debug.setupvalue,
	setuservalue = debug.setuservalue,

	upvalueid = debug.upvalueid,
	upvaluejoin = debug.upvaluejoin,

	old_traceback = old_traceback,
};

--- @class debug.registry
debug.registry = debug.getregistry();
debug.blacklist = {
	[pcall] = true,
	[xpcall] = true,
	[error] = true,
	[package.require] = true,
	[package.load] = true,
	[package.search] = true,
	[package.search] = true,
};

--- @return thread?, ...
local function fix_args(...)
	if type((...)) == "thread" then
		return ...;
	else
		return nil, ...;
	end
end

function debug.sethook(...)
	local th, f, mask, cnt = fix_args(...);

	if mask and mask:find "l" and type(f) == "function" then
		local old_f = f;
		function f(...)
			if ... == "line" then
				local info = old_getinfo(2, "Sl");
				local loc = mapping.map(info.source, info.currentline);
				-- print(info.source, loc and loc.row or info.currentline);
				return old_f(..., loc and loc.row or info.currentline, loc and loc.col);
			else
				return old_f(...);
			end
		end
	end

	if th then
		return old_sethook(th, f, mask, cnt);
	else
		return old_sethook(f, mask, cnt);
	end
end
function debug.getinfo(...)
	local th, lvl, mask = fix_args(...);

	if type(lvl) == "number" then
		lvl = lvl + 1;
	end

	local bogus_s = false;

	if type(mask) == "string" and (mask:find "l" or mask:find "L") and not mask:find "S" then
		mask = mask .. "S";
		bogus_s = true;
	end

	local info;
	if th then
		info = old_getinfo(th, lvl, mask);
	else
		info = old_getinfo(lvl, mask);
	end

	if not info then return nil end

	local def_loc = mapping.map(info.source, info.linedefined);
	if def_loc then
		info.linedefined = def_loc.row;
		info.coldefined = def_loc.col;
	end

	if info.activelines then
		local cols = {};

		for i = 1, info.activelines do
			local loc = mapping.map(info.source, info.activelines[i]);
			if loc then
				info.activelines[i] = loc.col;
			else
				cols[i] = -1;
			end
		end

		info.activecols = cols;
	end

	if not bogus_s then
		local lastdef_loc = mapping.map(info.source, info.lastlinedefined);
		if lastdef_loc then
			info.lastlinedefined = lastdef_loc.row;
			info.lastcoldefined = lastdef_loc.col;
		end

		local curr_loc = mapping.map(info.source, info.currentline);
		if curr_loc then
			info.currentline = curr_loc.row;
			info.currentcol = curr_loc.col;
		end
	else
		info.short_src = nil;
		info.source = nil;
		info.linedefined = nil;
		info.lastlinedefined = nil;
		info.what = nil;
	end

	return info;
end
--- @param info debuginfo
function debug.readableloc(info)
	if info.short_src and info.what ~= "C" then
		local curr;

		if info.source:find "^[@=]" then
			curr = info.source:sub(2);
		else
			curr = info.short_src;
		end

		if info.currentline >= 0 then
			curr = curr .. ":" .. info.currentline;

			if info.currentcol then
				curr = curr .. ":" .. info.currentcol;
			end
		end

		return curr;
	end

	return nil;
end
--- @param info debuginfo
function debug.readabletrace(info)
	local res = {};

	local loc = debug.readableloc(info);
	if loc then
		table.insert(res, "at " .. loc)
	end

	if info.what == "main" then
		table.insert(res, "in main chunk");
	elseif info.name then
		table.insert(res, "in " .. info.name);
	end

	if #res == 0 then
		return nil;
	else
		return table.concat(res, " ");
	end
end
function debug.traceback(...)
	local th, msg, lvl = fix_args(...);

	lvl = sig.optnum(lvl, "lvl", 1) + 1;

	if type(msg) == "string" then
		if th then
			return msg .. "\n" .. debug.traceback_from(debug.traceback_list(th, lvl + 1));
		else
			return msg .. "\n" .. debug.traceback_from(debug.traceback_list(lvl + 1));
		end
	elseif msg == nil then
		if th then
			return debug.traceback_from(debug.traceback_list(th, lvl + 1));
		else
			return debug.traceback_from(debug.traceback_list(lvl + 1));
		end
	else
		return msg;
	end

end
--- @return debuginfo[]
function debug.traceback_list(...)
	local th, lvl, mask = fix_args(...);
	lvl = sig.optnum(lvl, "lvl", 1) + 1;
	mask = sig.optstr(mask, "mask", nil);

	local res = {};

	while true do
		local info;
		if th then
			info = debug.getinfo(th, lvl, mask);
		else
			info = debug.getinfo(lvl, mask);
		end
		if not info then break end

		table.insert(res, info);

		lvl = lvl + 1;
	end

	return res;
end
--- @param list debuginfo[]
function debug.traceback_from(list)
	local res = buffer.new();
	res:put("stack traceback:");

	for i = 1, #list do
		local info = list[i];

		if not debug.blacklist[info.func] then
			res:put("\n\t", debug.readabletrace(info) or "<internal>");

			if info.istailcall then
				res:put("\n\t(...tail calls)");
			end
		end
	end

	return tostring(res);
end
function debug.debug()
	return require_alt "tal.cli".repl("debug", "cont");
end

--- @generic T: table
--- @param self T
--- @return T
function debug.unlock(self)
	local meta = debug.getmetatable(self);
	if not meta or not meta[table.locktag] then return self end

	return meta.__index;
end

return debug;
