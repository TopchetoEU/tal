local loop --[[= require "loop"]];
local errors = require "tal.errors";
local require_alt = require;

--- @class thread: coroutinelib

--- @class coroutinelib
local coroutine = coroutine;
coroutine.__index = coroutine;
coroutine.__metatable = "thread";

--- @type table<thread, true>
local cancel_flag = setmetatable({}, { __mode = "k" });
--- @type table<thread, string>
local names = setmetatable({}, { __mode = "k" });
--- @type table<thread, boolean>
local daemons = setmetatable({}, { __mode = "k" });
--- @type table<thread, debuginfo[]>
local fork_traces = setmetatable({}, { __mode = "k" });

--- @param self thread
--- @return string
function coroutine:get_name()
	return names[self] or "Unnamed thread";
end
--- @param self thread
--- @param name string
--- @return thread
function coroutine:name(name)
	names[self] = name;
	return self;
end

--- @param self thread
--- @return debuginfo[]
function coroutine:get_forktrace()
	return fork_traces[self];
end
--- @param self thread
--- @param trace debuginfo[]
function coroutine:forktrace(trace)
	fork_traces[self] = trace;
	return self;
end

--- @param self thread
--- @param val? boolean
function coroutine:daemon(val)
	daemons[self] = val or nil;
end
--- @param self thread
function coroutine:is_daemon()
	return daemons[self] == true;
end

--- @param self thread
function coroutine:cancel()
	loop = loop or require_alt "tal.loop";

	loop.cancel(self);
	cancel_flag[self] = true;
end
--- @param self? thread
--- @overload fun()
function coroutine:cancelpt()
	self = self or coroutine.running();

	if cancel_flag[self] then
		cancel_flag[self] = nil;
		error(errors.canceled);
	end
end

function coroutine.debuglog()
	for th, name in pairs(names) do
		if th:status() ~= "dead" then
			print(name);
			print((debug.traceback(th):gsub("[^\n]*", "\t%0")));
			print((("Fork " .. debug.traceback_from(th:get_forktrace() or {})):gsub("[^\n]*", "\t%0")));
		end
	end
end

--- @param th thread
function coroutine.__tostring(th)
	return th:get_name();
end

if coroutine.running() then
	debug.setmetatable(coroutine.running(), coroutine);
else
	error "luajit not compiled with -DLUAJIT_ENABLE_LUA52COMPAT";
end

return coroutine;
