local cond = require "tal.sync.cond";
local errors = require "tal.errors";
local is = require "tal.is";
local loop;
local require_alt = require;
require "tal.coroutine";

local th;
local queue = {};
local queue_cond = cond.new();
local kys = false;

local function start()
	loop = loop or require_alt "tal.loop";
	if not th then
		th = th or loop.fork(function ()
			while not kys do
				while #queue > 0 do
					local func, obj = table.unpack(table.remove(queue));
					loop.fork(function (func, obj)
						local ok, err = errors.spcall(func, obj);
						if not ok then eprint(err, "in finalizer") end
					end, func, obj);
				end
				queue_cond:wait();
			end
		end);

		th:name "Collector";
		th:daemon(true);
	end
end

-- TODO: this seems to work by pure magic

local meta_proxy = newproxy(true);
local meta = getmetatable(meta_proxy);
meta.__metatable = "tal.collected.tag";
--- @param self userdata
function meta.__gc(self)
	local obj = debug.getuservalue(self);
	if obj == nil then return end

	obj[meta_proxy] = nil;

	if is(obj, "tal.collected.tag") then
		table.insert(queue, { obj.func, obj.tab });
	else
		local obj_meta = debug.getmetatable(obj);
		if type(obj_meta) == "table" and type(obj_meta.__gc) == "function" then
			table.insert(queue, { obj_meta.__gc, obj });
		end
	end

	queue_cond:signal(true);
end
function meta:__tostring()
	return "<__gc caller token>";
end

--- Because luajit doesn't support __gc metamethods on tables, this is used as a "manual polyfill"
--- This will create a proxy, associate it with the table, and when the proxy is collected, the object will be collected, too
---
--- This function is lightweight, it only creates one userdata object.
--- @generic T
--- @param tab T
--- @param func? fun() If passed, instead of tab's __gc metamethod, this function will be called upon collection
--- @return T
return function (tab, func)
	local token = newproxy(meta_proxy);
	if func then
		debug.setuservalue(token, setmetatable({ func = func, tab = tab }, meta));
	else
		debug.setuservalue(token, tab);
	end
	-- This will break pairs(), oh well...
	tab[meta_proxy] = token;
	start();
	return tab;
end
