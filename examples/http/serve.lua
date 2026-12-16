-- Demonstrates a simple HTTP server, serving a given directory
-- - Using tal.path, the requested path is contained within the root directory (no /../../../../etc/passwd possible)
-- - Using cooperative multithreading, processing multiple requests efficiently is made possible
-- - The code, as low level as it may be, is concise, for what it does

local loop = require "tal.loop";
local path = require "tal.os.path";
local pipe = require "tal.sync.pipe"

local fs = require "tal.fs";
local net = require "tal.os.net";
local signal = require "tal.os.signal";

local http = require "tal.proto.http";
local respond = require "tal.proto.http.respond";
local headers = require "tal.proto.http.headers";

local url = require "tal.path.url";

local function send_dir(conn, get_path, file_path)
	local p = path.parse(get_path);

	local res_f = http.write_res(conn, {
		code = 200,
		headers = headers.of { ["Content-Type"] = "text/html" }
	}, true):to_text();

	res_f:write("<!DOCTYPE html>\n");
	res_f:write("File contents of ", tostring(p), ":<ul>");

	res_f:write("<li><a href=\"./\">.</a></li>\n");
	res_f:write("<li><a href=\"../\">..</a></li>\n");

	for el in fs.readdir(file_path) do
		res_f:write("<li><a href=\"", tostring(p:dup()/el), "\">", tostring(el), "</a></li>\n");
	end

	res_f:close();
end
local function send_not_found(conn)
	return respond(conn, 404, nil, "Not found :/\n");
end

return function (serve_path)
	serve_path = path.parse(serve_path);

	local spipe = pipe.new();
	signal.on("INT", spipe);
	signal.mute "BADPIPE";

	loop.fork(function ()
		for sig in spipe:iter() do
			if sig == "INT" then
				coroutine.debuglog();
				error "interrutped";
			end
		end
	end):daemon(true);

	if not serve_path then
		print("Usage: http-serve.lua <path>");
		return;
	end

	local server = net.bind("0.0.0.0", 8080);

	for conn in server:iter() do
		loop.fork(function ()
			local ok, err = spcall(function ()
				local req = http.read_req(conn);
				if not req then return end

				if req.method ~= "GET" then return respond(conn, 405) end

				req.path = url.parse_path(req.path):tostring();
				print("GET", req.path);

				local file_path = serve_path:dup():chroot(req.path);

				local ok, f = pcall(fs.open, file_path);
				if not ok then return send_not_found(conn) end

				local stat = f:stat();

				if stat.type == "dir" then
					f:close();
					return send_dir(conn, req.path, file_path);
				elseif stat.type == "file" then
					return respond(conn, 200, nil, f, req.headers);
				else
					return send_not_found(conn);
				end
			end);

			if not ok then
				eprint(err, "in HTTP request handler");
				return respond(conn, 500, nil, "Internal server error\n")
			end
		end):name("HTTP request handler");
	end
end
