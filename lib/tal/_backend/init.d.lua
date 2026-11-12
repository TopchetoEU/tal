--- @meta
--- Declaration file for the expected functions an implementation shall provide

-- All "async" functions can short-circtuit by returning true + the return values.
-- Otherwise, they will return false, and later on, will return the udata + the results from poll()

--- @class tal._backend.fd
local file = {};
--- @param buff ffi.cdata*
--- @param n integer
--- @return fun()? cancel
--- @return integer n
function file:read(udata, buff, n) end
--- @param buff ffi.cdata*
--- @param n integer
--- @return fun()? cancel
--- @return integer n
function file:write(udata, buff, n) end
--- @param offset integer
--- @param buff ffi.cdata*
--- @param n integer
--- @return fun()? cancel
--- @return integer n
function file:pread(udata, offset, buff, n) end
--- @param offset integer
--- @param buff ffi.cdata*
--- @param n integer
--- @return fun()? cancel
--- @return integer n
function file:pwrite(udata, offset, buff, n) end
--- @return fun()? cancel
--- @return true ok
function file:flush(udata) end
--- @return fun()? cancel
--- @return tal.io.stat stat
function file:stat(udata) end
--- @param mode integer
--- @return fun()? cancel
--- @return true ok
function file:chmod(udata, mode) end
--- @param uid integer
--- @param gid integer
--- @return fun()? cancel
--- @return true ok
function file:chown(udata, uid, gid) end
function file:close() end

--- @class tal._backend.dir
local dir = {};

--- @return fun()? cancel
--- @return boolean? ok
--- @return string name
function dir:next(udata) end
function dir:close() end

--- @class tal._backend.server
local server = {};
--- @return fun()? cancel
--- @return boolean? ok
--- @return tal._backend.fd client
--- @return string ip
--- @return integer port
function server:next(udata) end
function server:close() end

--- @class tal._backend.iterenv
local iterenv = {};
--- @return string
function iterenv:next() end
function iterenv:close() end

--- @class tal._backend.process
local process = {};
--- @return fun()? cancel
--- @return boolean? ok
--- @return integer code
function process:wait(udata) end
-- TODO: add close()
-- function process:close() end

--- @class tal._backend.ttyraw
local ttyraw = {};
function ttyraw:close() end

--- @class tal._backend
--- @field stdin tal._backend.fd
--- @field stdout tal._backend.fd
--- @field stderr tal._backend.fd
local _backend = {};

--- Converts an OS fd to a stream
--- @param fd integer | ffi.cdata*
--- @param owned boolean
--- @return tal._backend.fd file
function _backend:openfd(fd, owned) end

--- @param path string
--- @param flags tal.io.open_flags
--- @param mode integer
--- @return fun()? cancel
--- @return boolean? ok
--- @return tal._backend.fd file
function _backend:open(udata, path, flags, mode) end
--- @param path string
--- @param mode integer
--- @return fun()? cancel
--- @return boolean? ok
function _backend:mkdir(udata, path, mode) end
--- @param path string
--- @return fun()? cancel
--- @return boolean? ok
--- @return tal._backend.dir dir
function _backend:opendir(udata, path) end

--- @param src string
--- @param dst string
--- @return fun()? cancel
--- @return boolean? ok
function _backend:symlink(udata, src, dst) end
--- @param src string
--- @param dst string
--- @return fun()? cancel
--- @return boolean? ok
function _backend:hardlink(udata, src, dst) end
--- @param path string
--- @return fun()? cancel
--- @return boolean? ok
--- @return string res
function _backend:readlink(udata, path) end
--- @param path string
--- @return fun()? cancel
--- @return boolean? ok
function _backend:remove(udata, path) end

--- @param addr string
--- @param port integer
--- @param protocol "tcp" | "udp"
--- @return fun()? cancel
--- @return boolean? ok
--- @return tal._backend.fd client
function _backend:connect(udata, addr, port, protocol) end
--- @param addr string
--- @param port integer
--- @param protocol "tcp" | "udp"
--- @param max_n integer
--- @return fun()? cancel
--- @return boolean? ok
--- @return tal._backend.server server
function _backend:bind(udata, addr, port, protocol, max_n) end
--- @param name string
--- @param flags tal.os.net.addrinfo_flags
--- @return fun()? cancel
--- @return boolean? ok
--- @return string[] addrs
function _backend:getaddrinfo(udata, name, flags) end

--- @param argv string[]
--- @param env { [string]: string, [integer]: { [1]: string, [2]: string } }
--- @param cwd? string
--- @param stdin? boolean
--- @param stdout? boolean
--- @param stderr? boolean
--- @return tal._backend.process proc
--- @return tal._backend.fd? stdin
--- @return tal._backend.fd? stdout
--- @return tal._backend.fd? stderr
function _backend:spawn(udata, argv, env, cwd, stdin, stdout, stderr) end

--- @param signal tal.signal
--- @return true
function _backend:sig_on(signal) end
--- @param signal tal.signal
--- @return true
function _backend:sig_off(signal) end
--- @return fun()? cancel
--- @return boolean? ok
--- @return tal.signal
function _backend:sig_wait(udata) end

--- @param kind "real" | "mono" | "cpu"
--- @return number
function _backend:time(kind) end

--- @param type "home" | "config" | "data" | "cache" | "runtime" | "cwd"
--- @return string
function _backend:getpath(type) end
--- @param name string
--- @return string
function _backend:env_get(name) end
--- @param name string
--- @param val string
--- @return true
function _backend:env_set(name, val) end
--- @return tal._backend.iterenv
function _backend:iterenv() end

--- @param fd tal._backend.fd
--- @return tal._backend.ttyraw
function _backend:ttyraw(fd) end

--- Returns a callback + arguments to be called if successful
--- Returns nil
--- Returns nil + an error message if an error occurred
--- @param timeout? number
--- @return any udata
--- @return boolean ok
--- @return ...
function _backend:next(timeout) end

return _backend;
