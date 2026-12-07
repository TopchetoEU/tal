local str = require "tal.str";
local ffi = require "nat.ffi";

--- @class tal.str.slice: tal.str
--- @field backend tal.str
--- @field offset integer
--- @field size? integer
--- @field ptr integer
local slice = setmetatable({}, str);
slice.__index = slice;
slice.__metatable = "tal.str.slice";

function slice:_read(ptr, n)
	if self.size and self.ptr + n > self.size then
		n = self.ptr - self.size;
		if n <= 0 then error(errors.eof) end
	end

	local res_n = self.backend:at(self.offset + self.ptr):read(ptr, n);
	self.ptr += res_n;
	return res_n;
end
function slice:_seek(whence, pos)
	if whence == "set" then
		self.ptr = pos;
	elseif whence == "cur" then
		self.ptr = self.ptr + pos;
	elseif whence == "end" then
		if self.size then
			self.ptr = self.size + pos;
		else
			error "'end' whence not valid for unsized stream";
		end
	end

	return self.ptr;
end
function slice:_close()
	self.backend:close();
end

--- @param backend tal.str
--- @param offset integer
--- @param size? integer
function slice.new(backend, offset, size)
	return setmetatable({ backend = backend, ptr = 0, offset = offset, size = size }, slice);
end

return slice;
