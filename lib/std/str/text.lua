local buffer = require "string.buffer";
local sig = require "std.sig";
local ffi = require "nat.ffi";
local objects = require "nat.utils.objects";
local is = require "std.basic.is";
local errors = require "std.errors";

--- @class std.strtxt
--- @field str std.str
local strtxt = {};
strtxt.__index = strtxt;
strtxt.__metatable = "std.strtxt";

strtxt.chunksize = 8192;

function strtxt:read(mode)
	if type(mode) == "string" and (mode:sub(1, 1) == "l" or mode:sub(1, 1) == "L") then
		local ok, res = pcall(self.str.readlineto, self.str, buffer.new(), mode:sub(2):byte());
		if not ok then
			if errors.is(res, errors.eof) then return nil end
			error(res);
		end

		if mode:sub(1, 1) == "l" then
			return res:get(#res - 1);
		else
			return res:get();
		end
	elseif mode == "a" then
		return self.str:readto(buffer.new()):get();
	elseif mode == "c" then
		local ok, res = pcall(self.str.readto, self.str, buffer.new(), strtxt.chunksize);
		if not ok then
			if errors.is(res, errors.eof) then return nil end
			error(res);
		end

		if #res == 0 then return nil end
		return res:get();
	elseif type(mode) == "number" then
		local buff = buffer.new();
		local ok, n = pcall(self.str.fullread, self.str, buff:reserve(mode), mode);
		if not ok then
			if errors.is(n, errors.eof) then return nil end
			error(n);
		end

		buff:commit(n);
		return buff:get();
	else
		sig.error("mode", "must be an integer, 'l[char]', 'L[char]', 'c' or 'a'");
	end
end
function strtxt:write(...)
	for i = 1, select("#", ...) do
		local val = select(i, ...);
		if type(val) ~= "string" and not is(val, "buffer") then
			val = tostring(val);
		end

		local ref = objects.add(val);
		self.str:fullwrite(ffi.cast("char*", val), #val);
		objects.del(ref);
	end
end
function strtxt:flush()
	self.str:flush();
	return self;
end

--- @param fmt? std.io.readmode
--- @param close? boolean = false
--- @return fun(): string?
function strtxt:lines(fmt, close)
	if close then
		return function ()
			local res = self:read(fmt or "l");
			if not res then self:close() end
			return res;
		end
	else
		return function ()
			return self:read(fmt or "l");
		end
	end
end
--- @param src std.strtxt | std.str | string | string.buffer | fun(): string?
--- @param close? boolean = false
function strtxt:pipe(src, close)
	if is(src, "string") or is(src, "buffer") then
		--- @cast src string
		self:write(src);
	elseif type(src) == "function" then
		for part in src do
			self:write(part);
		end
	elseif is(src, "std.strtxt") then
		self.str:pipe(src.str, close);
		return;
	else
		self.str:pipe(src --[[@as std.str]], close);
		return;
	end

	if close then
		self:close();
	end

	return self;
end
--- @param mode vbuf
--- @param size? integer
function strtxt:setvbuff(mode, size)
	if mode == "no" then
		self.str:setwbuff();
	elseif mode == "full" then
		self.str:setwbuff(nil, size);
	elseif mode == "line" then
		self.str:setwbuff(nil, size, 0x0A);
	else
		sig.error("mode", "expected 'no', 'line' or 'full'");
	end
end

--- @param whence? seekwhence
--- @param pos? integer
--- @return integer
function strtxt:seek(whence, pos)
	return self.str:seek(whence, pos);
end
function strtxt:stat()
	return self.str:stat();
end
--- @param ... string | integer
function strtxt:chmod(...)
	self.str:chmod(...);
	return self;
end
--- @param uid integer
--- @param gid integer
function strtxt:chown(uid, gid)
	self.str:chown(uid, gid);
	return self;
end

function strtxt:close()
	self.str:close();
	return self;
end

--- @param str std.str
function strtxt.new(str)
	return setmetatable({ str = str }, strtxt);
end

return strtxt;
