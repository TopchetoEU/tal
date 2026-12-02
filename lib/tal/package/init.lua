--- @diagnostic disable: duplicate-set-field

local pkg_path = require "tal.package.path";
local pkg_path_err = require "tal.package.path_err";

--- @class packagelib
local package = {
	path = package.path,
	bpath = package.bpath or "",
	cpath = package.cpath,
	loaded = package.loaded,
	weakloaded = setmetatable({}, { __index = package.loaded, __mode = "v" }),
	preload = package.preload,

	--- @type string[]
	roots = {},
	--- @type string[]
	croots = {},
	env = getfenv(0),

	strongtag = require "tal.package.strongtag",
};

--- The lua default is here, should be replaced by our IO after the bootstrap
--- @type fun(path: string): (file*?, string?)
package.openfunc = io.open;
--- The lua default is here, should be replaced by our compiler after the bootstrap
--- @type fun(src: string, name: string, mode: string, env: any): function?, string?
package.loadfunc = load;
--- The lua default is here, should be replaced by spcall after the bootstrap
--- @type fun(f: function, ...): boolean, ...
package.pcallfunc = pcall;

--- Like lua's searchpath algorithm, but extended to replace @ with a list of roots
--- (useful for a more ergonomic path specification API)
--- @generic T
--- @param name string
--- @param p string
--- @param sep? string
--- @param rep? string
--- @param roots? string[]
--- @param func? fun(p: string): T
--- @return string filename
--- @return T data
--- @overload fun(name: string, p: string, sep?: string, rep?: string, roots?: string[]): string
function package.searchpath(name, p, sep, rep, roots, func)
	return pkg_path.search(name, p, sep, rep, roots, func or function (path)
		local f, err = package.openfunc(path);
		if not f then error(err .. " " .. path, 0) end
		f:close();
		return path;
	end);
end

package.overridepath = pkg_path.override;

--- @param name string
function package.searchpreload(name)
	if package.preload[name] then
		return package.preload[name], ":preload:";
	else
		return "no field package.preload['" .. name .. "']";
	end
end
--- @param name string
function package.searchbc(name)
	local ok, file, f = pcall(package.searchpath, name, package.bpath, nil, nil, package.roots, function (p)
		local res, err = package.openfunc(p);
		if not res then error(err .. " " .. p, 0) end
		return res;
	end);
	if not ok then return file end
	--- @cast f file*

	local src = f:read "a";
	f:close();

	local res, err = package.loadfunc(src, "@" .. file, "b", package.env);
	if not res then return err end
	return res, file;
end
--- @param name string
function package.searchlua(name)
	local ok, file, f = pcall(package.searchpath, name, package.path, nil, nil, package.roots, function (p)
		local res, err = package.openfunc(p);
		if not res then error(err .. " " .. p, 0) end
		return res;
	end);
	if not ok then return file end
	--- @cast f file*

	local src = f:read "a";
	f:close();

	local res, err = package.loadfunc(src, "@" .. file, "t", package.env);
	if not res then return err end
	return res, file;
end
--- @param name string
function package.searchc(name)
	local ok, file = pcall(package.searchpath, name, package.cpath, nil, nil, package.croots);
	if not ok then return file end
	--- @cast file string

	local funcname = name:match("^.*%-(.*)") or name;
	funcname = "luaopen_" .. funcname:gsub("%.", "_");

	return package.loadlib(file, funcname);
end

--- @param name string
--- @return fun(name: string, data?: any): any loader
--- @return any data
function package.search(name)
	if package.loaded[name] then return package.loaded[name] end

	local errs = {};

	for i = 1, #package.loaders do
		local ok, res, data = package.pcallfunc(package.loaders[i], name);
		if ok and data ~= nil then
			return res --[[@as function]], data;
		end

		table.insert(errs, res);
	end

	error(pkg_path_err.new(name, "package", errs));
end
--- @param name string
--- @return any package
--- @return any data
function package.load(name)
	local loader, data = package.search(name);
	return loader(name, data), data;
end

--- @param name string
function package.require(name)
	if package.weakloaded[name] == false then error("previous error or cyclical dependency with package '" .. name .. "'") end
	if package.weakloaded[name] then return package.weakloaded[name] end

	package.loaded[name] = false;
	local res, data = package.load(name);
	package.loaded[name] = nil;

	if type(res) == "table" and res[package.strongtag] then
		package.loaded[name] = res;
	else
		package.weakloaded[name] = res or true;
	end

	return res, data;
end

--- @param old_path string
--- @param dst_roots string[]
--- @return string new_path
--- @return string[] dst_roots
function package.fixpath(old_path, dst_roots)
	local rem = {};
	local new_roots = {};
	local prefix_map = {};
	local suffix_map = {};

	for seg in old_path:gmatch "[^;]+" do
		local prefix, suffix = seg:match "^(.-)%?(.-)$";
		if prefix then
			local prefix_sep;
			prefix, prefix_sep = prefix:match "^(.-)([/\\]*)$";

			if prefix ~= "." and prefix ~= "@" and not prefix_map[prefix] then
				table.insert(new_roots, prefix);
				prefix_map[prefix] = true;
			end

			if not suffix_map[suffix] then
				table.insert(rem, "@" .. prefix_sep .. "?" .. suffix);
				suffix_map[suffix] = true;
			end
		else
			table.insert(rem, seg);
		end
	end

	for i = #new_roots, 1, -1 do
		print("NEW ROOT", new_roots[i]);
		table.insert(dst_roots, 1, new_roots[i]);
	end

	for i = 1, #rem do
		print("NEW REM", rem[i]);
	end


	return package.overridepath(table.concat(rem, ";")), dst_roots;
end

--- @type (fun(name: string): function | string, any?)[]
package.loaders = { package.searchpreload, package.searchbc, package.searchlua, package.searchc };
package.searchers = package.loaders;

for part in (os.getenv "LUA_ROOTS" or ""):gmatch "[^;]+" do
	package.roots[#package.roots + 1] = part;
end

for part in (os.getenv "LUA_CROOTS" or ""):gmatch "[^;]+" do
	package.croots[#package.croots + 1] = part;
end

package.path = package.overridepath(package.path,
	";;@" .. pkg_path.rep .. "?.lua" ..
	";@" .. pkg_path.rep .. "?" .. pkg_path.rep .. "init.lua"
);

if jit.os == "Windows" then
	package.cpath = package.overridepath(package.cpath, ";;@\\?.dll");
else
	package.cpath = package.overridepath(package.cpath, ";;@/?.so");
end

return package;
