-- Pre-compiler module: Don't use non-standard syntax

local syntax = require "tal.compiler.syntax";
local downgrade = require "tal.compiler.downgrade";
local stringify = require "tal.compiler.stringify";
local mapping = require "tal.debug.mapping";
local errors = require "tal.errors";

local load_raw = load;

--- @param chunk string | fun(): string
--- @param name? string
--- @param mode? loadmode
--- @param env? table
--- @param no_map? boolean
--- @return function? func
--- @return any? e
return function (chunk, name, mode, env, no_map, force_no_raw)
	env = env or getfenv(2);
	-- if not force_no_raw then return load_raw(chunk, name, mode, env, no_map) end

	if type(chunk) == "function" then
		local res = {};

		for el in chunk do
			table.insert(res, el);
		end

		chunk = table.concat(res);
	end

	if name == nil then name = chunk end
	if mode == "b" or mode == "bt" or not mode then
		local fun, err = load_raw(chunk, name, "b", env);
		if fun then
			return fun;
		elseif mode == "b" then
			return nil, mapping.err_parse(err or "");
		end
	end

	local ok, func = errors.spcall(function ()
		local ast = syntax.parse(chunk, name, false);
		ast = downgrade.walk_body(ast);
		local str, map = stringify.all(ast);

		local func, e = load_raw(str, name, "t", env);
		if not func then errors.throw(mapping.err_map(e --[[@as string]], map)) end

		if not no_map then
			mapping.emit_map(name, map);
		end

		return func;
	end);
	if not ok then
		local errs = errors.allof(func, "tal.errors.syntax");
		if #errs > 0 then return nil, errors.aggr(errs) end

		errors.throw(func);
	end

	return func --[[@as function]];
end
