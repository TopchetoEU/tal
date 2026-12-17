local base = require "tal.path.base";

--- @class tal.path.dos: tal.path
--- @field root? string
---
--- @operator add(tal.path | string): tal.path.dos
--- @operator div(tal.path | string): tal.path.dos
--- @operator sub(tal.path | string): tal.path.dos
--- @operator concat(tal.path | string): tal.path
local dos_path = setmetatable({}, base);
dos_path.__index = dos_path;
dos_path.__metatable = "tal.path.dos";
dos_path.__add = dos_path.__add;
dos_path.__sub = dos_path.__sub;
dos_path.__div = dos_path.__div;
dos_path.__concat = dos_path.__concat;
dos_path.__tostring = dos_path.__tostring;

dos_path.sep = "\\";

local function split_init(first)
	-- TODO: This is incorrect but i literally cannot be bothered with full support
	-- Will be unsafe. Use linux god damn it
	local special = first:match "^([\\/][\\/][^\\/]+[\\/]+[^\\/]+)[\\/]*";
	if special then
		return nil, special:gsub("/", "\\") .. "\\", #special + 1;
	end

	if first:match "^[\\/]" then
		return nil, "\\", 2;
	end

	local drive = first:match "^([A-Za-z]:)[\\/]*";
	if drive then
		return nil, drive:upper() .. "\\", #drive + 2;
	end

	return 0, nil, 1;
end

--- @param raw string
--- @return tal.path.dos
function dos_path.parse(raw)
	local res = setmetatable({
		segs = {},
	}, dos_path);

	-- DOS-like paths are significantly more shitty, so we have multiple roots
	-- We "cheat" by setting 'back_n' to a string, which is then detected by 'stringify'
	if raw:match "^[\\/][\\/][%.%?][\\/]*" then
		-- Might not be what you expect, but windows uses \\?\ and \\.\ verbatim, so we should preserve these
		res.root = raw:sub(1, 3);
		table.insert(res.segs, raw:sub(5));
		return res;
	end

	local start_i;
	res.backs, res.root, start_i = split_init(raw);

	local part;

	while true do
		part, start_i = raw:match("([^\\/]+)/*()", start_i);
		if not part then break end

		if part == ".." then
			if #res == 0 then
				if res.backs then
					res.backs = res.backs + 1;
				end
			else
				table.remove(res);
			end
		else
			if part ~= "." and part ~= "" then
				table.insert(res, part);
			end
		end
	end

	res.is_dir = raw:find "[\\/]$" ~= nil;

	return res;
end
--- @param src? table
--- @param dst? table
--- @return tal.path.dos
function dos_path.new(src, dst)
	dst = dst or setmetatable({}, dos_path);
	base.new(src, dst);

	if not dst.backs and src and src.root then
		dst.root = src.root;
	end

	return dst;
end
function dos_path:tostring()
	if #self.segs == 0 then
		if not self.backs then
			return self.is_dir and self.root or (self.root .. ".");
		elseif self.backs == 0 then
			return self.is_dir and ".\\" or "";
		else
			local res = (".."):rep(self.backs, "\\");
			return self.is_dir and res .. "\\" or res;
		end
	end

	local prefix = self.root;
	if type(self.backs) == "number" then
		prefix = ("..\\"):rep(self.backs);
	end
	local str = table.concat(self.segs, "\\");

	if self.is_dir then
		return prefix .. str .. "\\";
	else
		return prefix .. str;
	end
end
function dos_path:append_path(other)
	table.move(other.segs, 1, #other.segs, #self.segs + 1, self.segs);
	self.is_dir = other.is_dir;
end

return dos_path;
