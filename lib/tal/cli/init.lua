local path = require "tal.os.path";
local argp = require "tal.argp";
local fs = require "tal.fs";

local bundle = require "tal.cli.bundle";
local mklua = require "tal.cli.mklua";
local compile = require "tal.cli.compile";

local readline;
local cli = {};

function cli.load_eval(src, name, env)
	local f, err = load("return " .. src, name, "t", env);
	if f == nil then
		f, err = load(src, name, "t", env);
	end

	return f, err;
end

function cli.repl(prefix, eot)
	readline = readline or require "nat.libedit";
	prefix = prefix or "";
	-- TODO: uncomment when libreadline is made concurrent
	-- assert(signal.on "INT");
	-- loop.fork(function ()
	-- 	for sig in signal.wait do
	-- 		print(sig);
	-- 		if sig == "INT" then
	-- 			exit(0);
	-- 		end
	-- 	end
	-- end);

	while true do
		local cont = true;

		local ok, err = spcall(function ()
			local src = "";
			local e;

			repeat
				local done = false;
				local f;

				local line = readline(src == "" and (prefix .. "> ") or "... ");
				if line == eot then
					cont = false;
					return;
				end
				if line == nil or src == "" and line == ".exit" then
					cont = false;
					return;
				elseif line == "" then
					break;
				end

				src = src .. "\n" .. line;
				f, e = cli.load_eval(src, "=<repl>");

				if f ~= nil then
					pprint(f());

					done = true;
				end
			until done;

			if e ~= nil then error(e) end

			return true;
		end);
		if not ok then eprint(err) end

		if not cont then return end
	end
end

function cli.run_mod(module, ...)
	if type(module) == "table" and module.main then
		return module.main(...);
	else
		return module(...);
	end
end

function cli.print_version()
	print(("TAL v%s Copyright (C) 2025-2026, and LGPL'd, by TopchetoEU"):format(_TAL));
	print "This program comes with ABSOLUTELY NO WARRANTY. This is free software, and you are welcome to redistribute it under certain conditions";

	local date = os.date "*t";
	if date.month == 12 and date.day == 25 then
		io.stderr:write "Merry Christmas!\n";
	elseif date.month == 12 and date.day == 22 then
		io.stderr:write "Happy birthday!\n";
	elseif date.month == 12 and date.day >= 20 and date.day <= 31 then
		io.stderr:write "Happy holidays!\n";
	elseif date.month == 2 and date.day == 4 and not im_sorry then
		local tag = require "tal.errors.traced_err".leaf_tag;

		error(setmetatable({
			errors = function (self) return { tag } end
		}, {
			__tostring = function () return  "Fuck you!" end
		}));
	end
end
function cli.print_help()
	print [[
Syntax 1: [...flags] [file ...args]
Options:
--require (-l) [name]: Requires the given package before execution, similar to "lua -l"
--help (-h): Shows this message
--version (-v): Shows the version
--eval (-e): Evaluates the rest of the arguments
--repl (-i): Enables interactive mode after all other tasks are done. Enters by default if no -e or file is specified
--module (-m) <name> ...args: `require`'s the specified module and calls it with the rest of the argv as arguments

Syntax 2: <tool> ...flags
Invokes any of the following built-in tools:
- mklua: Bundles a tal app to a C file
- bundle: More ergonomic mklua, bundles an app to an executable
- compile: Compiles each file in a source tree to a .ljc

]];
end

function cli.main(...)
	local argv = argp.new(...);

	local evals = {};
	local requires = {};

	local version = false;
	local repl = false;
	local any = false;

	local file = nil;
	local module = nil;
	local args;

	if ... == "bundle" then
		return bundle(select(2, ...));
	elseif ... == "mklua" then
		return mklua.main(select(2, ...));
	elseif ... == "compile" then
		return compile(select(2, ...));
	end

	for arg, isopt in argv:iter() do
		if isopt then
			if arg == "--eval" or arg == "-e" then
				table.insert(evals, argv:pop());
				any = true;
			elseif arg == "--require" or arg == "-l" then
				local val = argv:pop();

				local glob, name = val:match "^(.-)=(.*)$";
				if not glob then
					name = val;
					glob = val:match "[^.]+$" or val;
				end

				requires[name] = glob;
			elseif arg == "--help" or arg == "-h" then
				cli.print_version();
				cli.print_help();
				return;
			elseif arg == "--version" or arg == "-v" then
				version = true;
				any = true;
			elseif arg == "--repl" or arg == "-i" then
				repl = true;
				any = true;
			elseif arg == "--module" or arg == "-m" then
				module = argv:pop();
				args = { argv:poprest() };
				any = true;
			elseif arg == "--im-sorry" then
				_ENV.im_sorry = true;
			else
				error("unknown option " .. arg);
			end
		else
			file = path.parse(arg);
			args = { argv:poprest() };
			any = true;
		end
	end

	if not any then
		repl = true;
		version = true;
	end

	if version then
		cli.print_version();
	end

	for k, v in pairs(requires) do
		_G[v] = require(k);
	end

	for i = 1, #evals do
		assert(load(evals[i], "=<eval " .. i .. ">", "t"))();
	end

	if module then
		local mod = require(module);
		if type(mod) == "table" then
			if mod.__main then
				mod.__main(table.unpack(args));
			else
				mod.main(table.unpack(args));
			end
		else
			mod(table.unpack(args));
		end
	elseif file then
		local root = (file/".."):tostring();
		table.insert(package.roots, root);

		local src;

		if file == "-" then
			src = io.stdin:read "a";
		else
			src = fs.open(file):to_string();
		end


		assert(load(src, "@" .. tostring(file), "t"))(table.unpack(args));

		table.delete(package.roots, root);
	end

	io.stdout:flush();

	if repl then
		return cli.repl();
	end
end

return cli;
