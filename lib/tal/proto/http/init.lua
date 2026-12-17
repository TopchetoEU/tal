local headers = require "tal.proto.http.headers";
local buffer = require "string.buffer";
local str = require "tal.str";
local errors = require "tal.errors";
local url = require "tal.path.url";

local codes_msgs = {
	[100] = "Continue",
	[101] = "Switching Protocols",
	[102] = "Processing",
	[103] = "Early Hints",

	[200] = "OK",
	[201] = "Created",
	[202] = "Accepted",
	[203] = "Non-Authorative Information",
	[204] = "No Content",
	[205] = "Reset Content",
	[206] = "Partial Content",
	[207] = "Multi-Status",
	[208] = "Already Reported",
	[209] = "IM Used",

	[300] = "Multiple Choices",
	[301] = "Moved Permanently",
	[302] = "Found",
	[303] = "See Other",
	[304] = "Not Modified",
	[305] = "Use Proxy",
	[306] = "Switch Proxy",
	[307] = "Temporary Redirect",
	[308] = "Premanent Redirect",

	[400] = "Bad Request",
	[401] = "Unauthorized",
	[402] = "Payment Required",
	[403] = "Forbidden",
	[404] = "Not Found",
	[405] = "Method Not Allowed",
	[406] = "Not Acceptable",
	[407] = "Proxy Authentication Required",
	[408] = "Request Timeout",
	[409] = "Conflict",
	[410] = "Gone",
	[411] = "Length Required",
	[412] = "Precondition Failed",
	[413] = "Payload Too Large",
	[414] = "URI Too Long",
	[415] = "Unsupported Media Type",
	[416] = "Range Not Satisfiable",
	[417] = "Expectation Failed",
	[418] = "Fuck you", -- sent to naughty clients to flip 'em off
	[419] = "Page expired", -- not standard
	[420] = "Enhance Your Calm", -- you know how...
	[421] = "Misdirected Request",
	[422] = "Unprocessable Content",
	[423] = "Locked",
	[424] = "Failed Dependency",
	[425] = "Too Early",
	[426] = "Upgrade Required",
	[428] = "Precondition Required",
	[429] = "Too Many Requests",
	[430] = "Request Header Fields Too Large", -- somebody got impatient...
	[431] = "Request Header Fields Too Large",
	[451] = "Unavailable For Legal Reasons", -- literally 1984

	[500] = "Internal Server Error",
	[501] = "Not Implemented",
	[502] = "Bad Gateway",
	[503] = "Service Unavailable",
	[504] = "Gateway Timeout",
	[505] = "HTTP Version Not Supported",
	[506] = "Variant Also Negotiates",
	[507] = "Insufficient Storage",
	[508] = "Loop Detected",
	[510] = "Not Extended",
	[511] = "Network Authentication Required",
};

--- @class tal.proto.http.req
--- @field method string
--- @field path tal.path.url | string
--- @field headers tal.proto.http.headers
--- @field body? tal.str

--- @class tal.proto.http.res
--- @field code integer
--- @field headers tal.proto.http.headers
--- @field body? tal.str

local http = {};

--- @param conn tal.str
function http.read_headers(conn)
	local res = headers.new();
	local buff = buffer.new();

	while true do
		local line = conn:readlineto(buff):get();
		if not line then return nil end

		if line == "\r\n" or line == "\n" then return res end

		local key, val = line:match "^(.-): ?(.-)\r?\n$";
		if not key then error "bad HTTP header" end
		key = key:lower();

		-- if val:find ", " then
		-- 	local i = 1;
		-- 	repeat
		-- 		local l = val:find(", ", i);
		-- 		res:add(key, val:sub(i, l and (l - 1) or -1));
		-- 		if l then i = l + 1; end
		-- 	until not l;
		-- else
			res:add(key, val);
		-- end
	end
end
--- @param conn tal.str
--- @param hdr tal.proto.http.headers
--- @param closefn? fun(str: tal.str) | false
--- @return tal.str?
function http.read_body(conn, hdr, closefn)
	local len = tonumber((hdr:get "content-length"));
	local chunked = false;

	local encoding = { hdr:get "transfer-encoding" };
	for i = 1, #encoding do
		for el in encoding[i]:split " *, *" do
			if el == "chunked" then
				chunked = true;
			else
				error("unknown transfer encoding '" .. el .. "'");
			end
		end
	end

	if chunked then
		local self = setmetatable({ str = conn, done = false, closefn = closefn, _rstack = {} }, str);

		function self:_readto(dst)
			if not self.str then error(errors.closed) end
			if self.done then error(errors.eof) end

			local buff = buffer.new();

			local line = self.str:readlineto(buff):get();
			if #line == 0 then error(errors.eof) end

			local slen = line:match "^([%da-zA-Z]+)\r?\n$";
			if not slen then error "malformed chunked encoding" end

			local len = tonumber(slen, 16);
			if len == 0 then
				self.str:readto(nil, 2);
				self.done = true;
				return 0;
			end

			self.str:fullread(dst:reserve(len), len);
			dst:commit(len);

			local line = self.str:readlineto(buff):get();
			if #line == 0 then error(errors.eof) end
			if not line:find "^\r?\n$" then error "malformed chunked encoding" end

			return len;
		end
		function self:_close()
			if self.closefn ~= false then
				(self.closefn or self.str.close)(self.str);
			end
			self.str = nil;
		end

		return self;
	elseif len then
		local self = setmetatable({ str = conn, done = false, closefn = closefn, n = len }, str);

		function self:_read(ptr, n)
			if not self.str then error(errors.closed) end
			if n > self.n then n = self.n end
			if self.n == 0 then error(errors.eof) end

			local res_n = self.str:read(ptr, n);
			self.n = self.n - res_n;
			return res_n;
		end
		function self:_close()
			if self.closefn ~= false then
				(self.closefn or self.str.close)(self.str);
			end
			self.str = nil;
		end

		return self;
	else
		return conn;
	end
end
--- @param conn tal.str
--- @return tal.proto.http.req? head
--- @param closefn? fun(str: tal.str) | false
function http.read_req(conn, closefn)
	local line = conn:readlineto(buffer.new()):get();
	if #line == 0 then return nil end

	local type, path, version = line:match "^(%S-) (%S-) HTTP/(%S-)\r?\n$";
	if not type then error "bad HTTP request" end
	if version ~= "1.1" and version ~= "1.0" then error("bad HTTP version " .. version) end

	local hdr = assert(http.read_headers(conn), "bad HTTP headers");
	local body = http.read_body(conn, hdr, closefn);

	return { method = type, path = path, headers = hdr, body = body };
end
--- @param conn tal.str
--- @param closefn? fun(str: tal.str) | false
--- @return tal.proto.http.res? code
function http.read_res(conn, closefn)
	local line = conn:readlineto(buffer.new()):get();
	if #line == 0 then return nil end

	local version, code = line:match "^HTTP/(%S-) (%S-) (.-)\r?\n$";
	if not version then return error "bad HTTP response" end
	if version ~= "1.1" and version ~= "1.0" then error("bad HTTP version " .. version) end

	local hdr = assert(http.read_headers(conn), "bad HTTP headers");
	local body = http.read_body(conn, hdr, closefn);

	return {
		code = tonumber(code),
		headers = hdr,
		body = body,
	};
end

--- @param conn tal.str
--- @param hdr tal.proto.http.headers
function http.write_headers(conn, hdr)
	local txt = conn:to_text();
	for key in hdr:keys() do
		for _, val in ipairs { hdr:get(key) } do
			txt:write(("%s: %s\r\n"):format(key, val));
		end
	end

	txt:write "\r\n";
end
--- @param conn tal.str
--- @param hdr tal.proto.http.headers
--- @param body? false
--- @return tal.str?
--- @overload fun(conn: tal.str, hdr: tal.proto.http.headers, body: true): tal.str
function http.write_body(conn, hdr, body)
	if not body then return nil end

	local len = hdr:get "content-length";
	if len and tonumber(len) then
		local self = setmetatable({ str = conn, n = assert(tonumber(len)) }, str);

		function self:_write(ptr, n)
			if not self.str then error(errors.closed) end
			if n > self.n then n = self.n end
			if n == 0 then return 0 end

			local n = self.str:write(ptr, n);
			self.n = self.n - n;
			return n;
		end
		function self:_flush()
			if not self.str then error(errors.closed) end
			return self.str:flush();
		end
		function self:_close()
			self.str = nil;
		end

		return self:setwbuff(nil, str.chunksize);
	end

	hdr:set("transfer-encoding", "chunked");

	local self = setmetatable({ str = conn }, str);

	function self:_write(ptr, n)
		if self.str == nil then error(errors.closed) end
		if n == 0 then return 0 end

		local txt = self.str:to_text();

		txt:write(("%x\r\n"):format(n));
		self.str:fullwrite(ptr, n);
		txt:write("\r\n");
		return n;
	end
	function self:_flush()
		return self.str:flush();
	end
	function self:_close()
		if not self.str then return end
		local txt = self.str:to_text();
		self.str = nil;

		-- The finalizer of the underlying stream might've been called before us, so we silence the error
		return pcall(txt.write, txt, "0\r\n\r\n");
	end

	return self:setwbuff(nil, str.chunksize);
end
--- @param conn tal.str
--- @param req tal.proto.http.req
--- @param body? boolean
--- @return tal.str?
--- @overload fun(conn: tal.str, req: tal.proto.http.req, body: true): tal.str
function http.write_req(conn, req, body)
	req.body = http.write_body(conn, req.headers, body);

	local strpath = req.path;
	if type(strpath) ~= "string" then
		strpath = url.new {
			segs = strpath.segs,
			is_dir = strpath.is_dir,
		};

		if #strpath.segs == 0 and not strpath.is_dir then
			strpath = "/";
		else
			strpath = strpath:tostring();
		end
	end
	conn:to_text():write(("%s %s HTTP/1.1\r\n"):format(req.method, strpath));
	http.write_headers(conn, req.headers);

	return req.body;
end
--- @param conn tal.str
--- @param res tal.proto.http.res
--- @param body? boolean
--- @return tal.str?
--- @overload fun(conn: tal.str, res: tal.proto.http.res, body: true): tal.str
function http.write_res(conn, res, body)
	res.body = http.write_body(conn, res.headers, body);

	conn:to_text():write(("HTTP/1.1 %d %s\r\n"):format(res.code, codes_msgs[res.code] or "Unknown"));
	http.write_headers(conn, res.headers);

	return res.body;
end

return http;
