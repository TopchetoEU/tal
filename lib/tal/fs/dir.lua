local loop = require "tal.loop";
local collected = require "tal.table.collected";
local errors = require "tal.errors";
local path = require "tal.os.path";

--- @class tal.fs.dir
--- @field hnd tal._backend.dir
--- @field closed boolean
local dir = {};
dir.__index = dir;
dir.__metatable = "tal.fs.dir";

--- @return tal.path
function dir:read()
	if self.closed then error(errors.closed) end
	return path.parse(loop.await(self.hnd:next(coroutine.running())));
end
function dir:iter()
	--- @param self tal.fs.dir
	--- @return tal.path?
	return function (self)
		local err, res = errors.catch(self.read, errors.eof, self);
		if err then
			self:close();
			return nil;
		end

		return res;
	end, self;
end
function dir:close()
	if self.closed or self.hnd == nil then return end
	self.hnd:close();
	self.closed = true;
end
function dir.new(backend)
	return collected(setmetatable({ hnd = backend, closed = false }, dir))
end

dir.__gc = dir.close;

return dir;
