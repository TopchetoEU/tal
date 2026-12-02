local process_args = require "tal._backend.process_args";
local libyaooi = require "nat.libyaooi";
local yo_fd = require "tal._backend.libyaooi.yo_fd";

--- @class tal._backend.libyaooi.server: tal._backend.server
--- @field queue nat.libyaooi.queue
--- @field fd nat.libyaooi.fd
--- @field closed boolean
local yo_server = {};
yo_server.__index = yo_server;
yo_server.__metatable = "tal._backend.libyaooi.server";

function yo_server:next(udata)
	if self.closed then return nil, false, "closed" end

	return libyaooi.socket_accept(libyaooi.req.new(self.queue, process_args.wrap_udata(udata, function (client, ip, port)
		return yo_fd(self.queue, client), ip, port;
	end)), self.fd);
end
function yo_server:close()
	if self.closed then return end
	self.fd:close();
	self.closed = true;
end

--- @param queue nat.libyaooi.queue
--- @param fd nat.libyaooi.fd
return function (queue, fd)
	return setmetatable({
		queue = queue,
		fd = fd,
		closed = false,
	}, yo_server);
end
