-- Pre-compiler module: Don't use non-standard syntax

local buffer = require "string.buffer";
local syntax_err = require "tal.errors.syntax_err";
local loc = require "tal.errors.loc";
local errors = require "tal.errors";
local lexer = {};

local byte = string.byte;
local sub = string.sub;
local find = string.find;

local chars = {
	backtick = string.byte "`",
	tilde = string.byte "~",
	bang = string.byte "!",
	at = string.byte "@",
	hash = string.byte "#",
	dollar = string.byte "$",
	percent = string.byte "%",
	caret = string.byte "^",
	amp = string.byte "&",
	star = string.byte "*",
	paren_open = string.byte "(",
	paren_close = string.byte ")",
	dash = string.byte "-",
	underscore = string.byte "_",
	equals = string.byte "=",
	plus = string.byte "+",
	backslash = string.byte "\\",
	pipe = string.byte "|",
	semicolon = string.byte ";",
	colon = string.byte ":",
	quote = string.byte "'",
	dbquote = string.byte "\"",
	comma = string.byte ",",
	dot = string.byte ".",
	lt = string.byte "<",
	gt = string.byte ">",
	slash = string.byte "/",
	question = string.byte "?",
	bracket_open = string.byte "[",
	bracket_close = string.byte "]",
	brace_open = string.byte "{",
	brace_close = string.byte "}",

	newl = string.byte "\n",
	bad_newl = string.byte "\r",
	space = string.byte " ",
	tab = string.byte "\t",

	a = string.byte "a",
	b = string.byte "b",
	e = string.byte "e",
	f = string.byte "f",
	n = string.byte "n",
	r = string.byte "r",
	t = string.byte "t",
	v = string.byte "v",
	x = string.byte "x",
	u = string.byte "u",
	z = string.byte "z",

	A = string.byte "A",
	F = string.byte "F",
	Z = string.byte "Z",
	B = string.byte "B",
	X = string.byte "X",

	zero = string.byte "0",
	one = string.byte "1",
	nine = string.byte "9",
};

local operators = {
	"=", ":", ".", ",", ";",
	"(", ")", "[", "]", "{", "}",
	"...", "::",
	"//=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>=",
	"<<", ">>",
	"<=", ">=", ">", "<", "==", "!=", "~=",
	"||", "&&", "!",
	"..", "**", "//", "+", "-", "*", "/", "%", "#",
	"&", "|", "^", "~",
};

local op_map = {};
for _, op in ipairs(operators) do
	op_map[op] = true;
end

--- @param loc tal.errors.loc
--- @param msg string
local function error(loc, msg)
	errors.throw(syntax_err.new(msg, loc));
end

--- @class lex.ctx
--- @field src string
--- @field fname? string
--- @field row integer
--- @field col integer

--- @param ctx lex.ctx
local function curr_loc(ctx)
	return loc.new(ctx.row, ctx.col, ctx.fname);
end
--- @param ctx lex.ctx
--- @param i integer
--- @param j integer
--- @return integer
local function update_loc(ctx, i, j)
	if i == j then return j end
	assert(i < j, "parser went backwards " .. i .. " -> " .. j);

	local newlines = 0;
	local newline_i;

	while true do
		local f = find(ctx.src, "\n", i);
		if not f then break end
		if f >= j then break end

		newlines = newlines + 1;
		newline_i = f;
		i = f + 1;
	end

	if newline_i then
		ctx.row = ctx.row + newlines;
		ctx.col = j - newline_i;
	else
		ctx.col = ctx.col + j - i;
	end

	return j;
end
--- @param ctx lex.ctx
--- @param j integer
--- @return integer
local function update_loc_flat(ctx, i, j)
	assert(i <= j, "parser went backwards " .. i .. " -> " .. j);
	ctx.col = ctx.col + j - i;
	return j;
end

--- @class lex.str
--- @field loc tal.errors.loc
--- @field type "str"
--- @field val string

--- @class lex.int
--- @field loc tal.errors.loc
--- @field type "int"
--- @field val integer

--- @class lex.fl
--- @field loc tal.errors.loc
--- @field type "fl"
--- @field val number

--- @class lex.op
--- @field loc tal.errors.loc
--- @field type "op"
--- @field val string

--- @class lex.id
--- @field loc tal.errors.loc
--- @field type "id"
--- @field val string

--- @class lex.eof
--- @field loc tal.errors.loc
--- @field type "eof"

--- @alias tal.compiler.token lex.str | lex.int | lex.fl | lex.op | lex.id | lex.eof

--- @param i integer
--- @return integer, string?
local function parse_longlit(ctx, i)
	local j = i;

	local f, l = find(ctx.src, "^%[=*%[", j);
	if not f or not l then return i end
	j = update_loc_flat(ctx, j, l + 1);

	local eq = sub(ctx.src, f + 1, l - 1);

	local data_f = j;

	local f, l = find(ctx.src, "%]" .. eq .. "%]", j);
	if not f or not l then error(curr_loc(ctx), "unterminated long literal") end
	j = update_loc(ctx, j, l + 1);

	local data_l = f - 1;

	return j, sub(ctx.src, data_f, data_l);
end

--- @param i integer
--- @param max_n? integer
local function parse_hex(ctx, i, max_n)
	local j = i;
	local res = 0;
	local any = false;

	while j <= #ctx.src do
		local c = byte(ctx.src, j);
		if c >= chars.zero and c <= chars.nine then
			res = res * 16 + c - chars.zero;
			any = true;
		elseif c >= chars.a and c <= chars.f then
			res = res * 16 + c - chars.a + 10;
			any = true;
		elseif c >= chars.A and c <= chars.F then
			res = res * 16 + c - chars.A + 10;
			any = true;
		elseif c ~= chars.underscore then
			break;
		end

		j = j + 1;
		if max_n and j - i >= max_n then break end
	end

	if not any then return i end
	return update_loc_flat(ctx, i, j), res;
end
--- @param i integer
local function parse_dec(ctx, i)
	local j = i;
	local res = 0;
	local any = false;

	while j <= #ctx.src do
		local c = byte(ctx.src, j);
		if c >= chars.zero and c <= chars.nine then
			res = res * 10 + c - chars.zero;
			any = true;
		elseif c ~= chars.underscore then
			break;
		end

		j = j + 1;
	end

	if not any then return i end
	return update_loc_flat(ctx, i, j), res;
end
--- @param i integer
local function parse_fract(ctx, i)
	local j = i;
	local res = 0.;
	local any = false;
	local exp = 1;

	while j <= #ctx.src do
		local c = byte(ctx.src, j);
		if c >= chars.zero and c <= chars.nine then
			res = res * 10 + c - chars.zero;
			exp = exp * 10;
			any = true;
		elseif c ~= chars.underscore then
			break;
		end

		j = j + 1;
	end

	if not any then return i end
	return update_loc_flat(ctx, i, j), res / exp;
end
--- @param i integer
local function parse_bin(ctx, i)
	local j = i;
	local res = 0;
	local any = false;

	while j <= #ctx.src do
		local c = byte(ctx.src, j);
		if c == chars.zero or c == chars.one then
			res = res * 2 + c - chars.zero;
			any = true;
		elseif c ~= chars.underscore then
			break;
		end

		j = j + 1;
	end

	if not any then return i end
	return update_loc_flat(ctx, i, j), res;
end

--- @param i integer
local function parse_escape_char(ctx, i, buff)
	if i > #ctx.src then error(curr_loc(ctx), "unterminated string literal") end
	if byte(ctx.src, i) == chars.a then
		buff:put "\a";
		return update_loc_flat(ctx, i, i + 1);
	elseif byte(ctx.src, i) == chars.b then
		buff:put "\b";
		return update_loc_flat(ctx, i, i + 1);
	elseif byte(ctx.src, i) == chars.f then
		buff:put "\f";
		return update_loc_flat(ctx, i, i + 1);
	elseif byte(ctx.src, i) == chars.n then
		buff:put "\n";
		return update_loc_flat(ctx, i, i + 1);
	elseif byte(ctx.src, i) == chars.r then
		buff:put "\r";
		return update_loc_flat(ctx, i, i + 1);
	elseif byte(ctx.src, i) == chars.t then
		buff:put "\t";
		return update_loc_flat(ctx, i, i + 1);
	elseif byte(ctx.src, i) == chars.v then
		buff:put "\v";
		return update_loc_flat(ctx, i, i + 1);
	elseif byte(ctx.src, i) == chars.quote then
		buff:put "\'";
		return update_loc_flat(ctx, i, i + 1);
	elseif byte(ctx.src, i) == chars.dbquote then
		buff:put "\"";
		return update_loc_flat(ctx, i, i + 1);
	elseif byte(ctx.src, i) == chars.backslash then
		buff:put "\\";
		return update_loc_flat(ctx, i, i + 1);
	elseif byte(ctx.src, i) == chars.x then
		local j, val = parse_hex(ctx, i + 1, 2);
		if not val then error(curr_loc(ctx), "invalid \\x escape sequence") end

		buff:put(string.char(val));
		return update_loc_flat(ctx, i, j);
	elseif byte(ctx.src, i) == chars.u then
		local j = update_loc_flat(ctx, i, i + 1);

		if byte(ctx.src, j) ~= chars.brace_open then error(curr_loc(ctx), "expected '{'") end
		j = update_loc_flat(ctx, j, j + 1);

		local j, val = parse_hex(ctx, j);
		if not val then error(curr_loc(ctx), "expected a hex number") end

		if byte(ctx.src, j) ~= chars.brace_close then error(curr_loc(ctx), "expected '}'") end
		j = update_loc_flat(ctx, j, j + 1);

		if val < 128 then
			buff:put(string.char(val));
			return j;
		end

		error(curr_loc(ctx), "unicode escape sequences not supported yet");
		-- return j, utf8.char(tonumber(val, 16));
	elseif byte(ctx.src, i) >= chars.zero and byte(ctx.src, i) <= chars.nine then
		local j, val = parse_dec(ctx, i);
		assert(val);

		if val >= 256 then error(curr_loc(ctx), "decimal escape too large") end
		buff:put(string.char(val));
		return j;
	elseif byte(ctx.src, i) == chars.z then
		local j = i;
		while find(ctx.src, "^%s", j) do
			if byte(ctx.src, j) == chars.newl then
				ctx.row = ctx.row + 1;
				ctx.col = 1;
			else
				ctx.col = ctx.col + 1;
			end
			j = j + 1;
		end
		return j;
	else
		error(curr_loc(ctx), "illegal escape sequence in string");
	end
end
--- @param i integer
local function parse_string(ctx, i)
	local ll_i, ll = parse_longlit(ctx, i);
	if ll then return ll_i, ll end

	local quote = byte(ctx.src, i);
	if quote ~= chars.quote and quote ~= chars.dbquote then
		return i;
	end
	local j = update_loc_flat(ctx, i, i + 1);

	local res = buffer.new();

	while true do
		local f = find(ctx.src, "[\\\n\"\']", j);
		if not f then error(curr_loc(ctx), "unterminated string literal") end

		res:put(sub(ctx.src, j, f - 1));
		j = update_loc_flat(ctx, j, f);

		if byte(ctx.src, f) == quote then
			j = update_loc_flat(ctx, j, f + 1);
			return j, res:tostring();
		elseif byte(ctx.src, f) == chars.backslash then
			j = parse_escape_char(ctx, f + 1, res);
		elseif byte(ctx.src, f) == chars.newl then
			error(curr_loc(ctx), "illegal newline in string literal");
		else
			res:put(sub(ctx.src, f, f));
			j = update_loc_flat(ctx, j, f + 1);
		end
	end
end
--- @param i integer
local function parse_number(ctx, i)
	local j = i;

	if byte(ctx.src, j) == chars.zero then
		if byte(ctx.src, j + 1) == chars.x or byte(ctx.src, j + 1) == chars.X then
			j = update_loc_flat(ctx, j, j + 2);
			local j, hex = parse_hex(ctx, j);
			if not hex then error(curr_loc(ctx), "expected a hex number") end

			return j, "int", hex;
		end

		if byte(ctx.src, j + 1) == chars.b or byte(ctx.src, j + 1) == chars.B then
			j = update_loc_flat(ctx, j, j + 2);
			local j, hex = parse_bin(ctx, j);
			if not hex then error(curr_loc(ctx), "expected a binary number") end

			return j, "int", hex;
		end
	end

	local whole, fract, e, e_neg;

	j, whole = parse_dec(ctx, j);

	if byte(ctx.src, j) == chars.dot then
		j = update_loc_flat(ctx, j, j + 1);
		j, fract = parse_fract(ctx, j);
	end

	if j <= #ctx.src and (whole or fract) and byte(ctx.src, j) == chars.e then
		j = update_loc_flat(ctx, j, j + 1);

		if byte(ctx.src, j) == chars.plus then
			j = update_loc_flat(ctx, j, j + 1);
		elseif byte(ctx.src, j) == chars.dash then
			j = update_loc_flat(ctx, j, j + 1);
			e_neg = true;
		end

		j, e = parse_dec(ctx, j);
		if not e then error(curr_loc(ctx), "malformed number") end
	end

	if not whole and not fract then
		ctx.col = ctx.col + i - j;
		return i;
	end

	local res = (whole or 0) + (fract or 0);
	local exp = 1;
	local a = 10;

	if e then
		while e > 0 do
			if e % 2 == 1 then
				exp = exp * a;
			end
			a = a * 10;
			e = math.floor(e / 2);
		end
	end

	if e_neg then
		res = res / exp;
	else
		res = res * exp;
	end

	if not fract and not e_neg then
		return j, "int", res;
	else
		return j, "fl", res;
	end
end
--- @param i integer
local function parse_id(ctx, i)
	local _, l = find(ctx.src, "^[a-zA-Z_][a-zA-Z_0-9]*", i);
	if not l then return i end

	return update_loc_flat(ctx, i, l + 1), sub(ctx.src, i, l);
end
--- @param i integer
local function parse_op(ctx, i)
	local res;
	local j = i;

	while j <= #ctx.src do
		local new_res = sub(ctx.src, i, j);
		if not op_map[new_res] then break end

		j = j + 1;
		res = new_res;
	end

	if not res then return i end
	return update_loc_flat(ctx, i, i + #res), res;
end

--- @param ctx lex.ctx
--- @param i integer
--- @return integer
local function skip_white(ctx, i)
	while true do
		local _, l = find(ctx.src, "^[ \t\r]*", i);
		if l then i = update_loc_flat(ctx, i, l + 1) end

		if byte(ctx.src, i) == chars.newl then
			ctx.row = ctx.row + 1;
			ctx.col = 1;
			i = i + 1;
		elseif find(ctx.src, "^%-%-%[=*%[", i) then
			i = parse_longlit(ctx, i + 2);
		elseif find(ctx.src, "^%-%-", i) then
			local _, l = find(ctx.src, "^[^\n]*", i + 2);
			i = update_loc_flat(ctx, i, (l or #ctx.src) + 1);
		else
			return i;
		end
	end
end

--- @return integer, tal.compiler.token
local function parse_one(ctx, i)
	local val, kind;

	i, val = parse_string(ctx, i);
	if val then return i, { type = "str", val = val } end

	i, kind, val = parse_number(ctx, i);
	if val then return i, { type = kind, val = val } end

	i, val = parse_id(ctx, i);
	if val then return i, { type = "id", val = val } end

	i, val = parse_op(ctx, i);
	if val then return i, { type = "op", val = val } end

	error(curr_loc(ctx), "unknown syntax");
end

--- @param src string
--- @param fname? string
--- @param strip? boolean
--- @return tal.compiler.token[]
function lexer.parse(src, fname, strip)
	--- @type lex.ctx
	local ctx = { n = #src, src = src, fname = fname, row = 1, col = 1 };
	local res = {};
	local i = 0;

	if sub(ctx.src, 1, 2) == "#!" then
		local _, l = find(ctx.src, "^[^\n]*", 1);
		i = l + 1 or #ctx.src + 1;
	end

	while true do
		i = skip_white(ctx, i);
		if i > #ctx.src then break end

		local val;
		local loc = curr_loc(ctx);
		i, val = parse_one(ctx, i);
		val.loc = loc;
		table.insert(res, val);

		if val.type == "op" then
			for j = 2, #val.val do
				table.insert(res, { type = "op", val = sub(val.val, j, -1), loc = loc });
			end
		end

	end

	table.insert(res, { type = "eof", loc = curr_loc(ctx) });

	return res;
end

lexer.parse_number = parse_number;
lexer.parse_string = parse_string;

return lexer;
