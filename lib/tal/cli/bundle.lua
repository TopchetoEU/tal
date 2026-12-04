local argp = require "tal.argp";
local mklua = require "tal.cli.mklua";
local proc = require "tal.os.proc";
local ffi = require "ffi";
local path_err = require "tal.package.path_err";

local help_msg = [[tal bundle by TopchetoEU

Generates a C program, a bundle of a lua module + its dependencies, and optionally compiles it to an executable

Flags:

<entry> - the name of a lua module to be bundled

--bootstrap <module> - specifies a module that starts tal. Defaults to "tal.cli._mklua_entry", change this only if you know what you're doing

Modes:
--gen (-G) - generate a single bundle that executes the entry
	--lib-cmd (-S) ... - specifies the arguments, used to include a static library, `%` will be replaced by the argument. Defaults to ["%"]
	--compile-cmd (-C) ... - specifies the rest of the arguments as a compiler, to be used to produce the executable.
		The static libraries, used by the lua module will be templated into the argument list using --lib-cmd
		The contents of the generated C file will be piped in stdin
	--compiler (-c) <name> - sets compile-cmd to a preexisting compile command preset:
		- gcc - A gcc-like command (uses cc for clang compat)
		- msvc - An msvc-like command. Not tested, not recommended
		If --output is specified in conjunction with this, it will translate to an output flag for the compile command.
	--output (-o) <file> - specifies the file to which the C source should be written
	--debug (-g) - includes debug data in the resulting executable
--deps (-D) - output a list of files, required to build the program
--libs (-L) - output a list of ffi libraries, required to build the program

Variadic lists:
<arg> - an argument to be appended to the variadic list
--stop (-s) - ends the variadic list. If not included, the whole remainder of argv will be consumed
--escape (-e) <arg> - treats the next argument as a literal argument. Useful when escaping `-s` and `-e` args
--escape-all (-E) <args...> - consumes the rest of the argv as literal arguments, ignoring `-s`, `-e` and `-E`
]]

return function (...)
	local argv = argp.new(...);

	local mode = "gen";
	local bootstrap = "tal.cli._mklua_entry";
	local compiler_cmd;
	local lib_cmd = { "%" };
	local output;
	local debug = false;
	local entry;

	local function read_cmdline(res)
		for arg, isopt in argv:iter() do
			if isopt and (arg == "--stop" or arg == "-s") then
				break;
			elseif isopt and (arg == "--escape" or arg == "-e") then
				table.insert(res, argv:pop());
			elseif isopt and (arg == "--escape-all" or arg == "-E") then
				table.insertall(res, { argv:poprest() });
			else
				table.insert(res, arg);
			end
		end

		return res;
	end

	for arg, isopt in argv:iter() do
		if isopt then
			if arg == "--help" or arg == "-h" then
				print(help_msg);
				return;

			elseif arg == "--gen" or arg == "-G" then
				mode = "gen";
			elseif arg == "--deps" or arg == "-D" then
				mode = "deps";
			elseif arg == "--libs" or arg == "-L" then
				mode = "libs";

			elseif arg == "--debug" or arg == "-g" then
				debug = true;
			elseif arg == "--output" or arg == "-o" then
				output = argv:pop();
			elseif arg == "--bootstrap" then
				bootstrap = argv:pop();

			elseif arg == "--compiler" or arg == "-c" then
				local compiler = argv:pop();
				if compiler == "gcc" then
					compiler_cmd = { "cc", "-x", "c", "-", "-x", "none", "-lm" };
					lib_cmd = { "%" };

					if output then
						table.insert(compiler_cmd, "-o");
						table.insert(compiler_cmd, output);
					end
					if debug then
						table.insert(compiler_cmd, "-g");
					end
				elseif compiler == "mscv" then
					compiler_cmd = { "cl", "/Tc", "-" };
					lib_cmd = { "%" };

					if output then
						table.insert(compiler_cmd, "/Fe:" .. output);
					end
				else
					error "invalid or unsupported compiler type";
				end

			elseif arg == "--compiler-cmd" or arg == "-C" then
				compiler_cmd = read_cmdline(compiler_cmd or {});
			elseif arg == "--lib-cmd" or arg == "-S" then
				lib_cmd = read_cmdline {};
			else
				error("unknown option " .. arg);
			end
		else
			entry = arg;
		end
	end

	if not compiler_cmd and not output and mode == "gen" then
		return io.stderr:write(help_msg);
	end

	if not entry then
		return io.stderr:write "error: an entry must be specified\n";
	end

	local entries = {};

	if bootstrap ~= "-" then
		table.insert(entries, bootstrap);
	end
	table.insert(entries, entry);

	local mklua_ctx = {
		entries = entries,
		args = { entry },
		path = package.path,
		cpath = package.cpath,
		entry = true,
		main = true,
		noinc = true,
		debug = debug,
	};

	if mode == "gen" then
		if compiler_cmd then
			local ok_a1, lj_a1 = pcall(package.searchpath, "luajit", ffi.apath, "!", nil, ffi.roots);
			local ok_a2, lj_a2 = pcall(package.searchpath, "luajit-5.1", ffi.apath, "!", nil, ffi.roots);
			local ok_so1, lj_so1 = pcall(package.searchpath, "luajit", ffi.path, "!", nil, ffi.roots);
			local ok_so2, lj_so2 = pcall(package.searchpath, "luajit-5.1", ffi.path, "!", nil, ffi.roots);

			local lj_lib;

			if ok_a1 then
				lj_lib = assert(lj_a1);
			elseif ok_a2 then
				lj_lib = assert(lj_a2);
			elseif ok_so1 then
				lj_lib = assert(lj_so1);
			elseif ok_so2 then
				lj_lib = assert(lj_so2);
			else
				error(path_err.new("luajit", "library", { lj_a1, lj_a2, lj_so1, lj_so2 }));
			end

			local function template_lib(templ, fname)
				for i = 1, #templ do
					table.insert(compiler_cmd, (templ[i]:gsub("%%", fname)));
				end
			end

			template_lib(lib_cmd, lj_lib);

			local comp_proc = proc.new {
				argv = compiler_cmd,
				stdin = true,
				env = { PATH = os.getenv "PATH" or "" }
			}:to_stream():to_text();

			mklua.gen(mklua_ctx, { f = comp_proc --[[@as file*]] });

			comp_proc:close();
		elseif output then
			local f, close = mklua.open_w(output);
			mklua.gen(mklua_ctx, { f = f, libdeps = {} });
			close(f);
		else
			print(help_msg);
		end
	elseif mode == "libs" then
		local libs = {};

		mklua.gen(mklua_ctx, { libs = libs });

		for i = 1, #libs do
			if not libs[libs[i]] then
				libs[libs[i]] = true;
				io.stdout:write(libs[i] .. "\n");
			end
		end
	elseif mode == "deps" then
		local deps = {};

		mklua.gen(mklua_ctx, { deps = deps });

		for k, v in pairs(deps) do
			io.stdout:write(v .. "\n");
		end
	end
end
