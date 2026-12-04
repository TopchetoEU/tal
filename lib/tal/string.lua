-- Pre-compiler module: Don't use non-standard syntax

--- @diagnostic disable: duplicate-set-field
local lex --[[ = require "tal.compiler.lex" ]];
local path --[[ = require "tal.path"]];
local buffer = require "string.buffer";
local require_alt = require;

--- @param self string
--- @param sep? string
function string:split(sep)
	sep = sep or "";

	local i = 1;

	--- @param self string
	local function splitter(self)
		if i > #self then return nil end

		local sep_f, sep_l = self:find(sep, i);
		if sep_f and sep_l then
			local res = self:sub(i, sep_f - 1);
			if sep_l < sep_f then
				i = sep_f + 1;
			else
				i = sep_l + 1;
			end
			return res;
		else
			local res = self:sub(i);
			i = #self + 1;
			return res;
		end
	end
	return splitter, self;
end
--- @param self string
function string:at(i)
	return self:sub(i, i);
end

--- @param self string
function string:quote()
	return (("%q"):format(self):gsub("\\\n", "\\n"));
end
--- @param self string
function string:unquote()
	lex = lex or require_alt "tal.compiler.lex";
	-- Although we use the parser, this *should* be safe, as we don't execute any code
	-- However, the solution and hand is really stupid
	-- TODO: figure out something less stupid
	local toks, e = lex.parse(self);
	if not toks then error(e) end
	if #toks ~= 1 then return error "too many tokens" end
	if toks[1].type ~= "str" then return error "not a string literal" end
	return toks[1].val --[[@as string]];
end

--- Might not be safe...
--- @param self string
function string:quotesh()
	return "'" .. self:gsub("[*?~$&|;<>%(%)%[%]%{%}\\\'\"`%z\x01-\x1F]", "\\%1") .. "'";
end

--- @param self string
--- @param args table<string, string>
function string:template(args)
	local res = buffer.new(#self);

	local f = 1;
	while true do
		local pat_f, pat_l = self:find("%b{}", f);
		if not pat_f then break end

		res:put(self:sub(f, pat_f - 1));
		f = pat_l + 1;

		local pat = self:sub(pat_f + 1, pat_l - 1);

		local name, fmt = pat, "s";
		local colon_i = pat:find ":";
		if colon_i then
			name = pat:sub(1, colon_i - 1);
			fmt = pat:sub(colon_i + 1);
		end

		local val = args[name];
		if type(val) ~= "string" and val ~= nil and type(val.format) == "function" then
			res:put(val:format(fmt));
		else
			res:put(("%" .. fmt):format(val));
		end

	end

	res:put(self:sub(f));
	return res:get();
end

function string:__div(other)
	path = path or require_alt "tal.path";
	return path.join(self, other);
end

string.__index = string;
string.__metatable = "string";

debug.setmetatable("", string);

return string;
