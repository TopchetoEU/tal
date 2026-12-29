local str = require "tal.str";
local ffi = require "nat.ffi";

--- @class tal.str.romem: tal.str
--- @field data string
--- @field pos integer
local romem = setmetatable({}, str);
romem.__index = romem;
romem.__metatable = "tal.str.romem";

function romem:_read(ptr, n)
	if n + self.pos > #self.data then
		n = #self.data - self.pos;
		if n <= 0 then error(errors.eof) end
	end

	ffi.copy(ptr, self.data:sub(self.pos + 1, self.pos + n), n);
	self.pos += n;
	return n;
end
function romem:_seek(whence, pos)
	if whence == "set" then
		self.pos = pos;
	elseif whence == "cur" then
		self.pos = self.pos + pos;
	elseif whence == "end" then
		self.pos = #self.data + pos;
	end

	return self.pos;
end

function romem.new(data)
	return setmetatable({ data = data, pos = 0 }, romem);
end

return romem;
