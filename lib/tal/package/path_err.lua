-- CAUTION!! Pre-package module!! DO NOT TOUCH!!!!

--- @class tal.err: errbox
--- @field children any[]
--- @field name string
--- @field kind string
local path_err = {};
path_err.__index = path_err;
path_err.__metatable = "tal.package.path_err";

function path_err:errors()
	return self.children;
end
function path_err:__tostring()
	local res = {};
	local prefix = self.kind .. " '" .. self.name .. "' not found";

	for i = 1, #self.children do
		for line in tostring(self.children[i]):gmatch "[^\n]+" do
			res[#res + 1] = line;
		end
	end

	if #res == 0 then
		return prefix;
	else
		return prefix .. ":\n\t" .. table.concat(res, "\n\t");
	end
end
--- @param name string
--- @param kind string
--- @param errs any[]
function path_err.new(name, kind, errs)
	return setmetatable({ name = name, kind = kind, children = errs }, path_err);
end

return path_err;
