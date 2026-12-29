local ffi = require "nat.ffi";
local libc = require "nat.libc";
local errors = require "tal.errors";
local buffer = require "string.buffer";
local text = require "tal.str.text";
local utf8 = require "tal.fmt.utf8";
local catch = errors.catch;

--- @class tal.io.stat
--- @field type "file" | "dir" | "link" | "sock" | "fifo" | "char" | "blk"
--- @field mode integer
--- @field gid integer
--- @field uid integer
--- @field atime number
--- @field mtime number
--- @field ctime number
--- @field size integer
--- @field blksize integer
--- @field inode integer
--- @field links integer

--- @class tal.str.buffrange
--- @field data ffi.cdata*
--- @field f integer
--- @field l integer

--- @class tal.str: tal.str.backend
--- @field _closed boolean
--- @field _refs? integer
--- @field _rstack tal.str.buffrange[]
--- @field _wbuff? tal.str.buffrange
--- @field _wbuffc? integer
local str = {};
str.__index = str;
str.__metatable = "tal.str";

str.chunksize = 8192;

--- @param ... string | integer
--- @return integer
function str.parsechmod(...)
	local mode = 0;

	for i = 1, select("#", ...) do
		local arg = select(i, ...);
		if type(arg) == "number" then
			mode = arg;
		elseif type(arg) == "string" then
			local op, arg = arg:match "^([+-]?)(.-)$";
			local iarg = assert(tonumber(arg, 8), arg);

			if op == "+" then
				mode = mode | iarg;
			elseif op == "-" then
				mode = mode & ~iarg;
			else
				mode = iarg;
			end
		end
	end

	return mode;
end

--- @param ptr ffi.cdata*
--- @param n integer
function str:read(ptr, n)
	if self._closed then error(errors.closed) end

	local res_n = 0;

	while self._rstack and #self._rstack > 0 do
		if n <= 0 then break end

		local part = table.remove(self._rstack) --[[@as tal.str.buffrange]];
		local part_n = part.l - part.f;

		if part_n > n then
			ffi.copy(ptr, part.data + part.f, n);
			res_n = res_n + n;

			part.f = part.f + n;
			table.insert(self._rstack, part);

			return res_n;
		else
			ffi.copy(ptr, part.data + part.f, part_n);
			res_n = res_n + part_n;
			ptr = ptr + part_n;
			n = n - part_n;
		end
	end

	if res_n ~= 0 then return res_n end

	if self._read then
		return self:_read(ptr, n);
	elseif self._readto then
		local buff = buffer.new();
		self:_readto(buff);
		if #buff > n then
			self._rstack = self._rstack or {};
			table.insert(self._rstack, { f = n, l = #buff, data = ffi.cast("char*", buff), _keep = buff });
			ffi.copy(ptr, buff, n);
			return n;
		else
			ffi.copy(ptr, buff, #buff);
			return #buff;
		end
	elseif self._readtext then
		local chunk = self:_readtext();
		if not chunk then error(errors.eof) end

		if #chunk > n then
			self._rstack = self._rstack or {};
			table.insert(self._rstack, { f = 0, l = #chunk - n, data = ffi.new("char[?]", #chunk - n, chunk:sub(n)) });
			ffi.copy(ptr, chunk, n);
			return n;
		else
			ffi.copy(ptr, chunk, #chunk);
			return #chunk;
		end
	else
		error "not supported";
	end
end
--- Reverts `n` amount of bytes from the last read
--- `ptr`, if specified provides the unread data, if seeking is not available
--- @param ptr? ffi.cdata*
--- @param n integer
function str:unread(ptr, n)
	if self._closed then error(errors.closed) end

	if self._seek then
		self:_seek("cur", -n);
		return self;
	end

	if not ptr then error "not supported" end

	local new_ptr = ffi.new("char[?]", n);
	ffi.copy(new_ptr, ptr, n);
	ptr = new_ptr;

	self._rstack = self._rstack or {};
	table.insert(self._rstack, { data = ptr, f = 0, l = n });
	return self;
end
function str:write(ptr, n)
	if self._closed then error(errors.closed) end
	if not self._write then error "not supported" end

	if not self._wbuff then return self:_write(ptr, n) end

	-- We will either be overfilling the buffer or raw-writting
	-- Either way, we need to flush
	if self._wbuff.f + n > self._wbuff.l then self:flush() end

	-- We can't fit this in the buffer, so we will raw-write it
	-- TODO: handle flush chars better
	if n > self._wbuff.l then return self:_write(ptr, n) end

	local c_i = self._wbuff_char and libc.strnrchr(ptr, self._wbuff_char, n);

	if c_i then
		c_i = c_i + 1;
		ffi.copy(self._wbuff.data + self._wbuff.f, ptr, c_i);
		self._wbuff.f = self._wbuff.f + c_i;
		self:flush();

		ffi.copy(self._wbuff.data + self._wbuff.f, ptr + c_i, n - c_i);
		self._wbuff.f = self._wbuff.f + n - c_i;

		return n;
	else
		ffi.copy(self._wbuff.data + self._wbuff.f, ptr, n);
		self._wbuff.f = self._wbuff.f + n;

		return n;
	end
end
function str:flush()
	if self._closed then error(errors.closed) end

	if self._wbuff and self._wbuff.f > 0 then
		if not self._write then error "not supported" end
		self:_write(self._wbuff.data, self._wbuff.f);
		self._wbuff.f = 0;
	end

	if self._flush then self:_flush() end
	return self;
end

--- Performs consequtive reads until either an EOF is reached or the provided buffer is filled
function str:fullread(ptr, n)
	local res = 0;
	local eof = false;

	while true do
		local err, curr_n = catch(self.read, errors.eof, self, ptr, n);
		if err then
			eof = true;
			break;
		end

		res = res + curr_n;
		ptr = ptr + curr_n;
		n = n - curr_n;
		if n <= 0 then break end
	end

	if eof and n > 0 and res == 0 then error(errors.eof) end
	return res;
end
--- Performs consequtive writes until the whole buffer is written
--- Usually, this isn't necessary
function str:fullwrite(ptr, n)
	local res = 0;
	local eof = false;

	while true do
		local err, curr_n = catch(self.write, errors.eof, self, ptr, n);
		if err then
			eof = true;
			break;
		end

		res = res + curr_n;
		ptr = ptr + curr_n;
		n = n - curr_n;
		if n <= 0 then break end
	end

	if eof and n > 0 and res == 0 then error(errors.eof) end
	return res;
end
--- Reads until `char` is encountered, the buffer is filled or EOF is reached
--- If read has stopped at `char`, it is included in the output. `ptr` will contain at most one `char`
---@param ptr ffi.cdata*
---@param n integer
---@param char integer
---@return integer n
---@return boolean has_c If true, the output was trimmed to the newline char
function str:readline(ptr, n, char)
	n = self:read(ptr, n);

	local c_i = libc.strnchr(ptr, char, n);
	if c_i then
		self:unread(ptr + c_i + 1, n - c_i - 1);
		return c_i + 1, true;
	end

	return n, false;
end

--- Same as `readline`, but uses a `string.buffer` as a backend
--- @param buff string.buffer
--- @param char? integer = 0x0A
function str:readlineto(buff, char)
	local eof = true;
	local has = false;

	repeat
		local ptr, ptr_n = buff:reserve(str.chunksize);
		local err, n, has_c = catch(self.readline, errors.eof, self, ptr, ptr_n, char or 0x0A);
		if err then
			if eof then error(errors.eof) end
			break;
		end
		if has_c then has = true end

		buff:commit(n);
		eof = false;
	until n == 0 or has_c;

	return buff, has;
end
--- Same as `read`, but reads to a `string.buffer`
---@param buff? string.buffer If nil, discards the data
---@param n? integer If nil, reads the whole file
function str:readto(buff, n)
	if not buff then
		if not n then
			local buff = ffi.new("char[?]", str.chunksize);

			while true do
				if catch(self.read, errors.eof, self, buff, str.chunksize) then
					break;
				end
			end
		else
			local buff = ffi.new("char[?]", n);
			self:read(buff, n);
		end
	else
		if not n then
			repeat
				local ptr, n = buff:reserve(str.chunksize);
				local err, res_n = catch(self.read, errors.eof, self, ptr, n);
				if err then break end

				buff:commit(res_n);
			until res_n == 0;
		else
			local res_n = self:read(buff:reserve(n or str.chunksize), n or str.chunksize);
			buff:commit(res_n);
		end
		return buff;
	end
end
--- Performs consequtive reads until either an EOF is reached or the provided buffer is filled
--- @param buff? string.buffer If nil, discards the data
--- @param n? integer If nil, reads the whole file
function str:fullreadto(buff, n)
	local res = 0;
	local eof = false;

	while true do
		local err, curr_n = catch(self.readto, errors.eof, self, buff, n);
		if err then
			eof = true;
			break;
		end

		res = res + curr_n;
		n = n - curr_n;
		if n <= 0 then break end
	end

	if eof and n > 0 and res == 0 then error(errors.eof) end
	return res;
end

function str:readbyte()
	local buff = ffi.new "char[1]";
	self:read(buff, 1);
	return (assert(tonumber(buff[0])));
end
--- @param c integer
function str:unreadbyte(c)
	local buff = ffi.new("char[1]", c);
	return self:unread(buff, 1);
end
--- @param c integer
function str:writebyte(c)
	local buff = ffi.new("char[1]", c);
	self:write(buff, 1);
	return self;
end

--- @param lax? boolean = false
function str:readutf8(lax)
	return utf8.read(self, lax);
end
--- @param c integer
--- @param lax? boolean = false
function str:writeutf8(c, lax)
	local data = utf8.encode(c, lax);
	local buff = ffi.new("char[?]", #data, data);
	return self:write(buff, #data);
end

local u16_msb_factor = 0x100;
local u32_msb_factor = 0x10000;

local i8_offset = 0x100;
local i16_offset = 0x10000;
local i32_offset = 0x100000000;
local i64_offset = 0x10000000000000000;

local max_safe_int = 0x10000000000000;
local min_safe_int = -0x10000000000000;

--- @return integer
function str:read_u8()
	local res = self:readbyte();
	if res < 0 then res = res + 256 end
	return res;
end
--- @param be? boolean = false
--- @return integer
function str:read_u16(be)
	if be then
		return self:read_u8() * u16_msb_factor + self:read_u8();
	else
		return self:read_u8() + self:read_u8() * u16_msb_factor;
	end
end
--- @param be? boolean = false
--- @return integer
function str:read_u32(be)
	if be then
		return self:read_u16(be) * u32_msb_factor + self:read_u16(be);
	else
		return self:read_u16(be) + self:read_u16(be) * u32_msb_factor;
	end
end
--- @param be? boolean = false
--- @return integer
function str:read_u64(be)
	if be then
		return ffi.u64(self:read_u32(be)) << 32 | ffi.u64(self:read_u32(be));
	else
		return ffi.u64(self:read_u32(be)) | ffi.u64(self:read_u32(be)) << 32;
	end
end

--- @return integer
function str:read_i8()
	local res = self:read_u8();
	if res >= i8_offset then res = res - i8_offset end
	return res;
end
--- @param be? boolean = false
--- @return integer
function str:read_i16(be)
	local res = self:read_u16(be);
	if res >= i16_offset then res = res - i16_offset end
	return res;
end
--- @param be? boolean = false
--- @return integer
function str:read_i32(be)
	local res = self:read_u32(be);
	if res >= i32_offset then res = res - i32_offset end
	return res;
end
--- @param be? boolean = false
--- @return integer
function str:read_i64(be)
	local res = self:read_u32(be);
	if res >= i64_offset then res = res - i64_offset end
	if res >= min_safe_int and res <= max_safe_int then return tonumber(res) --[[@as integer]] end
	return res;
end

--- @param be? boolean = false
function str:read_f64(be)
	local data = self:read_u64(be);

	local sign = data >> 63 ~= 0;
	local exp = tonumber((data >> 52) & 0x7FF);
	local man = 1 + tonumber(data & 0xFFFFFFFFFFFFF) / 0x10000000000000;

	local res;

	if exp == 2047 then
		if man == 1 then
			res = 1/0;
		else
			res = -0/0;
		end
	elseif exp == 0 then
		res = man - 1;
	else
		res = man * (2 ^ (exp - 1023));
	end

	if sign then
		return -res;
	else
		return res;
	end
end

--- @param val integer | ffi.cdata*
function str:write_i8(val)
	local val = ffi.cast("uint8_t", val);
	return self:writebyte(assert(tonumber(val)));
end
--- @param val integer | ffi.cdata*
--- @param be? boolean = false
function str:write_i16(val, be)
	local val = ffi.cast("uint16_t", val);

	if be then
		self:write_i8(val & 0xFF);
		self:write_i8(val >> 8);
	else
		self:write_i8(val >> 8);
		self:write_i8(val & 0xFF);
	end
end
--- @param val integer
--- @param be? boolean = false
function str:write_i32(val, be)
	local val = ffi.cast("uint32_t", val);

	if be then
		self:write_i16(val & 0xFFFF);
		self:write_i16(val >> 16);
	else
		self:write_i16(val >> 16);
		self:write_i16(val & 0xFFFF);
	end
end
--- @param val integer | ffi.cdata*
--- @param be? boolean = false
function str:write_i64(val, be)
	local val = ffi.cast("uint64_t", val);

	if be then
		self:write_i32(val & 0xFFFFFFFFF);
		self:write_i32(val >> 32);
	else
		self:write_i32(val >> 32);
		self:write_i32(val & 0xFFFFFFFF);
	end
end


--- Returns a function, which, when called, calls :read(buff, n)
--- If :read throws errors.eof, the given function returns nil instead (to conform with the for-in protocol)
--- @param buff ffi.cdata*
--- @param n integer
--- @param close? boolean = false If true, closes the stream after an EOF has been received
function str:iter(buff, n, close)
	return function ()
		local err, res = catch(self.read, errors.eof, self, buff, n);
		if err then
			if close then self:close() end
			return nil;
		end

		return res;
	end
end

--- Writes the given stream, string or string generator to the stream
--- @param src tal.str
--- @param close? boolean = false
function str:pipe(src, close)
	if self._closed then error(errors.closed) end

	local buff = ffi.new("char[?]", str.chunksize);

	for read_n in src:iter(buff, str.chunksize, close) do
		self:fullwrite(buff, read_n);
	end

	return self;
end
--- @param buff? ffi.cdata* The buffer to be used. If nil, allocated dynamically
--- @param n? integer The size of the buffer. If nil, write side remains unbuffered
--- @param char? integer The flush char. If nil, no char will flush the write buffer
function str:setwbuff(buff, n, char)
	if self._closed then error(errors.closed) end

	if n then
		if not buff then buff = ffi.new("char[?]", n) end
		self._wbuff = { data = buff, f = 0, l = n };
	else
		self._wbuff = nil;
	end

	self._wbuff_char = char;

	return self;
end

--- @param whence? seekwhence
--- @param pos? integer
function str:seek(whence, pos)
	whence = whence or "cur";
	pos = pos or 0;

	if not (whence == "cur" and pos == 0) then
		-- TODO: don't wipe stack if seek is trivial
		self._rstack = nil;
	end

	if self._closed then error(errors.closed) end
	-- TODO: drain data with read for trivial seeks
	if not self._seek then error "not supported" end
	return self:_seek(whence or "cur", pos or 0);
end
--- @param pos integer
function str:at(pos)
	self:seek("set", pos);
	return self;
end
--- @return tal.io.stat
function str:stat()
	if self._closed then error(errors.closed) end
	if not self._stat then error "not supported" end
	return self:_stat();
end
--- @param ... string | integer
function str:chmod(...)
	if self._closed then error(errors.closed) end
	if not self._chmod then error "not supported" end

	self:_chmod(str.parsechmod(...));
	return self;
end
--- @param uid integer
--- @param gid integer
function str:chown(uid, gid)
	if self._closed then error(errors.closed) end
	if not self._stat then error "not supported" end
	self:_chown(uid, gid);
	return self
end

-- Increases the stream's reference counter
function str:ref()
	self._refs = self._refs or 1;
	self._refs = self._refs + 1;
	return self;
end
-- Decreases the stream's reference counter, and if it hits zero, frees all resources
function str:close()
	if not self._closed then
		self._refs = self._refs or 1;
		self._refs = self._refs - 1;
		if self._refs > 0 then return end

		self:flush();
		if self._close then self:_close() end
	end

	self._closed = true;
	self._rstack = nil;
	self._wbuff = nil;
	return true;
end

function str:to_text()
	return text.new(self);
end

--- Reads the file and closes it
function str:to_string()
	local res = self:readto(buffer.new()):get();
	self:close();
	return res;
end

return str;
