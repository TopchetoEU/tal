--- @diagnostic disable: deprecated

--- @param env _G
local function mkenv(env)
	local res = {
		setmetatable = env.setmetatable,
		getmetatable = env.getmetatable,

		table = {
			move = env.table.move,
			concat = env.table.concat,

			insert = env.table.insert,
			remove = env.table.remove,
			sort = env.table.sort,
			unpack = env.table.unpack or env.unpack,
		},
		string = {
			byte = env.string.byte,
			char = env.string.char,
			find = env.string.find,
			match = env.string.match,
			gmatch = env.string.gmatch,
			gsub = env.string.gsub,
			sub = env.string.sub,
			rep = env.string.rep,
			format = env.string.format,
			reverse = env.string.reverse,

			lower = env.string.lower,
			upper = env.string.upper,

			dump = env.string.dump,
		},
		debug = {
			getinfo = env.debug.getinfo,
			getregistry = env.debug.getregistry,
			getmetatable = env.debug.getmetatable,
			setmetatable = env.debug.setmetatable,
			getuservalue = env.debug.getuservalue,
			setuservalue = env.debug.setuservalue,
			gethook = env.debug.gethook,
			sethook = env.debug.sethook,

			getlocal = env.debug.getlocal,
			getupvalue = env.debug.getupvalue,

			setlocal = env.debug.setlocal,
			setupvalue = env.debug.setupvalue,
		},
		os = {
			getenv = env.os.getenv,
			date = env.os.date,
			time = env.os.time,
			setlocale = env.os.setlocale,
			tmpname = env.os.tmpname,
			-- TODO: remove
			rename = env.os.rename,
			-- TODO: remove
			exit = env.os.exit,
		},
		coroutine = {
			running = env.coroutine.running,
			create = env.coroutine.create,
			yield = env.coroutine.yield,
			resume = env.coroutine.resume,
			status = env.coroutine.status,
		},
		io = {
			stdin = env.io.stdin,
			stdout = env.io.stdout,
			stderr = env.io.stderr,
			open = env.io.open,
			--- @diagnostic disable-next-line: undefined-field
			setvbuf = env.io.setvbuf,
		},
		math = {
			abs = env.math.abs,
			acos = env.math.acos,
			asin = env.math.asin,
			atan = env.math.atan,
			atan2 = env.math.atan2,
			ceil = env.math.ceil,
			cos = env.math.cos,
			cosh = env.math.cosh,
			deg = env.math.deg,
			exp = env.math.exp,
			floor = env.math.floor,
			fmod = env.math.fmod,
			frexp = env.math.frexp,
			ldexp = env.math.ldexp,
			log = env.math.log,
			log10 = env.math.log10,
			max = env.math.max,
			min = env.math.min,
			modf = env.math.modf,
			pow = env.math.pow,
			rad = env.math.rad,
			random = env.math.random,
			randomseed = env.math.randomseed,
			sin = env.math.sin,
			sinh = env.math.sinh,
			sqrt = env.math.sqrt,
			tan = env.math.tan,
			tanh = env.math.tanh,

			pi = env.math.pi,
			huge = env.math.huge,
			-- tointeger = env.math.tointeger,
			-- type = env.math.type,
			-- ult = env.math.ult,
		},
		bit = {
			band = env.bit.band,
			bor = env.bit.bor,
			bnot = env.bit.bnot,
			bxor = env.bit.bxor,
			lshift = env.bit.lshift,
			rshift = env.bit.rshift,
		},

		pcall = env.pcall,
		xpcall = env.xpcall,
		error = env.error,
		assert = env.assert,

		type = env.type,
		select = env.select,
		next = env.next,
		pairs = env.pairs,
		ipairs = env.ipairs,
		newproxy = env.newproxy,

		tonumber = env.tonumber,
		tostring = env.tostring,

		print = env.print,

		getfenv = env.getfenv,
		setfenv = env.setfenv,
		load = env.load,

		rawget = env.rawget,
		rawset = env.rawset,
		rawequal = env.rawequal,
		rawlen = env.rawlen,

		collectgarbage = collectgarbage,
	};

	res._G = res;
	res.old_io = res.io;

	return res;
end

--- Creates a TAL global table
--- @param tal_root? string The directory that contains the tal modules
--- @param backend? tal._backend
--- @param dst_env? table
--- @return table
return function (tal_root, backend, dst_env)
	local old_path = package.path;
	local old_package = package;

	local env = dst_env or mkenv(getfenv());

	-- 1. load tal.package with the given root
	if tal_root then
		package.path = (tal_root .. "/?.lua;" .. tal_root .. "/?/init.lua;") .. package.path;
	end
	local package = require "tal.package";
	if tal_root then
		old_package.path = old_path;
	end

	-- 2. prep the env with the new require
	local require = package.require;
	env.require = require;

	-- 3. fixup the paths and package fields

	package.cpath = package.fixpath(package.cpath, package.croots);
	package.path = package.fixpath(old_path, package.roots);
	package.bpath = package.path:gsub("%.lua", ".ljc");
	package.loaded["tal._backend"] = backend;

	if tal_root then
		table.insert(package.roots, tal_root);
	end

	package.env = env;

	package.loadfunc = require "tal.compiler.load";
	package.pcallfunc = require "tal.errors".spcall;
	require "tal.package.path".rep = require "tal.os.path".sep;

	-- 4. fixup ffi's path
	local ffi = require "nat.ffi";

	-- 5. now that we have ffi, we can fix the root path to an absolute path
	if tal_root then
		local cwd = require "tal._backend":getpath "cwd";
		tal_root = require "tal.os.path".parse(cwd):cwd(tal_root):tostring();

		package.roots[#package.roots] = tal_root;
		table.insert(ffi.roots, tal_root);
	end

	-- 7. load our io's open func
	package.openfunc = require "tal.io".open;

	-- 8. patch in the rest of the global scope
	require "tal.globals";

	return env;
end
