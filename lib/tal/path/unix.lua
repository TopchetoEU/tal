local base = require "tal.path.base";

--- @class tal.path.unix: tal.path
---
--- @operator add(tal.path | string): tal.path.unix
--- @operator div(tal.path | string): tal.path.unix
--- @operator sub(tal.path | string): tal.path.unix
--- @operator concat(tal.path | string): tal.path
local unix_path = setmetatable({}, base);
unix_path.__index = unix_path;
unix_path.__metatable = "tal.path.unix";
unix_path.__add = unix_path.__add;
unix_path.__sub = unix_path.__sub;
unix_path.__div = unix_path.__div;
unix_path.__concat = unix_path.__concat;
unix_path.__tostring = unix_path.__tostring;

unix_path.sep = "/";

--- @param src? table
--- @param dst? table
--- @return tal.path.unix
function unix_path.new(src, dst)
	dst = dst or setmetatable({}, unix_path);
	base.new(src, dst);
	return dst;
end
--- @param raw string
--- @return tal.path.unix
function unix_path.parse(raw)
	local res = setmetatable({
		segs = {},
	}, unix_path);

	if raw and raw:find "^/" then
		res.backs = nil;
		res.is_dir = true;
		raw = raw:sub(2);
	else
		res.backs = 0;
		res.is_dir = false;
	end

	if #raw > 0 then
		for part in raw:gmatch "[^/]+" do
			if part == ".." then
				if #res.segs == 0 then
					res.backs = res.backs and res.backs + 1;
				else
					table.remove(res.segs);
				end
			else
				if part ~= "." and part ~= "" then
					table.insert(res.segs, part);
				end
			end
		end

		res.is_dir = raw:find "/$" ~= nil;
	end

	return res;
end
function unix_path:tostring()
	if #self.segs == 0 then
		if self.backs == nil then
			return self.is_dir and "/" or "/.";
		elseif self.backs == 0 then
			return self.is_dir and "./" or "";
		else
			local res = (".."):rep(self.backs, "/");
			return self.is_dir and res .. "/" or res;
		end
	end

	local res = self.backs and ("../"):rep(self.backs) or "/";
	local str = table.concat(self.segs, "/");

	if self.is_dir then
		return res .. str .. "/";
	else
		return res .. str;
	end
end
function unix_path:append_path(other)
	table.move(other.segs, 1, #other.segs, #self.segs + 1, self.segs);
	self.is_dir = other.is_dir;
end

return unix_path;
