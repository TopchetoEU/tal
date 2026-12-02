-- Pre-compiler module: Don't use non-standard syntax

--- @class tal.errors.syntax
--- @field msg string
--- @field loc? tal.errors.loc
local syntax_err = {};
syntax_err.__index = syntax_err;
syntax_err.__metatable = "tal.errors.syntax";

function syntax_err:__tostring()
	local res = "";

	if self.loc then res = res .. tostring(self.loc) end

	if self.msg then
		if res ~= "" then res = res .. ": " end
		res = res .. self.msg;
	end

	return res;
end

--- @param msg string
--- @param loc? tal.errors.loc
function syntax_err.new(msg, loc)
	return setmetatable({ msg = msg, loc = loc }, syntax_err);
end

return syntax_err;
