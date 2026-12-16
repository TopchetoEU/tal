-- Pre-compiler module: Don't use non-standard syntax

local def_path_class = require "tal.os.path";
local sig = {};

--- @class tal.sig.err
--- @field fname string
--- @field arg string | integer
--- @field msg string
sig.err = {};
sig.__index = sig.err;
sig.__metatable = "tal.sig.err";

function sig.err:__tostring()
	local res = "bad argument ";
	if type(self.arg) == "string" then
		res = res .. "'" .. self.arg .. "'";
	else
		res = res .. "#" .. self.arg;
	end

	if self.fname then
		res = res .. " to " .. self.fname;
	end

	if self.msg then
		res = res .. " (" .. self.msg .. ")";
	end

	return res;
end

--- @param i integer | string
--- @param msg string
--- @param level? integer
function sig.err.new(i, msg, level)
	local info = debug.getinfo((level or 1) + 1, "n");
	return setmetatable({ arg = i, msg = msg, fname = info and info.name }, sig.err);
end

--- @param i integer | string
--- @param msg string
--- @param level? integer
--- @return ...
function sig.error(i, msg, level)
	return error(sig.err.new(i, msg, (level or 1) + 1));
end

--- @param i integer | string
--- @param typename string
--- @return ...
function sig.error_type(val, i, typename)
	local val_typename = getmetatable(val) --[[@as string]];
	if type(val_typename) ~= "string" then
		val_typename = type(val);
	end
	return sig.error(i, typename .. " expected, got " .. val_typename);
end

--- @param i integer | string
--- @return boolean
function sig.bool(val, i)
	if type(val) ~= "boolean" then return sig.error_type(val, i, "boolean") end
	return val;
end
--- @generic T
--- @param i integer | string
--- @param def? T
--- @return boolean | T
function sig.optbool(val, i, def)
	if val == nil then return def end
	if type(val) ~= "boolean" then return sig.error_type(val, i, "boolean") end
	return val;
end

--- @param i integer | string
--- @return number
function sig.num(val, i)
	if type(val) ~= "number" then return sig.error_type(val, i, "number") end
	return val;
end
--- @generic T
--- @param i integer | string
--- @param def? T
--- @return number | T
function sig.optnum(val, i, def)
	if val == nil then return def end
	if type(val) ~= "number" then return sig.error_type(val, i, "number") end
	return val;
end

--- @param i integer | string
--- @return string
function sig.str(val, i)
	if type(val) ~= "string" then return sig.error_type(val, i, "string") end
	return val;
end
--- @generic T
--- @param i integer | string
--- @param def? T
--- @return string | T
function sig.optstr(val, i, def)
	if val == nil then return def end
	if type(val) ~= "string" then return sig.error_type(val, i, "string") end
	return val;
end

--- @param i integer | string
--- @return table
function sig.tab(val, i)
	if type(val) ~= "table" then return sig.error_type(val, i, "table") end
	return val;
end
--- @generic T: table
--- @param i integer | string
--- @param def? T
--- @return T
function sig.opttab(val, i, def)
	if val == nil then return def end
	if type(val) ~= "table" then return sig.error_type(val, i, "table") end
	return val;
end

--- @generic T: tal.path
--- @param val string | T
--- @param i integer | string
--- @param path_class? { parse: (fun(raw: string): T), __metatable: string }
--- @return T
--- @overload fun(val: string | tal.path, i: integer | string): tal.path
function sig.path(val, i, path_class)
	path_class = path_class or def_path_class;

	if type(val) == "string" then
		return path_class.parse(val);
	elseif is(val, path_class) then
		return val;
	else
		return sig.error_type(val, i, path_class.__metatable);
	end
end
--- @generic T: tal.path
--- @param val string | T
--- @param i integer | string
--- @param def? T
--- @param path_class? { parse: (fun(raw: string): T), __metatable: string }
--- @return T
--- @overload fun(val: string | tal.path, i: integer | string, def: tal.path): tal.path
function sig.optpath(val, i, def, path_class)
	path_class = path_class or def_path_class;

	if val == nil then
		return def
	elseif type(val) == "string" then
		return path_class.parse(val);
	elseif is(val, path_class) then
		return val;
	else
		return sig.error_type(val, i, path_class.__metatable);
	end
end


return sig;
