-- Pre-compiler module: Don't use non-standard syntax

local lex = require "tal.compiler.lex";
local node = require "tal.compiler.node";
local errors = require "tal.errors";
local syntax_err = require "tal.errors.syntax_err";

local bin_op_map = {
	["^"] = node.ops.POW,

	["+"] = node.ops.ADD,
	["-"] = node.ops.SUB,
	["*"] = node.ops.MUL,
	["/"] = node.ops.DIV,
	["%"] = node.ops.MOD,
	["//"] = node.ops.IDIV,

	[".."] = node.ops.CAT,

	["<<"] = node.ops.B_SHL,
	[">>"] = node.ops.B_SHR,
	["&"] = node.ops.B_AND,
	["|"] = node.ops.B_OR,
	["~"] = node.ops.B_XOR,

	["=="] = node.ops.EQ,
	["~="] = node.ops.NEQ,
	["!="] = node.ops.NEQ,
	["<"] = node.ops.LE,
	[">"] = node.ops.GR,
	["<="] = node.ops.LEQ,
	[">="] = node.ops.GREQ,

	["and"] = node.ops.AND,
	["&&"] = node.ops.AND,
	["or"] = node.ops.OR,
	["||"] = node.ops.OR,
};

local un_op_map = {
	["#"] = node.ops.LEN,
	["-"] = node.ops.NEG,
	["~"] = node.ops.B_NEG,
	["not"] = node.ops.NOT,
	["!"] = node.ops.NOT,
};

local banned_ids = {
	["and"] = true,
	["or"] = true,
	["not"] = true,
	["true"] = true,
	["false"] = true,
	["nil"] = true,

	["if"] = true,
	["elseif"] = true,
	["then"] = true,
	["else"] = true,
	["while"] = true,
	["repeat"] = true,
	["until"] = true,
	["for"] = true,
	["in"] = true,
	["do"] = true,
	["return"] = true,
	["break"] = true,
	["continue"] = true,
	["local"] = true,
	["function"] = true,
	["begin"] = true,
	["goto"] = true,
	["end"] = true,
}

--- @class syntax.scope
--- @field gotos table<node.goto, string>
--- @field labels table<string, node.label>
--- @field vars table<string, node.name>
--- @field parent? syntax.scope

--- @class syntax.ctx
--- @field toks tal.compiler.token[]
--- @field errs tal.errors.syntax[]
--- @field scope? syntax.scope
--- @field glob syntax.scope

--- @param ctx syntax.ctx
--- @param i integer
--- @param msg string
local function syntax_error(ctx, i, msg)
	local loc;
	if i > #ctx.toks then
		loc = ctx.toks[#ctx.toks].loc;
		msg = "unexpected eof: " .. msg;
	else
		loc = ctx.toks[i].loc;
	end

	table.insert(ctx.errs, syntax_err.new(msg, loc));
end

local function syntax_loc(ctx, i)
	if i > #ctx.toks then
		return ctx.toks[#ctx.toks].loc;
	else
		return ctx.toks[i].loc;
	end
end

local parse_stm, parse_stm_list;
local parse_exp, parse_exp_list;

--- @param ctx syntax.ctx
local function scope_begin(ctx)
	ctx.scope = {
		parent = ctx.scope,
		gotos = ctx.scope.gotos,
		labels = ctx.scope.labels,
		vars = ctx.scope.vars,
	};
end
--- @param ctx syntax.ctx
local function scope_end(ctx)
	local res = ctx.scope;
	ctx.scope = ctx.scope.parent;
	return res;
end
--- @param ctx syntax.ctx
--- @param name string
local function scope_declare(ctx, loc, name)
	local res = { type = "name", loc = loc, name = name, global = false } --[[@as node.name]];
	ctx.scope.vars[name] = res;
	return res;
end
--- @param ctx syntax.ctx
--- @param name string
local function scope_lookup(ctx, name)
	if ctx.scope.vars[name] then
		return ctx.scope.vars[name];
	end
	if not ctx.glob.vars[name] then
		local var = { type = "name", loc = nil, name = name, global = true } --[[@as node.name]];
		ctx.glob.vars[name] = var;
		return var;
	end

	return ctx.glob.vars[name];
end

--- @param ctx syntax.ctx
--- @param i integer
local function parse_id(ctx, i)
	if ctx.toks[i].type ~= "id" then return i end
	if banned_ids[ctx.toks[i].val] then return i end
	return i + 1, ctx.toks[i].val --[[@as string]];
end
--- @param ctx syntax.ctx
--- @param i integer
--- @param op string
local function parse_op(ctx, i, op)
	if ctx.toks[i].type == "id" then
		if op == ctx.toks[i].val then return i + 1, op end
	elseif ctx.toks[i].type == "op" then
		if ctx.toks[i].val:sub(1, #op) == op then return i + #op, op end
	end

	return i;
end
--- @generic T
--- @param ctx syntax.ctx
--- @param i integer
--- @param map table<string, T>
--- @return integer, T?
local function parse_op_map(ctx, i, map)
	if ctx.toks[i].type == "id" then
		local op = map[ctx.toks[i].val];
		if op then return i + 1, op end
	end

	if ctx.toks[i].type == "op" then
		for j = #ctx.toks[i].val, 1, -1 do
			local curr = ctx.toks[i].val:sub(1, j);
			if map[curr] then return i + #curr, map[curr] end
		end
	end

	return i;
end

local function parse_name_list(ctx, i)
	local j = i;
	--- @type node.name[]
	local res = {};

	while true do
		local name, ok;
		j, name = parse_id(ctx, j);
		if not name then
			if #res == 0 then return i end
			syntax_error(ctx, j, "expected identifier a");
			break;
		end

		table.insert(res, scope_declare(ctx, syntax_loc(ctx, j), name));

		j, ok = parse_op(ctx, j, ",");
		if not ok then break end
	end

	return j, res;
end

--- @param ctx syntax.ctx
local function finish_labels(ctx)
	for gt, gt_name in pairs(ctx.scope.gotos) do
		local target = ctx.scope.labels[gt_name];
		if target then
			gt.target = target;
		else
			table.insert(ctx.errs, syntax_err.new("no visible label '" .. gt_name .. "'", gt.loc));
		end
	end
end

--- @param init_arg? string
local function parse_func_body(ctx, i, def_start, init_arg, no_args)
	local j = i;
	local args = {};
	local first = false;
	local var = false;
	local body, ok;

	scope_begin(ctx);
	ctx.scope.gotos = {};
	ctx.scope.labels = {};

	if init_arg then
		table.insert(args, scope_declare(ctx, syntax_loc(ctx, j), init_arg));
	end

	if not no_args then
		j, ok = parse_op(ctx, j, "(");
		if not ok then syntax_error(ctx, j, "expected open paren") end

		j, ok = parse_op(ctx, j, ")");
		if not ok then
			while true do
				local id;
				j, id = parse_id(ctx, j);
				if id then
					table.insert(args, scope_declare(ctx, syntax_loc(ctx, j), id));
					first = true;

					j, ok = parse_op_map(ctx, j, { [")"] = ")", [","] = "," });

					if ok == ")" then
						break;
					elseif ok ~= "," then
						syntax_error(ctx, j, "expected ',' or ')'");
					end
				else
					j, ok = parse_op(ctx, j, "...");
					if ok then
						var = true;
						first = true;

						j, ok = parse_op_map(ctx, j, { [")"] = ")", [","] = "," });

						if ok == ")" then
							break;
						elseif ok == "," then
							syntax_error(ctx, j, "no arguments allowed after '...'");
						else
							syntax_error(ctx, j, "expected ')'");
						end
					elseif first then
						syntax_error(ctx, j, "expected identifier, '...' or ')'");
						break;
					else
						syntax_error(ctx, j, "expected identifier or '...'");
						break;
					end
				end
			end
		end
	else
		var = true;
	end

	j, body = parse_stm_list(ctx, j, "'end'", { ["end"] = true });

	finish_labels(ctx);
	scope_end(ctx);

	return j, { type = "func", loc = def_start, def_end = syntax_loc(ctx, j - 1), args = args, var = var, body = body } --[[@as node.func]];
end

------------ EXPRESSIONS ------------

local function parse_exp_func(ctx, i)
	local j = i;
	local ok, res;

	j, ok = parse_op_map(ctx, j, { ["function"] = "function", ["begin"] = "begin" })

	if ok == "function" then
		j, res = parse_func_body(ctx, j, syntax_loc(ctx, j));
		if not res then syntax_error(ctx, j, "expected function body") end
		return j, res;
	end

	if ok == "begin" then
		j, res = parse_func_body(ctx, j, syntax_loc(ctx, j), nil, true);
		if not res then syntax_error(ctx, j, "expected statement list") end
		return j, res;
	end

	return i;
end
local function parse_exp_table_simple_key(ctx, i, keys, values)
	local j = i;
	local id, val, ok;

	j, id = parse_id(ctx, j);
	if not id then return i end

	j, ok = parse_op(ctx, j, "=");
	if not ok then return i end

	j, val = parse_exp(ctx, j);
	if not val then
		syntax_error(ctx, j, "expected expression");
		val = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
	end

	table.insert(keys, { type = "str", loc = syntax_loc(ctx, i), val = id } --[[@as node.str]]);
	table.insert(values, val);

	return j, true;
end
local function parse_exp_table(ctx, i)
	local j = i;

	local keys = {};
	local vals = {};
	local array = {};

	local key, val, ok;

	j, ok = parse_op(ctx, j, "{");
	if not ok then return i end

	while true do
		j, ok = parse_op(ctx, j, "}");
		if ok then break end

		j, ok = parse_exp_table_simple_key(ctx, j, keys, vals);
		if not ok then
			j, ok = parse_op(ctx, j, "[");
			if ok then
				j, key = parse_exp(ctx, j);
				if not key then
					syntax_error(ctx, j, "expected expression");
					key = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
				end

				j, ok = parse_op(ctx, j, "]");
				if not ok then syntax_error(ctx, j, "expected ']'") end

				j, ok = parse_op(ctx, j, "=");
				if not ok then syntax_error(ctx, j, "expected '='") end

				j, val = parse_exp(ctx, j);
				if not val then
					syntax_error(ctx, j, "expected expression");
					val = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
				end

				table.insert(keys, key);
				table.insert(vals, val);
			else
				j, val = parse_exp(ctx, j);
				if val then
					table.insert(array, val);
				else
					syntax_error(ctx, j, "expected expression, identifier or '[''");
					break;
				end
			end
		end

		local any = false;
		local eof = false;

		while true do
			j, ok = parse_op_map(ctx, j, { [","] = ",", [";"] = ";", ["}"] = "}" });
			if ok == "}" then
				eof = true;
				break;
			elseif ok == "," or ok == ";" then
				any = true;
			else
				break;
			end
		end

		if eof then
			break;
		elseif not any then
			syntax_error(ctx, j, "expected ',', ';' or '}'");
		end
	end

	return j, { type = "table", loc = syntax_loc(ctx, i), keys = keys, vals = vals, arr = array } --[[@as node.table]];
end

--- @param i integer
local function parse_exp_call_suffix(ctx, i, prev)
	local j = i;
	local name, ok;
	local method = false;

	j, ok = parse_op(ctx, j, ":");
	if ok then
		method = true;

		j, name = parse_id(ctx, j);
		if not name then
			syntax_error(ctx, j, "expected method name");
			name = "<error>";
		end
	end

	local args = {};

	if ctx.toks[j].type == "str" then
		table.insert(args, { type = "str", loc = syntax_loc(ctx, j), val = ctx.toks[j].val --[[@as string]] } --[[@as node.str]]);
		j = j + 1;
	else
		j, ok = parse_op_map(ctx, j, { ["("] = "(", ["{"] = "{", ["begin"] = "begin" });
		if ok == "{" then
			local arg;
			j, arg = parse_exp_table(ctx, j - 1);
			table.insert(args, arg);
		elseif ok == "begin" then
			local arg;
			j, arg = parse_exp_func(ctx, j);
			table.insert(args, arg);
		elseif ok == "(" then
			j, ok = parse_op(ctx, j, ")");
			if not ok then
				while true do
					local exp;
					j, exp = parse_exp(ctx, j);
					if not exp then
						syntax_error(ctx, j, "expected expression or ')'");
						break;
					else
						table.insert(args, exp);
					end

					j, ok = parse_op_map(ctx, j, { [")"] = ")", [","] = "," });
					if ok == ")" then
						break;
					elseif ok ~= "," then
						syntax_error(ctx, j, "expected paren or comma");
					end
				end
			end
		elseif method then
			syntax_error(ctx, j, "expected '(', '{' or string literal");
		else
			return i;
		end
	end

	if method then
		return j, { type = "method", loc = syntax_loc(ctx, i), obj = prev, name = name, args = args } --[[@as node.method]];
	else
		return j, { type = "call", loc = syntax_loc(ctx, i), func = prev, args = args } --[[@as node.call]];
	end
end
--- @param i integer
local function parse_exp_index_suffix(ctx, i, prev)
	local j = i;

	local key, ok;

	j, ok = parse_op_map(ctx, j, { ["."] = ".", [".."] = "..", ["["] = "[" });
 	if ok == "." then
		local id;
		j, id = parse_id(ctx, j);
		if id then
			key = { type = "str", loc = syntax_loc(ctx, j), val = id } --[[@as node.str]];
		else
			syntax_error(ctx, j, "expected identifier b");
			key = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
		end
	elseif ok == "[" then
		j, key = parse_exp(ctx, j);
		if not key then
			syntax_error(ctx, j, "expected expression");
			key = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
		end

		j, ok = parse_op(ctx, j, "]");
		if not ok then syntax_error(ctx, j, "expected ']'") end
	else
		return i;
	end

	if key then
		return j, { type = "index", loc = syntax_loc(ctx, i), obj = prev, key = key } --[[@as node.index]];
	else
		return j, prev;
	end
end
--- @param i integer
local function parse_exp_prefix(ctx, i, no_call)
	local j = i;
	local res, ok, id;

	j, id = parse_id(ctx, j);
	if id then
		res = { type = "var", loc = syntax_loc(ctx, i), name = scope_lookup(ctx, id) } --[[@as node.var]];
	else
		j, ok = parse_op(ctx, j, "(");
		if ok then
			j, res = parse_exp(ctx, j);
			if not res then
				syntax_error(ctx, j, "expected expression");
				res = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
			end

			j, ok = parse_op(ctx, j, ")");
			if not ok then syntax_error(ctx, j, "expected ')'") end

			if res.type ~= "paren" then
				res = { type = "paren", loc = syntax_loc(ctx, i), val = res } --[[@as node.paren]];
			end
		else
			return i;
		end
	end

	while true do
		local new_call, new_index;

		if not no_call then
			j, new_call = parse_exp_call_suffix(ctx, j, res);
			if new_call then res = new_call end
		end

		j, new_index = parse_exp_index_suffix(ctx, j, res);
		if new_index then res = new_index end

		if not new_call and not new_index then break end
	end

	return j, res;
end
--- @param i integer
local function parse_exp_single(ctx, i)
	local j = i;
	local res, ok;

	j, ok = parse_op_map(ctx, j, {
		["..."] = "...",
		["true"] = "true",
		["false"] = "false",
		["nil"] = "nil",
		["function"] = "function",
		["begin"] = "begin",
		["{"] = "{",
	});
	if ok == "..." then
		return j, { type = "args", loc = syntax_loc(ctx, i) } --[[@as node.args]];
	elseif ok == "true" then
		return j, { type = "bool", loc = syntax_loc(ctx, i), val = true } --[[@as node.bool]];
	elseif ok == "false" then
		return j, { type = "bool", loc = syntax_loc(ctx, i), val = false } --[[@as node.bool]];
	elseif ok == "nil" then
		return j, { type = "nil", loc = syntax_loc(ctx, i) } --[[@as node.nil]];
	elseif ok == "function" or ok == "begin" then
		j, res = parse_func_body(ctx, j, syntax_loc(ctx, i), nil, ok == "begin");
		if not res then syntax_error(ctx, j, "expected function body") end
		return j, res;
	elseif ok == "{" then
		j, res = parse_exp_table(ctx, j - 1);
		if not res then syntax_error(ctx, j, "expected table constructor") end
		return j, res;
	end

	if ctx.toks[j].type == "int" then
		return j + 1, { type = "int", loc = syntax_loc(ctx, i), val = ctx.toks[j].val --[[@as integer]] } --[[@as node.int]];
	elseif ctx.toks[j].type == "fl" then
		return j + 1, { type = "fl", loc = syntax_loc(ctx, i), val = ctx.toks[j].val --[[@as number]] } --[[@as node.fl]];
	elseif ctx.toks[j].type == "str" then
		return j + 1, { type = "str", loc = syntax_loc(ctx, i), val = ctx.toks[j].val --[[@as string]] } --[[@as node.str]];
	end

	return parse_exp_prefix(ctx, j);
end

--- @return integer, node.exp?
local function parse_exp_part(ctx, i)
	local j = i;
	local prefix_ops = {};
	local res, ok;

	while true do
		j, ok = parse_op_map(ctx, j, un_op_map);
		if not ok then break end
		table.insert(prefix_ops, ok);
	end

	if #prefix_ops == 0 then
		return parse_exp_single(ctx, j);
	else
		j, res = parse_exp(ctx, j, node.ops.POW);
		if not res then
			syntax_error(ctx, j, "expected expression");
			res = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
		end

		for k = #prefix_ops, 1, -1 do
			res = { type = "op", loc = syntax_loc(ctx, i), op = prefix_ops[k], a = res } --[[@as node.op]];
		end

		return j, res;
	end
end

--- @param ctx syntax.ctx
--- @param i integer
--- @param a node.exp
--- @param max_op? integer
local function parse_exp_op(ctx, i, a, max_op)
	local j = i;

	local op;
	j, op = parse_op_map(ctx, j, bin_op_map);
	if not op then return i end

	if max_op and op > max_op then return i end
	if op == node.ops.POW or op == node.ops.CAT then
		max_op = op;
	else
		max_op = op - 1;
	end

	local b;
	j, b = parse_exp(ctx, j, max_op);
	if not b then
		syntax_error(ctx, j, "expected expression");
		b = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
	end

	return j, { type = "op", loc = syntax_loc(ctx, i), op = op, a = a, b = b } --[[@as node.op]];
end

--- @param ctx syntax.ctx
--- @param i integer
--- @param max_op? integer
--- @return integer
--- @return node.exp?
function parse_exp(ctx, i, max_op)
	local j = i;
	local res;

	j, res = parse_exp_part(ctx, j);
	if not res then return i end

	while true do
		local new;
		j, new = parse_exp_op(ctx, j, res, max_op);
		if not new then break end

		res = new;
	end

	return j, res;
end

--- @param ctx syntax.ctx
--- @param i integer
function parse_exp_list(ctx, i)
	local j = i;
	--- @type node.exp[]
	local res = {};
	local ok;

	while true do
		local exp;
		j, exp = parse_exp(ctx, j);
		if not exp then
			if #res == 0 then return i end
			syntax_error(ctx, j, "expected expression");
			break;
		end
		table.insert(res, exp);

		j, ok = parse_op(ctx, j, ",");
		if not ok then break end
	end

	return j, res;
end

------------ STATEMENTS ------------

--- @type table<string, fun(ctx: syntax.ctx, i: integer): integer, node.stm>
local map_stm_parsers = {
	["if"] = function (ctx, i)
		local j = i;

		local conds = {};
		local bodies = {};
		local default;
		local start_op = "if";
		local ok;

		while start_op ~= "end" do
			if start_op == "if" or start_op == "elseif" then
				local cond, body;

				j, cond = parse_exp(ctx, j);
				if not cond then
					syntax_error(ctx, j, "expected expression");
					cond = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
				end

				j, ok = parse_op(ctx, j, "then");
				if not ok then syntax_error(ctx, j, "expected 'then'") end

				scope_begin(ctx);
				j, body, start_op = parse_stm_list(ctx, j, "'elseif', 'else' or 'end'", { ["elseif"] = "elseif", ["else"] = "else", ["end"] = "end" });
				scope_end(ctx);

				table.insert(conds, cond);
				table.insert(bodies, body);
			elseif start_op == "else" then
				scope_begin(ctx);
				j, default, start_op = parse_stm_list(ctx, j, "'end'", { ["end"] = "end" });
				scope_end(ctx);
				if not default then syntax_error(ctx, j, "expected else body") end
				break;
			end
		end

		return j, { type = "if", loc = syntax_loc(ctx, i - 1), conds = conds, bodies = bodies, default = default } --[[@as node.if]];
	end,
	["while"] = function (ctx, i)
		local j = i;

		local cond, body, ok;

		j, cond = parse_exp(ctx, j);
		if not cond then
			syntax_error(ctx, j, "expected expression");
			cond = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
		end

		j, ok = parse_op(ctx, j, "do");
		if not ok then syntax_error(ctx, j, "expected 'do'") end

		scope_begin(ctx);
		j, body = parse_stm_list(ctx, j, "'end'", { ["end"] = "end" });
		scope_end(ctx);

		return j, { type = "while", loc = syntax_loc(ctx, i - 1), cond = cond, body = body } --[[@as node.while]];
	end,
	["repeat"] = function (ctx, i)
		local j = i;

		local cond, body;

		scope_begin(ctx);
		j, body = parse_stm_list(ctx, j, "'until'", { ["until"] = "until" });

		j, cond = parse_exp(ctx, j);
		if not cond then
			syntax_error(ctx, j, "expected expression");
			cond = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
		end
		scope_end(ctx);

		return j, { type = "repeat", loc = syntax_loc(ctx, i - 1), cond = cond, body = body } --[[@as node.repeat]];
	end,
	["for"] = function (ctx, i)
		local j = i;

		local names, values, body, ok, kind;

		scope_begin(ctx);
		j, names = parse_name_list(ctx, j);
		if not names then
			syntax_error(ctx, j, "expected identifier, then '=', or an identifier list, then 'in'");
			names = { { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]] };
		end

		j, kind = parse_op_map(ctx, j, { ["in"] = "for-in", ["="] = "for" });

		j, values = parse_exp_list(ctx, j);
		if not values then
			syntax_error(ctx, j, "expected value list");
			values = {};
		end

		if kind == "for" then
			if #names ~= 1 then
				syntax_error(ctx, j, "exactly one variable name must be specified before '='");
			end

			if #values < 2 then
				syntax_error(ctx, j, "too few values specified after '='");
			end
			if #values > 3 then
				syntax_error(ctx, j, "too many values specified after '='");
			end
		elseif kind ~= "for-in" then
			syntax_error(ctx, j, "expected '=' or 'in'");
		end

		j, ok = parse_op(ctx, j, "do");
		if not ok then syntax_error(ctx, j, "expected ',' or 'do'") end

		j, body = parse_stm_list(ctx, j, "'end'", { ["end"] = "end" });
		scope_end(ctx);

		if kind == "for-in" then
			return j, { type = "for_in", loc = syntax_loc(ctx, i - 1), names = names, values = values, body = body } --[[@as node.for_in]];
		else
			return j, { type = "for", loc = syntax_loc(ctx, i - 1), name = names[1], first = values[1], last = values[2], step = values[3], body = body } --[[@as node.for]];
		end
	end,
	["do"] = function (ctx, i)
		local j = i;
		local body;

		scope_begin(ctx);
		j, body = parse_stm_list(ctx, j, "'end'", { ["end"] = "end" });
		scope_end(ctx);

		return j, { type = "scope", loc = syntax_loc(ctx, i - 1), body = body } --[[@as node.scope]];
	end,
	["return"] = function (ctx, i)
		local j = i;

		local vals;
		j, vals = parse_exp_list(ctx, j);
		vals = vals or {};

		return j, { type = "return", loc = syntax_loc(ctx, i - 1), vals = vals } --[[@as node.return]];
	end,
	["break"] = function (ctx, i)
		return i, { type = "break", loc = syntax_loc(ctx, i - 1) } --[[@as node.break]];
	end,
	["continue"] = function (ctx, i)
		return i, { type = "continue", loc = syntax_loc(ctx, i - 1) } --[[@as node.continue]];
	end,
	["local"] = function (ctx, i)
		local j = i;
		local ok;

		j, ok = parse_op(ctx, j, "function");
		if ok then
			local id, name, func;
			local def_start = syntax_loc(ctx, i);

			j, id = parse_id(ctx, j);
			if id then
				name = scope_declare(ctx, syntax_loc(ctx, j), id);
			else
				syntax_error(ctx, j, "expected function name after 'local function'");
				name = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
			end

			j, func = parse_func_body(ctx, j, def_start);
			return j, { type = "decl", loc = syntax_loc(ctx, i - 1), pre = true, names = { name }, values = { func } } --[[@as node.decl]];
		end

		local names, values;

		j, names = parse_name_list(ctx, j);
		if not names then
			syntax_error(ctx, j, "expected name list");
			names = {};
		end

		j, ok = parse_op(ctx, j, "=");
		if ok then
			j, values = parse_exp_list(ctx, j);
			if not values then
				syntax_error(ctx, j, "expected value list");
				values = {};
			end
		end


		return j, { type = "decl", loc = syntax_loc(ctx, i - 1), pre = false, names = names, values = values } --[[@as node.decl]];
	end,
	["function"] = function (ctx, i)
		local j = i;
		local target, func, ok;

		j, target = parse_exp_prefix(ctx, j, true);
		if not target then
			syntax_error(ctx, j, "expected function assign target");
			target = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
		end

		local args;
		j, ok = parse_op(ctx, j, ":");
		if ok then
			local index_loc = ctx.toks[j].loc;
			args = "self";

			local name_loc = ctx.toks[j].loc;
			local name;
			j, name = parse_id(ctx, j);
			if not name then
				syntax_error(ctx, j, "expected identifier c");
				name = "<error>";
			end

			target = { type = "index", loc = index_loc, obj = target, key = { type = "str", loc = name_loc, val = name } --[[@as node.str]] } --[[@as node.index]];
		end

		--- @cast target node.assign_target
		j, func = parse_func_body(ctx, j, syntax_loc(ctx, i - 1), args);

		return j, { type = "assign", loc = syntax_loc(ctx, i - 1), targets = { target }, values = { func } } --[[@as node.assign]];
	end,

	["::"] = function (ctx, i)
		local j = i;

		local name, ok;

		j, name = parse_id(ctx, j);
		if not name then syntax_error(ctx, j, "expected label name") end

		j, ok = parse_op(ctx, j, "::");
		if not ok then syntax_error(ctx, j, "expected closing '::'") end

		if not name then return j, { type = "error", loc = syntax_loc(ctx, i) } --[[@as node.stm]] end

		local lbl = { type = "label", loc = syntax_loc(ctx, i), name = name } --[[@as node.label]];

		if ctx.scope.labels[name] then
			syntax_error(ctx, j, "label '" .. name .. "' already defined");
		else
			ctx.scope.labels[name] = lbl;
		end

		return j, lbl;
	end,
	["goto"] = function (ctx, i)
		local j = i;

		local name;
		j, name = parse_id(ctx, j);
		if not name then
			syntax_error(ctx, j, "expected goto target label name");
			return j, { type = "error", loc = syntax_loc(ctx, i) } --[[@as node.stm]];
		end

		if ctx.scope.labels[name] then
			return j, { type = "goto", loc = syntax_loc(ctx, i), target = ctx.scope.labels[name] } --[[@as node.goto]];
		else
			local gt = { type = "goto", loc = syntax_loc(ctx, i), target = nil } --[[@as node.goto]];
			ctx.scope.gotos[gt] = name;
			return j, gt;
		end
	end
};

--- @type table<string, integer>
local map_assign_ops = {
	["+="] = node.ops.ADD,
	["-="] = node.ops.SUB,
	["*="] = node.ops.MUL,
	["/="] = node.ops.DIV,
	["//="] = node.ops.IDIV,
	["%="] = node.ops.MOD,
	["&="] = node.ops.B_AND,
	["|="] = node.ops.B_OR,
	["^="] = node.ops.B_XOR,
	["<<="] = node.ops.B_SHL,
	[">>="] = node.ops.B_SHR,
};

local function finish_assign_values(ctx, i, targets)
	local j = i;
	local values;

	j, values = parse_exp_list(ctx, j);
	if not values then
		syntax_error(ctx, j, "expected value list");
		values = {};
	end

	return j, { type = "assign", loc = syntax_loc(ctx, i), targets = targets, values = values } --[[@as node.assign]];
end
local function finish_assign_targets(ctx, i, target)
	local j = i;

	--- @type node.assign_target[]
	local targets = { target };
	local ok;

	while true do
		j, target = parse_exp_prefix(ctx, j);
		if not target then
			syntax_error(ctx, j, "expected member expression or variable name");
			target = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
		end
		if target.type ~= "var" and target.type ~= "index" then
			syntax_error(ctx, j, "expected member expression or variable name");
		end

		table.insert(targets, target);

		j, ok = parse_op_map(ctx, j, { [","] = ",", ["="] = "=" });
		if ok == "=" then
			return finish_assign_values(ctx, j, targets);
		elseif ok ~= "," then
			syntax_error(ctx, j, "expected ',' or '='");
			return i;
		end
	end
end

--- @param ctx syntax.ctx
--- @param i integer
function parse_stm(ctx, i)
	local j = i;

	if not ctx.toks[i] then return i end

	local target, ok;
	local exp_i = j;

	j, ok = parse_op_map(ctx, j, map_stm_parsers);
	if ok then return ok(ctx, j) end

	j, target = parse_exp_prefix(ctx, j);
	if not target then return i end

	j, ok = parse_op_map(ctx, j, { ["="] = "=", [","] = "," });
	if ok then
		if target.type ~= "var" and target.type ~= "index" then
			syntax_error(ctx, exp_i, "expected assign target");
		end

		if ok == "=" then
			return finish_assign_values(ctx, j, { target --[[@as node.assign_target]] });
		else
			return finish_assign_targets(ctx, j, target --[[@as node.assign_target]]);
		end
	end

	j, ok = parse_op_map(ctx, j, map_assign_ops);
	if ok then
		local val;

		if target.type ~= "var" and target.type ~= "index" then
			syntax_error(ctx, exp_i, "expected assign target");
		end

		j, val = parse_exp(ctx, j);
		if not val then
			syntax_error(ctx, j, "expected value");
			val = { type = "error", loc = syntax_loc(ctx, j) } --[[@as node.error]];
		end

		return j, { type = "assign", loc = syntax_loc(ctx, i),
			targets = { target --[[@as node.assign_target]] },
			values = { { type = "op", loc = syntax_loc(ctx, i),
				op = ok,
				a = target,
				b = { type = "paren", loc = syntax_loc(ctx, i), val = val } --[[@as node.paren]],
			} --[[@as node.op]] },
		} --[[@as node.assign]];
	end

	if target.type ~= "call" and target.type ~= "method" then
		syntax_error(ctx, exp_i, "unexpected standalone non-call expression");
	end

	return j, target;
end

--- @generic T
--- @param ctx syntax.ctx
--- @param i integer
--- @param eof_name string
--- @param eof_map? table<string, T>
--- @return integer
--- @return node.stm[]
--- @return T
function parse_stm_list(ctx, i, eof_name, eof_map)
	local j = i;
	local res = {};
	local ok;

	local last_bad = false;

	while true do
		repeat
			j, ok = parse_op(ctx, j, ";");
		until not ok;

		if ctx.toks[j].type == "eof" then
			if eof_map then syntax_error(ctx, j, "expected statement or " .. eof_name) end
			return j, res, nil;
		end

		if eof_map then
			j, ok = parse_op_map(ctx, j, eof_map);
			if ok then return j, res, ok end
		end

		if #res > 0 and res[#res].type == "return" then
			syntax_error(ctx, j, "expected " .. eof_name .. " after return");
		end

		local stm;
		j, stm = parse_stm(ctx, j);
		if not stm then
			if not last_bad then
				syntax_error(ctx, j, "bad syntax");
			end
			last_bad = true;
			j = j + 1;
		else
			last_bad = false;
		end

		table.insert(res, stm);
	end
end

--- @param src syntax.ctx | string
--- @param fname? string
--- @param strip? boolean
local function parse_stm_wrap(src, fname, strip)
	if type(src) == "string" then
		local toks = lex.parse(src, fname, strip);
		src = {
			toks = toks, errs = {},
			glob = { gotos = {}, labels = {}, vars = {} },
			scope = { gotos = {}, labels = {}, vars = {} }
		};
	end

	scope_begin(src);
	local i, res = parse_stm_list(src, 1, "end of file", nil);
	finish_labels(src);
	scope_end(src);

	if #src.errs > 0 then errors.throw(errors.aggr(src.errs)) end
	return res;
end
--- @param src syntax.ctx | string
--- @param fname? string
--- @param strip? boolean
local function parse_exp_wrap(src, fname, strip)
	if type(src) == "string" then
		local toks = lex.parse(src, fname, strip);
		src = {
			toks = toks, errs = {},
			glob = { gotos = {}, labels = {}, vars = {} },
			scope = { gotos = {}, labels = {}, vars = {} }
		};
	end

	local i, res = parse_exp(src, 1, nil);
	if i <= #src then
		table.insert(src.errs, { msg = "unexpected syntax", src[i].loc });
	end

	if #src.errs > 0 then errors.throw(errors.aggr(src.errs)) end
	return res;
end

return {
	parse_exp = parse_exp_wrap,
	parse = parse_stm_wrap,
};
