-- Pre-compiler module: Don't use non-standard syntax

local tag = require "tal.tag";
local traced_err = require "tal.errors.traced_err";
local aggr = require "tal.errors.aggr_err";
local debug = require "tal.debug";
local is = require "tal.is";
local error = error;
local pcall = pcall;
local xpcall = xpcall;

local errors = {};

--- @param msg string
function errors.msg(msg)
	return tag.new(msg);
end
--- @param f string
function errors.fmt(f, ...)
	return tag.new(f:format(...));
end
errors.aggr = aggr.new;

--- @param err any
--- @param full boolean?
--- @param dst any[]
local function err_all_impl(err, full, dst)
	if type(err.errors) == "function" then
		if full then
			table.insert(dst, err);
		end

		local children = err:errors();

		for i = 1, #children do
			err_all_impl(children[i], full, dst);
		end
	else
		table.insert(dst, err);
	end
end

--- @param err any
--- @param full? boolean = false If true, includes errboxes as well
--- @return any[]
function errors.all(err, full)
	local res = {};
	err_all_impl(err, full, res);
	return res;
end
--- @param errs any[]
--- @param full? boolean = false If true, includes errboxes as well
--- @return any[]
function errors.flatten(errs, full)
	local res = {};
	for i = 1, #errs do
		err_all_impl(errs[i], full, res);
	end
	return res;
end
--- @generic T
--- @param err any
--- @param val `T`
--- @return T[]
function errors.allof(err, val)
	local raw = errors.all(err, true);
	local res = {};

	for i = 1, #raw do
		if is(raw[i], val) then
			table.insert(res, raw[i]);
		end
	end

	return res;
end
--- @generic T
--- @param err any
--- @param val `T`
--- @return T?
function errors.firstof(err, val)
	local res = errors.allof(err, val);
	if #res <= 0 then return nil end
	return res[1];
end
--- @param a any
--- @param ... any
--- @return boolean
function errors.is(a, ...)
	local err_map = {};
	local errs = errors.all(a, true);
	for i = 1, #errs do
		err_map[errs[i]] = true;
	end

	for j = 1, select("#", ...) do
		if err_map[select(j, ...)] then
			return true;
		end
	end

	return false;
end
function errors.throw(e)
	error(e, 0);
end
---@generic T
---@param val? T
---@return T, ...
function errors.assert(val, ...)
	if not val then
		return errors.throw((...));
	end

	return val, ...;
end

local spcall_catch_tag = tag.new "tal.errors.spcall";
local function spcall_fin(ok, ...)
	if not ok then
		if type(...) == "table" and (...)[spcall_catch_tag] then
			local err = (...).err;
			local stack = (...).stack;

			return false, traced_err.new(err, nil, stack):trim(#debug.traceback_list(2, ""));
		else
			return false, ...;
		end
	end

	return ok, ...;
end
local function spcall_catch(err)
	if err == "stack overflow" then return errors.nostack end
	if err == "not enough memory" then return errors.nomem end

	if errors.is(err, traced_err.leaf_tag) then
		return err;
	end

	return { [spcall_catch_tag] = true, stack = debug.traceback_list(2), err = err };
end

--- Calls the given function with xpcall and captures a stack trace on an error. It is returned alongside the unmodified error
--- @param f function
function errors.spcall(f, ...)
	return spcall_fin(xpcall(f, spcall_catch, ...));
end
--- Calls the given function with xpcall and captures a stack trace on an error. It is returned alongside the unmodified error
--- @param f function
--- @param hnd fun(err: any): any, boolean? The second return value, if true, doesn't emit a stack
function errors.sxpcall(f, hnd, ...)
	return spcall_fin(xpcall(f, function (err)
		local err, trace = hnd(err);
		if trace then return err end
		return spcall_catch(err);
	end, ...));
end

local catch_tag = tag.new "tal.errors.catch_tag";

local function catch_fin(ok, ...)
	if not ok then
		local err = ...;
		if err[catch_tag] then
			return err[1];
		else
			errors.throw(err);
		end
	else
		return nil, ...;
	end
end
--- @param f function
--- @param err any | any[] Checks with errors.is, if a table, also checks every element in its array component
--- @return any? err If nil, function succeeded, otherwise an error occurred
--- @return ...
function errors.catch(f, err, ...)
	return catch_fin(errors.sxpcall(f, function (curr_err)
		if errors.is(curr_err, err) then
			return { [catch_tag] = true, curr_err }, true;
		end

		if type(err) == "table" then
			for i = 1, #err do
				if errors.is(curr_err, err[i]) then
					return { [catch_tag] = true, curr_err }, true;
				end
			end
		end

		return curr_err;
	end, ...));
end

local function ensure_fin(fin, ok, ...)
	fin();
	if not ok then error((...)) end
	return ...;
end

--- @param f function
--- @param finalizer function
--- @return ...
function errors.ensure(f, finalizer, ...)
	return ensure_fin(finalizer, spcall(f, ...));
end

errors.xpcall = xpcall;
errors.pcall = pcall;

-- err.badarg = err.ill:new "illegal argument";
-- err.badop = err.ill:new "illegal operation";
-- err.badaccess = err.ill:new "restricted access";
-- err.badrange = err.ill:new "out of range";
-- err.closed = err.ill:new "closed";

-- err.noperm = err.env:new "permission denied";

-- Common, pre-defined errors

errors.canceled = errors.msg "canceled";
errors.closed = errors.msg "closed";
errors.eof = errors.msg "eof";
errors.never = errors.msg "unreachable path exectued";
errors.notimpl = errors.msg "not implemented yet";

-- Pre-allocate these, so we don't need to allocate in these special cases

errors.nomem = errors.msg "out of memory";
errors.nostack = errors.msg "stack overflow";

debug.blacklist[errors.spcall] = true;
debug.blacklist[errors.sxpcall] = true;
debug.blacklist[errors.ensure] = true;
debug.blacklist[errors.catch] = true;
debug.blacklist[errors.throw] = true;
debug.blacklist[xpcall] = true;
debug.blacklist[pcall] = true;
debug.blacklist[error] = true;
debug.blacklist[spcall_fin] = true;
debug.blacklist[spcall_catch] = true;
debug.blacklist[catch_fin] = true;
debug.blacklist[ensure_fin] = true;

return errors;
