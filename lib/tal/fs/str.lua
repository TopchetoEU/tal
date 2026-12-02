local str = require "tal.str";
local loop = require "tal.loop";
local errors = require "tal.errors";

--- @class tal.fs.str: tal.str
--- @field _backend tal._backend.fd
--- @field _closed boolean
local str_impl = setmetatable({}, str);
str_impl.__index = str_impl;
str_impl.__metatable = "tal.os.fs.impl.str";

function str_impl:_read(ptr, n)
	if self._closed then error(errors.closed) end
	return loop.await(self._backend:read(coroutine.running(), ptr, n));
end
function str_impl:_write(ptr, n)
	if self._closed then error(errors.closed) end
	return loop.await(self._backend:write(coroutine.running(), ptr, n));
end
function str_impl:_flush()
	if self._closed then error(errors.closed) end
	-- return loop.await(self._backend:flush((coroutine.running())));
	return self;
end
function str_impl:_stat()
	if self._closed then error(errors.closed) end
	return loop.await(self._backend:stat((coroutine.running())));
end
function str_impl:_close()
	if not self._closed then
		self._backend:close();
		self._closed = true;
	end

	return true;
end

--- @param fd tal._backend.fd
function str_impl.new(fd)
	return setmetatable({ _backend = fd, _closed = false }, str_impl);
end

return str_impl;
