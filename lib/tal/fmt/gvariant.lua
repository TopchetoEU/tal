local romem = require "tal.str.romem";

local function alignof(i, n)
	return math.ceil((i - 1) / n) * n + 1;
end

--- @param buf tal.str
--- @param s integer
--- @param e integer
--- @param i integer
local function read_offset(buf, s, e, i)
	if e - s + 1 < 256 then
		local res = buf:at(e - 1 + 1):read_u8();
		return res;
	elseif e - s + 1 < 65536 then
		local res = buf:at(e - i * 2 + 1):read_u16();
		return res;
	else
		local res = buf:at(e - i * 4 + 1):read_u32();
		return res;
	end
end
--- @param s integer
--- @param e integer
local function get_offset_size(s, e)
	if e - s + 1 < 256 then
		return 1;
	elseif e - s + 1 < 65536 then
		return 2;
	else
		return 4;
	end
end

--- @param fmt string
--- @param fmt_i integer
--- @return integer fmt_i
--- @return integer align
--- @return integer? size
local function parse_fmt(fmt, fmt_i)
	local c = fmt:at(fmt_i);

	if c == "b" then
		return fmt_i + 1, 1, 1;
	elseif c == "y" then
		return fmt_i + 1, 1, 1;
	elseif c == "n" then
		return fmt_i + 1, 2, 2;
	elseif c == "q" then
		return fmt_i + 1, 2, 2;
	elseif c == "i" then
		return fmt_i + 1, 4, 4;
	elseif c == "u" then
		return fmt_i + 1, 4, 4;
	elseif c == "x" then
		return fmt_i + 1, 8, 8;
	elseif c == "t" then
		return fmt_i + 1, 8, 8;
	elseif c == "d" then
		return fmt_i + 1, 8, 8;
	elseif c == "s" or c == "o" or c == "g" then
		return fmt_i + 1, 1;
	elseif c == "r" then
		return fmt_i + 1, 1;
	elseif c == "v" then
		return fmt_i + 1, 8;
	elseif c == "m" or c == "a" or c == "l" then
		local inner_align;
		fmt_i, inner_align = parse_fmt(fmt, fmt_i + 1);
		return fmt_i, inner_align;
	elseif c == "{" or c == "(" then
		fmt_i += 1;
		--- @type integer?
		local size = 0;
		local align = 1;

		while true do
			if c == "{" and fmt:at(fmt_i) == "}" then break end
			if c == "(" and fmt:at(fmt_i) == ")" then break end

			if fmt:at(fmt_i) == "$" then
				fmt_i = fmt:match("^%$.-:()", fmt_i);
				assert(fmt_i, "malformed gvariant format");
			end

			local inner_align, inner_size;
			fmt_i, inner_align, inner_size = parse_fmt(fmt, fmt_i);

			if not inner_size then
				size = nil;
			else
				size = alignof(inner_size + 1, inner_align) - 1 + inner_size;
			end

			if align < inner_align then align = inner_align end
		end

		fmt_i += 1;

		return fmt_i, align, size;
	else
		error "malformed gvariant format";
	end
end

--- @param fmt string
--- @param fmt_i integer
--- @param str tal.str
--- @param s integer
--- @param e integer
--- @return integer fmt_i
--- @return any? data
local function read_fmt(fmt, fmt_i, str, s, e)
	local c = fmt:at(fmt_i);

	if c == "b" then
		return fmt_i + 1, str:at(s):readbyte() == 1;
	elseif c == "y" then
		return fmt_i + 1, str:at(s):read_u8();
	elseif c == "n" then
		return fmt_i + 1, str:at(s):read_i16();
	elseif c == "q" then
		return fmt_i + 1, str:at(s):read_u16();
	elseif c == "i" then
		return fmt_i + 1, str:at(s):read_i32();
	elseif c == "u" then
		return fmt_i + 1, str:at(s):read_u32();
	elseif c == "x" then
		return fmt_i + 1, str:at(s):read_i64();
	elseif c == "t" then
		return fmt_i + 1, str:at(s):read_u64();
	elseif c == "d" then
		return fmt_i + 1, str:at(s):read_f64();
	elseif c == "s" or c == "o" or c == "g" then
		return fmt_i + 1, str:at(s):to_text():read(e - s) --[[@as string]];
	elseif c == "r" then
		return fmt_i + 1, (str
			:at(s):to_text():read(e - s + 1) --[[@as string]]
			:gsub(".", function (c) return ("%02x"):format(string.byte(c)) end)
		);
	elseif c == "v" then
		local format = str:at(s):to_text():read(e - s + 1) --[[@as string]]:match "%z([^%z]+)$";
		local _, res = read_fmt(format, 1, str, s, e - 1 - #format);
		return fmt_i + 1, res;
	elseif c == "m" then
		local fmt_j, inner_align, inner_size = parse_fmt(fmt, fmt_i);

		if s > e then return fmt_j, nil end

		s = alignof(s, inner_align);
		if not inner_size then
			e -= 1;
		end

		return read_fmt(fmt, fmt_i, str, s, e);
	elseif c == "a" then
		fmt_i += 1;
		c = fmt:at(fmt_i);

		if c == "y" then return fmt_i + 1, str:at(s):to_text():read(e - s + 1) end

		local fmt_j, inner_align, inner_size = parse_fmt(fmt, fmt_i);

		s = alignof(s, inner_align);

		if s > e then
			return fmt_j, {};
		end

		local n;

		if inner_size then
			n = (e - s + 1) / inner_size;
		else
			local offset_size = get_offset_size(s, e);
			n = ((e - s + 1) - read_offset(str, s, e, 1)) / offset_size;
		end
		local curr_s = s;

		assert(not (n % 1 > 0), "offset calculation error");
		assert(n > 0, "negative array length");
		n = math.floor(n);

		local res = {};
		for i = 1, n do
			local curr_e;

			if inner_size then
				curr_e = s + (i - 1) * inner_size;
			else
				curr_e = s + read_offset(str, s, e, n - i + 1) - 1;
			end
			curr_s = alignof(curr_s, inner_align);

			if c == "{" then
				local _, tuple = read_fmt(fmt, fmt_i, str, curr_s, curr_e);
				res[tuple[1]] = tuple[2];
			else
				local _, v = read_fmt(fmt, fmt_i, str, curr_s, curr_e);
				res[i] = v;
			end

			curr_s = curr_e + 1;
		end

		return fmt_j, res;
	elseif c == "(" or c == "{" then
		local fmt_j, align = parse_fmt(fmt, fmt_i);
		if s > e then return fmt_j, {} end

		fmt_i += 1;

		s = alignof(s, align);

		local offset_size = get_offset_size(s, e);

		local res = {};
		local curr_s = s;

		local offset_i = 0;

		while true do
			if c == "(" and fmt:at(fmt_i) == ")" then break end
			if c == "{" and fmt:at(fmt_i) == "}" then break end

			local name = #res + 1;

			if fmt:at(fmt_i) == "$" then
				fmt_i += 1;
				name = fmt:match("^(.-):", fmt_i);
				assert(name, "invalid gvariant syntax");
				fmt_i += #name + 1;
			end

			local fmt_j, inner_align, inner_size = parse_fmt(fmt, fmt_i);

			curr_s = alignof(curr_s, inner_align);
			local curr_e;

			if inner_size then
				curr_e = curr_s + inner_size - 1;
			elseif fmt:at(fmt_j):find "[)}]" then
				curr_e = e - offset_size * offset_i;
			else
				offset_i += 1;
				curr_e = s + read_offset(str, s, e, offset_i) - 1;
			end

			assert(curr_e - curr_s + 1 >= 0, "negative length segment");

			local fmt_j, val = read_fmt(fmt, fmt_i, str, curr_s, curr_e);
			res[name] = val;

			curr_s = curr_e + 1;
			fmt_i = fmt_j;
		end

		fmt_i += 1;

		return fmt_i, res;
	else
		error "malformed gvariant format";
	end
end

--- @param fmt string
--- @param buf string
return function (fmt, buf)
	local _, res = read_fmt("(" .. fmt:gsub("[%s,]", "") .. ")", 1, romem.new(buf), 1, #buf);
	return res;
end
