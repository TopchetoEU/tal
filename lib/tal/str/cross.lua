--- @diagnostic disable: assign-type-mismatch
local str = require "tal.str";

--- @class tal.str.cross: tal.str
--- @field _r tal.str
--- @field _w tal.str
local cross = setmetatable({}, str);
cross.__index = cross;
cross.__metatable = "tal.str.cross";

function cross:_read(ptr, n)
	return self._r:_read(ptr, n);
end
function cross:_readto(dst)
	return self._r:_readto(dst);
end
function cross:_readtext()
	return self._r:_readtext();
end

function cross:_write(ptr, n)
	return self._r:_write(ptr, n);
end
function cross:_writetext(data)
	return self._r:_writetext(data);
end

function cross:_chmod(...)
	self._r:chmod(...);
	self._w:chmod(...);
end
function cross:_chown(uid, gid)
	self._r:chmod(uid, gid);
	self._w:chmod(uid, gid);
end
function cross:_flush()
	self._r:flush();
	self._w:flush();
end
function cross:_close()
	self._r:close();
	self._w:close();
end

--- @param r tal.str
--- @param w tal.str
function cross.new(r, w)
	local res = setmetatable({ _r = r:ref(), _w = w:ref() }, cross);

	-- A bit of a hack, still will work tho
	if not r._read then res._read = false end
	if not r._readtext then res._readtext = false end
	if not r._readto then res._readto = false end
	if not r._write then res._write = false end
	if not r._writetext then res._writetext = false end

	return res;
end

return cross;
