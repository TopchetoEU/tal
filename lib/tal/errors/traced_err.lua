-- Pre-compiler module: Don't use non-standard syntax

local debug = require "tal.debug";
local is = require "tal.is";

--- @class tal.errors.traced: errbox
--- @field why string
--- @field trace string
--- @field err any
local traced = {};
traced.__index = traced;
traced.__metatable = "tal.errors.traced";

function traced:__tostring()
	local msg = tostring(self.err);
	if #msg == 0 then return self.why .. " " .. self.trace end

	return msg .. "\n" .. self.why .. " " .. self.trace;
end
function traced:errors()
	return { self.err };
end

--- @param err any
--- @param why? string
--- @param trace? string | integer
function traced.new(err, why, trace)
	if not why then
		if is(err, "tal.errors.traced") then
			why = "rethrow";
		else
			why = "throw";
		end
	end

	if type(trace) == "number" then
		trace = debug.traceback("", trace + 2):sub(2);
	elseif not trace then
		trace = trace or debug.traceback("", 3):sub(2);
	end


	-- TODO: move to syntax error
	if type(err) == "string" then
		local msg = err:match "^[^:]+:%d+: (.*)$";
		if msg then
			err = msg;
		end
	end

	return setmetatable({ err = err, trace = trace, why = why }, traced);
end

return traced;
