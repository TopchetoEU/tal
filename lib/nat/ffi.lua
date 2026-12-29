-- Pre-compiler module: Don't use non-standard syntax

--- @class ffilib
local ffi = require "ffi";
local pkgpath = require "tal.package.path";
local path_err = require "tal.package.path_err";
local errors = require "tal.errors";
local jit = require "jit";
local objects = require "nat.utils.objects";

local ffi_load = ffi.load;

---@diagnostic disable-next-line: duplicate-set-field
function ffi.load(name, glob)
	local ok, res, namespace = pcall(pkgpath.search, name, ffi.path, pkgpath.rep, nil, ffi.roots, function (path)
		local ok, res = pcall(ffi_load, path, glob);
		if not ok then return error(res --[[@as string]]) end
		return res;
	end);

	if not ok then
		error(path_err.new(name, "library", errors.all(res)));
	else
		return namespace --[[@as ffi.namespace*]];
	end
end

--- This does NOT pin `str` to the produced pointr
--- Thus, call this only if you can ensure that you hold `str` during the lifetime of the returned pointer
--- @param str string | string.buffer
--- @return ffi.cdata*, integer
function ffi.toptr_unsafe(str)
	return ffi.cast("char*", str), #str;
end
--- This function pins `str` to a global table. Use this if you want to manually unpin the ref
--- @param str string | string.buffer
--- @return fun() unpin, ffi.cdata*, integer
function ffi.toptr_manual(str)
	local ptr = ffi.cast("char*", str);
	local key = objects.add(str);
	return function () objects.del(key) end, ptr, #str;
end
--- This function pins `str` to a global table. Use this only if the returned pointer will outlive `str`
--- @param str string | string.buffer
--- @return ffi.cdata*, integer
function ffi.toptr(str)
	local gc, ptr, len = ffi.toptr_manual(str);
	ffi.gc(ptr, gc);
	return ptr, len;
end

function ffi.u64(val)
	return ffi.cast("uint64_t", val);
end
function ffi.i64(val)
	return ffi.cast("int64_t", val);
end

if jit.os == "Windows" then
	ffi.path = pkgpath.override(
		os.getenv "FFI_PATH",
		"@" .. pkgpath.rep .. "lib?.dll;" ..
		"@" .. pkgpath.rep .. "?.dll;" ..
		"@" .. pkgpath.rep .. "?;" ..
		"?;;"
	);
else
	ffi.path = pkgpath.override(
		os.getenv "FFI_PATH",
		"@" .. pkgpath.rep .. "lib?.so;" ..
		"@" .. pkgpath.rep .. "?.so;" ..
		"@" .. pkgpath.rep .. "?;" ..
		"?;;"
	);
end

ffi.apath = pkgpath.override(
	os.getenv "FFI_APATH",
	"@" .. pkgpath.rep .. "lib?.a;" ..
	"@" .. pkgpath.rep .. "?.a;;"
);

ffi.roots = {};
for part in (os.getenv "FFI_ROOTS" or ""):gmatch "[^;]+" do
	ffi.roots[#ffi.roots + 1] = part;
end

if jit.os == "Windows" then
	table.insert(ffi.roots, "C:\\Windows\\System32");
else
	table.insert(ffi.roots, "/lib");
	table.insert(ffi.roots, "/usr/lib");
	table.insert(ffi.roots, "/usr/local/lib");
end

return ffi;
