local backend = require "tal._backend";
local loop = require "tal.loop";
local str = require "tal.fs.str";
local collected = require "tal.table.collected";
local errors = require "tal.errors";
local net = {};

--- @alias tal.os.net.addrinfo_flags string
--- |+ "4" EV_AI_IPV4
--- |+ "6" EV_AI_IPV6
--- |+ "m" EV_AI_IPV4_MAPPED
--- |+ "b" EV_AI_BIND
--- |+ "n" EV_AI_NODNS

--- @class tal.os.net.server
--- @field _fd tal._backend.server
--- @field _mngd string | true?
local server = {};
server.__index = server;
server.__metatable = "tal.os.net.server";

--- @return tal.str client
--- @return string ip
--- @return integer port
function server:next()
	local res, ip, port = loop.await(self._fd:next((coroutine.running())));
	return str.new(res), ip, port;
end
function server:iter()
	return self.next, self;
end
function server:close()
	self._mngd = nil;
	return self._fd:close();
end

server.__gc = server.close;

--- @param addr string
--- @param port integer
--- @param protocol? "tcp" | "udp" = "tcp"
--- @param max_n? integer = 32
--- @return tal.os.net.server
function net.bind(addr, port, protocol, max_n)
	local f = loop.await(backend:bind(coroutine.running(), addr, port, protocol or "tcp", max_n or 32));
	return collected(setmetatable({ _fd = f, _mngd = true }, server));
end
--- @param addr string
--- @param port integer
--- @param protocol? "tcp" | "udp" = "tcp"
--- @return tal.str
function net.connect(addr, port, protocol)
	local f = loop.await(backend:connect(coroutine.running(), addr, port, protocol or "tcp"));
	return str.new(f);
end
--- @param name string
--- @param port integer
--- @param protocol? "tcp" | "udp" = "tcp"
--- @param flags? tal.os.net.addrinfo_flags
--- @return tal.str
function net.nameconnect(name, port, protocol, flags)
	local ips = net.getaddrinfo(name, flags or "");

	local errs = {};

	for _, ip in ipairs(ips) do
		local ok, res = spcall(net.connect, ip, port, protocol);
		if ok then return res end

		table.insert(errs, res);
	end

	if #errs > 0 then error(errors.aggr(errs)) end
	error "unknown hostname";
end
--- @param name string
--- @param flags tal.os.net.addrinfo_flags
--- @return string[]
function net.getaddrinfo(name, flags)
	return loop.await(backend:getaddrinfo(coroutine.running(), name, flags));
end

return net;
