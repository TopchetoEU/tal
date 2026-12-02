-- Pre-compiler module: Don't use non-standard syntax

--- @class ffilib
local ffi = require "ffi";
local pkgpath = require "tal.package.path";
local path_err = require "tal.package.path_err";
local errors = require "tal.errors";
local jit = require "jit";
local objects = require "nat.utils.objects"

local ffi_load = ffi.load;

---@diagnostic disable-next-line: duplicate-set-field
function ffi.load(name, glob)
	local ok, res, namespace = pcall(pkgpath.search, name, ffi.path, nil, nil, ffi.roots, function (path)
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

-- if jit.os == "Windows" then
-- 	if not ffi.roots:find "C:\\Windows\\System32" then
-- 		ffi.roots:insert "C:\\Windows\\System32";
-- 	end
-- else
-- 	if not ffi.roots:find "/lib" then
-- 		ffi.roots:insert "/lib";
-- 	end
-- 	if not ffi.roots:find "/usr/lib" then
-- 		ffi.roots:insert "/usr/lib";
-- 	end
-- 	if not ffi.roots:find "/usr/local/lib" then
-- 		ffi.roots:insert "/usr/local/lib";
-- 	end
-- end

return ffi;
