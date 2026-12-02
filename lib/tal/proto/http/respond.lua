local http = require "tal.proto.http";
local headers = require "tal.proto.http.headers";
local ffi = require "nat.ffi";

--- @param conn std.str
--- @param code? integer
--- @param hdrs? std.proto.http.headers
--- @param req_hdrs? std.proto.http.headers
--- @param body? string | std.str | fun(): string?
return function (conn, code, hdrs, body, req_hdrs)
	hdrs = hdrs or headers.new();

	local etag = hdrs:get "etag";

	if type(body) == "table" then
		local ok, stat = pcall(body.stat, body);
		if ok then
			if stat.type == "file" then
				if stat.size >= 0 then
					hdrs:set("content-length", stat.size);
				end
			end

			if not etag and stat.mtime >= 0 then
				-- hdrs:set("last-modified", os.date("%a, %d %b %Y %H:%M:%S GMT", stat.mtime));
				-- Im so done with WWW's bullshit
				etag = "\"" .. tostring(stat.mtime) .. "\"";
			end
		end
	end

	if etag then
		hdrs:set("cache-control", "max-age=0, must-revalidate");
		hdrs:set("etag", etag);
	end

	if req_hdrs and etag and req_hdrs:get "if-none-match" == etag then
		if type(body) == "table" then body:close() end

		http.write_res(conn, { code = 304, headers = hdrs });
		return true;
	end

	local body_out = http.write_res(conn, { code = code or 200, headers = hdrs }, body ~= nil);

	if body_out and body then body_out:to_text():pipe(body, true):close() end

	conn:close();
	return true;
end
