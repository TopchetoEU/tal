--- @diagnostic disable: cast-local-type

--- @class tal.path
--- @field segs string[]
--- @field is_dir boolean
--- @field backs? integer
---
--- @field tostring fun(self): string
---
--- @operator add(tal.path | string): tal.path
--- @operator div(tal.path | string): tal.path
--- @operator sub(tal.path | string): tal.path
--- @operator concat(tal.path | string): tal.path
local base = {};
base.__index = base;
base.__metatable = "tal.path";

--- @param other tal.path
function base:append_path(other)
	table.move(other.segs, 1, #other.segs, #self.segs + 1, self.segs);
end
--- @param prev tal.path
function base:overlay_root(prev)
end

--- @param src? table Partial path to use as the base for the new path
--- @param dst? table The table to populate with the new path
--- @return tal.path
function base.new(src, dst)
	dst = dst or setmetatable({}, base);

	if src and src.segs then
		dst.segs = table.move(src.segs, 1, #src.segs, 1, {});
	else
		dst.segs = {};
	end
	if src and src.is_dir then
		dst.is_dir = src.is_dir;
	else
		dst.is_dir = false;
	end
	if src and src.backs then
		dst.backs = src.backs;
	else
		dst.backs = nil;
	end

	return dst;
end
--- @param raw string
--- @return tal.path
function base.parse(raw)
	error "abstract method";
end

--- @generic T: tal.path
--- @param self T
--- @param other tal.path | string
--- @return T
function base:join(other)
	if type(other) == "string" then
		other = self.parse(other);
	end

	self = self:new();

	if other.backs then
		for _ = 1, other.backs do
			if not table.remove(self.segs) and self.backs then
				self.backs = self.backs + 1;
			end
		end
	end

	self:append_path(other);
	self.is_dir = other.is_dir;
	return self;
end
--- @generic T: tal.path
--- @param self T
--- @param other tal.path | string
--- @return T
function base:chroot(other)
	if type(other) == "string" then
		other = self.parse(other);
	end

	self = self:new();
	self:append_path(other);
	self.is_dir = other.is_dir;
	return self;
end
--- @generic T: tal.path
--- @param self T
--- @param other tal.path | string
--- @return T
function base:cwd(other)
	if type(other) == "string" then
		other = self.parse(other);
		if not other.backs then
			other:overlay_root(self);
			return other;
		end
	end

	if not other.backs then
		other = other:new()
		other:overlay_root(self);
		return other;
	end

	return self:join(other);
end
--- For two absolute paths, returns the relative path, that when joined with the first, yields the second
--- If the first or second path is relative, returns the second path
---
--- This is usually used to convert an absolute path to a relative path, although there are cases in which an absolute path *may* be returned
--- @generic T: tal.path
--- @param self T
--- @param root T | string
--- @return T
function base:relativize(root)
	if type(root.backs) == "number" or type(self.backs) == "number" then
		return self;
	end

	if root.backs and self.backs and root.backs ~= self.backs then
		return self;
	end

	self = self:new();

	local root_i = 0;
	while root_i <= #root.segs and root_i <= #self.segs do
		root_i = root_i + 1;
		if self.segs[1] ~= root.segs[root_i] then break end
		table.remove(self.segs, 1);
	end

	self.backs = math.max(#root.segs - root_i, 0);
	return self;
end

--- @generic T: tal.path
--- @param self T
--- @return T
function base:dirname()
	self = self:new();
	if not table.remove(self.segs) and self.backs then
		self.backs = self.backs - 1;
	end
	return self;
end
--- @generic T: tal.path
--- @param self T
--- @return string?
function base:filename()
	return self.segs[#self.segs];
end
--- @generic T: tal.path
--- @param self T
--- @return string? basename
--- @return string? extname
function base:splitname()
	local fname = self:filename();
	if not fname then return nil end

	local a, b = fname:match "^(.*)%.(.-)$";
	if a then return a, b end
	return fname;
end
--- @generic T: tal.path
--- @param self T
--- @return string? basename
--- @return string? extname
function base:extname()
	local _, ext = self:splitname();
	return ext;
end

function base:__tostring()
	return self:tostring();
end
function base.__div(a, b)
	return base.join(a, b);
end
function base.__add(a, b)
	return base.chroot(a, b);
end
function base.__sub(a, b)
	return base.relativize(a, b);
end
function base.__concat(a, b)
	return base.cwd(a, b);
end

return base;
