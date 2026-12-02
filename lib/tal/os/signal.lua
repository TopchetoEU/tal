local backend = require "tal._backend";
local loop = require "tal.loop";
local pipe = require "tal.sync.pipe";

--- @alias tal.signal
--- | "INT" Ctrl + C was pressed
--- | "QUIT" Ctrl + Q was pressed
--- | "ABRT" Aborted by abort()
--- | "TERM" Kindly asked to kill oneself
--- | "BADMEM" Illegal memory usage
--- | "BADOP" Illegal operation
--- | "BADPIPE" Illegal usage of a pipe (ignore this)
--- | "TSIZE" Terminal resized
--- | "TLOST" Terminal lost
--- | "USR1" User signal 1
--- | "USR2" User signal 2

local signal = {};

--- @type table<tal.signal, tal.sync.pipe[]>
local listeners = {};

loop.fork(function ()
	while true do
		local sig = loop.await(backend:sig_wait((coroutine.running())));

		for i = 1, #listeners[sig] do
			listeners[sig][i]:write(sig);
		end
	end
end)
	:name "Signal handler"
	:daemon(true);

--- @param sig tal.signal
--- @param cond tal.sync.pipe
function signal.on(sig, cond)
	if not listeners[sig] then
		listeners[sig] = {};
		backend:sig_on(sig);
	end

	table.insert(listeners[sig], cond);
end
--- @param sig tal.signal
--- @param cond tal.sync.pipe
function signal.off(sig, cond)
	if not listeners[sig] then
		return false;
	end

	if table.delete(listeners[sig], cond) == 0 then
		return false;
	end

	if #listeners[sig] == 0 then
		listeners[sig] = nil;
		backend:sig_off(sig);
	end
end

--- @param sig tal.signal
function signal.mute(sig)
	local p = pipe.new();
	signal.on(sig, p);

	return loop.fork(function ()
		local ok, err = spcall(function ()
			while true do p:read() end
		end);

		if ok then return end
		if not errors.is(err, errors.canceled) then throw(err) end

		signal.off(sig, p);
	end):daemon(true);
end

return signal;

