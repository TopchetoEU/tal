local argp = require "tal.argp"
local fs   = require "tal.fs"

local help_msg = [[tal compile by TopchetoEU

Compiles each .lua file in a source tree to a corresponding .ljc file.
This may either be used to ship stripped bytecode or to prebuild a folder,
for efficiency's sake.

Syntax: ...options ...src[:dst]
--help (-h): Shows this message
--debug (-g): Doesn't strip debug info
<src>: Emits a .ljc file for each .lua file in the source tree (works for a .lua file passed too)
<src:dst>: Emits a .ljc file in `dst` for each file in `src`. If `src` is a file, just emits the bytecode in `dst`
]];

--- @param src string
--- @param dst? string
local function compile(src, dst, strip)
	if fs.stat(src).type == "dir" then
		dst = dst or src;

		for child, stat in fs.recursedir(src) do
			if stat.type == "dir" then
				fs.mkdirs(dst/child, "775");
			elseif child:find "%.lua$" then
				compile(src/child, dst/child:gsub("%.lua$", ".ljc"), strip);
			end
		end
	else
		if not dst then
			dst = (src:match "^(.*)%.lua$" or src) .. ".ljc";
		end

		local func = assert(loadfile(src));
		local bc = string.dump(func, strip);
		fs.open(dst, "wct", "664"):to_text():pipe(bc, true);
	end
end

return function (...)
	local argv = argp.new(...);

	--- @type { src: string, dst?: string}[]
	local pairs = {};
	local debug = false;

	for arg, isopt in argv:iter() do
		if isopt then
			if arg == "--help" or arg == "-h" then
				return print(help_msg);
			elseif arg == "--debug" or arg == "-g" then
				debug = true;
			else
				error("unknown option " .. arg);
			end
		else
			local src, dst = arg:match "^(.-):(.-)$";
			if src then
				table.insert(pairs, { src = src, dst = dst });
			else
				table.insert(pairs, { src = src });
			end
		end
	end

	if #pairs == 0 then return print(help_msg) end

	for _, pair in ipairs(pairs) do
		compile(pair.src, pair.dst or pair.src, not debug);
	end
end
