local _backend = require "tal._backend";
local impl_str = require "tal.fs.str";
local impl_file = require "tal.fs.file";
local impl_dir = require "tal.fs.dir";
local str = require "tal.str";
local sig = require "tal.sig";
local loop = require "tal.loop";
local p = require "tal.os.path";
local is = require "tal.is";
local path = require "tal.os.path"

local fs = {};

-- We make std streams buffered, as most people will use them as buffered

fs.stdin = impl_str.new(_backend.stdin);
fs.stdout = impl_str.new(_backend.stdout);
fs.stderr = impl_str.new(_backend.stderr);

fs.stdout:setwbuff(nil, str.chunksize, 0x0A);

--- @alias tal.os.fs.path
--- | "home"
--- | "config"
--- | "data"
--- | "cache"
--- | "runtime"
--- | "cwd"

--- @alias tal.fs.open_flags string
--- |+ "r" Read
--- |+ "w" Write
--- |+ "a" Append
--- |+ "c" Create
--- |+ "t" Truncate
--- |+ "d" Direct
--- |+ "l" No follow
--- |+ "s" Stat

--- @param fd integer | ffi.cdata*
--- @param owned boolean
function fs.openfd(fd, owned)
	return impl_str.new(_backend:openfd(fd, owned));
end
--- @param path string | tal.path
--- @param flags? tal.fs.open_flags
--- @param ... integer | string
--- @return tal.str
function fs.open(path, flags, ...)
	path = sig.path(path, "path");
	flags = sig.optstr(flags, "flags", "r");

	local fd = loop.await(_backend:open(coroutine.running(), tostring(path), flags, str.parsechmod(438, ...)));
	local append = flags:find "a";
	return impl_file.new(fd, append and true or false); -- TODO: detect seekability of files
end
--- @param path string | tal.path
--- @param ... string | integer
function fs.chmod(path, ...)
	path = sig.path(path, "path");
	fs.open(path, "s"):chmod(...):close();
end
--- @param path string | tal.path
--- @param uid integer
--- @param gid integer
function fs.chown(path, uid, gid)
	path = sig.path(path, "path");
	fs.open(path, "s"):chown(uid, gid):close();
end
--- @param path string | tal.path
--- @param flags? tal.fs.open_flags
function fs.stat(path, flags)
	path = sig.path(path, "path");
	local ok, fd = pcall(fs.open, path, flags or "ls");
	if not ok then return nil, fd --[[@as string]] end

	local res = fd:stat();
	fd:close();

	return res;
end
--- @param path string | tal.path
function fs.astat(path)
	path = sig.path(path, "path");
	local f = fs.open(path, "ls");
	local res = f:stat();
	f:close();
	return res;
end

--- @param path string | tal.path
--- @param ... integer | string mode
function fs.mkdir(path, ...)
	path = sig.path(path, "path");
	loop.await(_backend:mkdir(coroutine.running(), tostring(path), str.parsechmod(511, ...)));
end
--- @param path string | tal.path
--- @param ... integer | string mode
function fs.mkdirs(path, ...)
	path = sig.path(path, "path");
	local mode = ... and str.parsechmod(...) or 511;

	local path = fs.path "cwd":cwd(path);
	local segs = path.segs;
	path.segs = {};

	for i = 1, #path.segs do
		table.insert(path.segs, segs[i]);
		pcall(fs.mkdir, path, mode);
	end
end
--- @param path string | tal.path
function fs.opendir(path)
	path = sig.path(path, "path");
	local fd = loop.await(_backend:opendir(coroutine.running(), tostring(path)));
	return impl_dir.new(fd);
end
--- @param path string | tal.path
function fs.readdir(path)
	return assert(fs.opendir(path)):iter();
end

--- @param path string | tal.path
--- @return fun(stack: { root: tal.path, [integer]: tal.path }): tal.path?, tal.io.stat?
--- @return { root: tal.path, [integer]: tal.path }
function fs.recursedir(path)
	path = sig.path(path, "path");
	return function (stack)
		while #stack > 0 do
			local curr = table.remove(stack);
			local stat = fs.stat(stack.root:dup()/curr);

			if stat and stat.type == "dir" then
				-- TODO: do with opendir
				for child in fs.readdir(stack.root:dup()/curr) do
					table.insert(stack, curr:dup()/child);
				end
			end

			if stat then return curr, stat end
		end
	end, { root = path, p.parse "." };
end

--- @param src string | tal.path
--- @param dst string | tal.path
--- @return true?, string?
function fs.symlink(src, dst)
	src = sig.path(src, "src");
	dst = sig.path(dst, "dst");
	loop.await(_backend:symlink((coroutine.running()), tostring(src), tostring(dst)));
end
--- @param src string | tal.path
--- @param dst string | tal.path
function fs.hardlink(src, dst)
	src = sig.path(src, "src");
	dst = sig.path(dst, "dst");
	loop.await(_backend:hardlink((coroutine.running()), tostring(src), tostring(dst)));
end
--- @param path string | tal.path
function fs.readlink(path)
	path = sig.path(path, "path");
	return loop.await(_backend:readlink((coroutine.running()), tostring(path)));
end
--- @param path string | tal.path
function fs.remove(path)
	path = sig.path(path, "path");
	loop.await(_backend:remove((coroutine.running()), tostring(path)));
end

--- @param type? tal.os.fs.path = "cwd"
function fs.path(type)
	type = sig.str(type, "type");
	return path.parse(_backend:getpath(type or "cwd"));
end

--- @param fd? tal.str
function fs.ttyraw(fd)
	if not fd then fd = fs.stdin end
	local fd = is(fd, "tal.fs.file") or is(fd, "tal.fs.str");
	if not fd then sig.error_type(fd, "fd", "tal.fs.[file|str]") end

	local raw = _backend:ttyraw(fd._backend);

	return function ()
		raw:close();
	end;
end

return fs;
