-- CAUTION!! Pre-package module!! DO NOT TOUCH!!!!

--- @class tal.errors.aggr: errbox
--- @field children? any[]
local aggr = {};
aggr.__index = aggr;
aggr.__metatable = "tal.errors.aggr";

function aggr:__tostring()
	local parts = {};

	for i = 1, #self.children do
		for line in tostring(self.children[i]):gmatch "[^\n]+" do
			table.insert(parts, line);
		end
	end

	return table.concat(parts, "\n");
end

function aggr:errors()
	return self.children;
end

--- @param errs any[]
function aggr.new(errs)
	return setmetatable({ children = errs }, aggr);
end

return aggr;
