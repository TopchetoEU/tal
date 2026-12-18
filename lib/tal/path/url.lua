local buffer = require "string.buffer";
local sig = require "tal.sig";
local unix_path = require "tal.path.unix";

--- @class tal.path.url: tal.path.unix
--- @field scheme? string
--- @field username? string
--- @field password? string
--- @field host? string
--- @field port? integer
--- @field params table<string, string | true>
---
--- @operator add(tal.path | string): tal.path.url
--- @operator div(tal.path | string): tal.path.url
--- @operator sub(tal.path | string): tal.path.url
--- @operator concat(tal.path): tal.path
--- @operator concat(tal.path.url | string): tal.path.url
local url = setmetatable({}, unix_path);
url.__index = url;
url.__metatable = "tal.path.url";
url.__add = url.__add;
url.__sub = url.__sub;
url.__div = url.__div;
url.__concat = url.__concat;
url.__tostring = url.__tostring;

function url.encode(data)
	data = tostring(data);
	return (data:gsub("[^a-zA-Z0-9%-%.%+_]", function (c)
		return "%" .. ("%.2X"):format(string.byte(c));
	end));
end
function url.encode_path(data)
	data = tostring(data);
	return (data:gsub("[^/a-zA-Z0-9%-%.%+_]", function (c)
		return "%" .. ("%.2X"):format(string.byte(c));
	end));
end
function url.encode_param_key(data)
	data = tostring(data);
	return (data:gsub("[^%?=/&a-zA-Z0-9%-%.%+_]", function (c)
		return "%" .. ("%.2X"):format(string.byte(c));
	end));
end
function url.encode_param(data)
	data = tostring(data);
	return (data:gsub("[^%?/&a-zA-Z0-9%-%.%+_]", function (c)
		return "%" .. ("%.2X"):format(string.byte(c));
	end));
end

--- @return string
function url.decode(data)
	return (data:gsub("%%([a-zA-Z0-9][a-zA-Z0-9])", function (val)
		return string.char(assert(tonumber(val, 16)));
	end));
end

function url.encode_body(body)
	local parts = {};
	local passed = {};

	for i = 1, #body do
		local k, v = body[i], body[body[i]];
		if v == nil then v = true end

		if v then
			if v == true then
				table.insert(parts, url.encode_param_key(k));
			elseif v then
				table.insert(parts, url.encode_param_key(k) .. "=" .. url.encode_param(v));
			end
		end

		passed[body[i]] = true;
	end

	for k, v in pairs(body) do
		if type(k) == "string" and v and not passed[k] then
			if v == true then
				table.insert(parts, url.encode_param_key(k));
			elseif v then
				table.insert(parts, url.encode_param_key(k) .. "=" .. url.encode_param(v));
			end
		end
	end

	return table.concat(parts, "&");
end

--- @param raw string
--- @return table<string, string | true>
function url.parse_params(raw)
	if raw:find "^%?" then
		raw = raw:sub(2);
	end

	local res = {};

	for part in raw:gmatch "[^&]+" do
		local k, v = part:match "(.-)=(.*)";
		if not k then
			res[part] = true;
			table.insert(res, part);
		else
			res[k] = url.decode(v);
			table.insert(res, k);
		end
	end

	return res;
end

--- @param raw string
function url.parse_path(raw)
	local path = raw;
	local params;

	local q_i = raw:find "%?";
	if q_i then
		params = url.parse_params(raw:sub(q_i));
		path = raw:sub(1, q_i - 1);
	else
		params = {};
	end

	path = url.decode(path);
	return unix_path.parse(path), params;
end


--- @param src? table
--- @param dst? table
--- @return tal.path.url
function url.new(src, dst)
	dst = dst or setmetatable({}, url);
	unix_path.new(src, dst);

	if src and src.params then
		dst.params = table.copy(src.params);
	else
		dst.params = {};
	end

	if not dst.backs then
		if src and src.scheme then dst.scheme = src.scheme end
		if src and src.host then
			dst.host = src.host;
			dst.username = src.username;
			dst.password = src.password;
			dst.port = src.port;
		end
	end

	return dst;
end
--- @param raw string
--- @return tal.path.url
function url.parse(raw)
	local scheme, username, password, host, port, path;

	local l;
	local i = 1;

	scheme, l = raw:match("^([%w%d_%-]+):()", i);
	i = l or i;

	if raw:match("^//", i) then
		i = i + 2;
		username, password, l = raw:match("^(.-):(.-)@()", i);
		i = l or i;

		if username then
			username = url.decode(username);
			password = url.decode(password);
		end

		host, i = raw:match("^([^:/]*)()", i);
		port, l = raw:match("^:(%d+)()", i);
		i = l or i;

		if host then
			host = url.decode(host);
		end
		if port then
			port = tonumber(port);
		end

		if i > #raw then
			return setmetatable({
				scheme = scheme,
				username = username,
				password = password,
				host = host,
				port = tonumber(port),
				segs = {},
				params = {}
			}, url);
		end

		i = raw:match("^()/", i);
	end

	if not i then sig.error("raw", "invalid URL syntax") end

	path = raw:sub(i);
	local path, params = url.parse_path(path);

	return setmetatable({
		scheme = scheme,
		username = username,
		password = password,
		host = host,
		port = port,
		backs = path.backs,
		segs = path.segs,
		is_dir = path.is_dir,
		params = params,
	}, url);
end
local function path_tostring(self, prefix)
	if #self.segs == 0 then
		if self.backs == nil then
			if prefix then
				return self.is_dir and "/" or "";
			else
				return self.is_dir and "/" or "/.";
			end
		elseif self.backs == 0 then
			return self.is_dir and "./" or "";
		else
			local res = (".."):rep(self.backs, "/");
			return self.is_dir and res .. "/" or res;
		end
	end

	local res = self.backs and ("../"):rep(self.backs) or "/";
	local str = buffer.new();

	for i = 1, #self.segs do
		if i ~= 1 then str:put("/") end
		str:put(url.encode(self.segs[i]));
	end

	if self.is_dir then
		return res .. str .. "/";
	else
		return res .. str;
	end
end
function url:tostring()
	local res = buffer.new();

	if self.backs then
		res:put(path_tostring(self));
	else
		if self.scheme then
			res:put(self.scheme, ":");
		end

		if self.host then
			res:put("//");
			if self.username and self.password then
				res:put(self.username, ":", self.password, "@");
			end

			res:put(self.host);

			if self.port then
				res:put(":", self.port);
			end
		end

		res:put(path_tostring(self, #res > 0));
	end

	local encoded = url.encode_body(self.params);
	if #encoded > 0 then
		res:put("?", encoded);
	end

	return tostring(res);
end
--- Strips the url to a path-only url. Can be used in a HTTP request
function url:topath()
	return url.new {
		segs = self.segs,
		is_dir = #self.segs == 0 or self.is_dir,
		params = self.params,
	};
end
--- @param other tal.path.url
function url:append_path(other)
	unix_path.append_path(self, other);
	self.params = other.params;
end
--- @param prev tal.path.url
function url:overlay_root(prev)
	if not self.scheme then
		self.scheme = prev.scheme;
	end

	if not self.host then
		self.host = prev.host;
		self.username = prev.username;
		self.password = prev.password;
		self.port = prev.port;
	end
end

return url;
