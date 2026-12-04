-- Pre-compiler module: Don't use non-standard syntax

local debug = require "tal.debug";
local is = require "tal.is";
local tag = require "tal.tag";

--- @class tal.errors.traced: errbox
--- @field why string
--- @field trace debuginfo[]
--- @field err any
--- @field leaf? boolean
local traced = {};
traced.__index = traced;
traced.__metatable = "tal.errors.traced";

traced.leaf_tag = tag.new "tal.errors.leaf";

function traced:__tostring()
	local msg = tostring(self.err);
	if #msg == 0 then return self.why .. " " .. self.trace end

	return msg .. "\n" .. self.why .. " " .. debug.traceback_from(self.trace);
end
function traced:errors()
	return { self.err, self.leaf and traced.leaf_tag or nil };
end

function traced:trim(cnt)
	if self.why == "throw" or self.why == "rethrow" then
		for _ = 1, cnt do
			table.remove(self.trace);
		end
	end

	return self;
end

--- @param err any
--- @param why? string
--- @param trace? debuginfo[] | integer
function traced.new(err, why, trace)
	if type(trace) == "number" then
		trace = debug.traceback_list(trace + 2);
	elseif not trace then
		trace = trace or debug.traceback_list(2);
	end

	if not why then
		local suberr = is(err, "tal.errors.traced");
		if suberr then
			why = "rethrow";
		else
			why = "throw";
		end
	end

	-- TODO: move to syntax error
	if type(err) == "string" then
		local msg = err:match "^[^:]+:%d+: (.*)$";
		if msg then err = msg end
	end

	return setmetatable({ err = err, trace = trace, why = why }, traced);
end

return traced;
