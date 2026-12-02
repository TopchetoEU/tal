local backend = require "tal._backend";
local sig = require "tal.sig";
local env = {};

--- @param key string
function env.get(key)
	sig.str(key, "key");
	return backend:env_get(key)
end
--- @param key string
--- @param val string
function env.set(key, val)
	sig.str(key, "key");
	sig.str(val, "val");
	return backend:env_set(key, val)
end
--- @return fun(self: tal._backend.iterenv): string?, string?
--- @return tal._backend.iterenv
function env.iter()
	return function (self)
		local res = self:next();
		if not res then return end

		local k, v = res:match "^(.-)=(.*)$";
		if k then
			return k, v;
		else
			return res;
		end
	end, backend:iterenv();
end

--- A map-like representation of the environment
--- @class tal.os.env.map
env.map = setmetatable({}, {
	__index = function (self, k)
		return env.get(k);
	end,
	__newindex = function (self, k, v)
		env.set(k, v);
	end,
	__pairs = function (t)
		return env.iter();
	end,
	__metatable = "tal.os.env.map",
	__is = function (name) return name == "tal.os.env.map" end

});

return env;
