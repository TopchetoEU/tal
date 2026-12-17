local headers = require "tal.proto.http.headers";
local fetch = require "tal.proto.http.fetch";
local io = require "tal.io";
local argp = require "tal.argp";

return function (...)
	local url;
	local method = "GET";
	local data;
	local bare;
	local hdrs = headers.new();

	local argv = argp.new(...);

	for arg, isopt in argv:iter() do
		if isopt then
			if arg == "--header" or arg == "-h" then
				hdrs:add(argv:pop(), argv:pop());
			elseif arg == "--method" or arg == "-m" then
				method = argv:pop();
			elseif arg == "--data" then
				data = argv:pop();
			elseif arg == "--bare" then
				bare = true;
			else
				error("unknown option " .. arg);
			end
		elseif url then
			error("superfluous argument " .. arg);
		else
			url = arg;
		end
	end

	assert(url, "expected a url to fetch");

	local f = nil;

	if data == "-" then
		f = io.stdin;
	elseif data then
		f = assert(io.open(data, "r"));
	end

	local res = fetch {
		url = url,
		method = method,
		body = f and f.str,
		headers = hdrs,
		no_redirect = bare,
		no_error = bare,
		no_ratelimit = bare,
	};

	for k in res.headers:keys() do
		io.stdout:write(k .. ": " .. table.concat({ res.headers:get(k) }, "; ") .. "\n");
	end

	if res.body then io.stdout:pipe(res.body, true) end
	io.stdout:flush();
end
