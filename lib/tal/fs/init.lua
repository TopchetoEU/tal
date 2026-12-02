local impl = require "tal._backend.init";
local impl_str = require "tal.fs.str";
local impl_file = require "tal.fs.file";
local impl_dir = require "tal.fs.dir";
local str = require "tal.str";
local sig = require "tal.sig";
local loop = require "tal.loop";
local p = require "tal.path";
local is = require "tal.is";

local fs = {};

-- We make std streams buffered, as most people will use them as buffered

fs.stdin = impl_str.new(impl.stdin);
fs.stdout = impl_str.new(impl.stdout);
fs.stderr = impl_str.new(impl.stderr);

fs.stdout:setwbuff(nil, str.chunksize, 0x0A);

--- @alias std.os.fs.path
--- | "home"
--- | "config"
--- | "data"
--- | "cache"
--- | "runtime"
--- | "cwd"

--- @alias std.os.fs.open_flags string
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
	return impl_str.new(impl:openfd(fd, owned));
end
--- @param path string
--- @param flags std.os.fs.open_flags
--- @param ... integer | string
--- @return std.str
function fs.open(path, flags, ...)
	local fd = loop.await(impl:open(coroutine.running(), path, flags, str.parsechmod(...)));
	local append = flags:find "a";
	return impl_file.new(fd, append and true or false); -- TODO: detect seekability of files
end
--- @param path string
--- @param ... string | integer
function fs.chmod(path, ...)
	fs.open(path, "s"):chmod(...):close();
end
--- @param path string
--- @param uid integer
--- @param gid integer
function fs.chown(path, uid, gid)
	fs.open(path, "s"):chown(uid, gid):close();
end
--- @param path string
function fs.stat(path)
	path = sig.str(path, "path");

	local ok, fd = pcall(fs.open, path, "ls");
	if not ok then return nil, fd --[[@as string]] end

	local res = fd:stat();
	fd:close();

	return res;
end
--- @param path string
function fs.astat(path)
	path = sig.str(path, "path");
	local f = fs.open(path, "ls");
	local res = f:stat();
	f:close();
	return res;
end

--- @param path string
--- @param ... integer | string mode
function fs.mkdir(path, ...)
	path = sig.str(path, "path");
	loop.await(impl:mkdir(coroutine.running(), path, str.parsechmod(...)));
end
--- @param path string
--- @param ... integer | string mode
function fs.mkdirs(path, ...)
	path = sig.str(path, "path");
	local mode = ... and str.parsechmod(...) or 511;

	local segs, root = p.split(p.cwd(fs.path "cwd", path));
	local res = {};

	for i = 1, #segs do
		table.insert(res, segs[i]);
		pcall(fs.mkdir, p.stringify(res, root, false), mode);
	end
end
--- @param path string
function fs.opendir(path)
	path = sig.str(path, "path");

	local fd = loop.await(impl:opendir(coroutine.running(), path));
	return impl_dir.new(fd);
end
function fs.readdir(path)
	path = sig.str(path, "path");
	return assert(fs.opendir(path)):iter();
end

--- @param src string
--- @param dst string
--- @return true?, string?
function fs.symlink(src, dst)
	loop.await(impl:symlink((coroutine.running()), src, dst));
end
--- @param src string
--- @param dst string
function fs.hardlink(src, dst)
	loop.await(impl:hardlink((coroutine.running()), src, dst));
end
--- @param path string
function fs.readlink(path)
	return loop.await(impl:readlink((coroutine.running()), path));
end
--- @param path string
function fs.remove(path)
	loop.await(impl:remove((coroutine.running()), path));
end

--- @param type? std.os.fs.path = "cwd"
function fs.path(type)
	type = sig.str(type, "type");
	return impl:getpath(type or "cwd");
end

--- @param fd? std.str
function fs.ttyraw(fd)
	if not fd then fd = fs.stdin end
	local fd = is(fd, "tal.os.fs.impl.file") or is(fd, "tal.os.fs.impl.str");
	if not fd then sig.error_type(fd, "fd", "tal.os.fs.impl.[file|str]") end

	local raw = impl:ttyraw(fd._backend);

	return function ()
		raw:close();
	end;
end

return fs;
