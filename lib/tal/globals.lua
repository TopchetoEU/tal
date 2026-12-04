_TAL = "0.6.1-beta";

_G._ENV = _G;

-- First, we import package to load all further packages using our require functions
package = require "tal.package";
require = package.require;
require_alt = package.require;

local printing = require "tal.con.printing";

print = printing.print;
pprint = printing.pprint;
eprint = printing.eprint;

-- Then, we import our ffi, to add our custom load function (without it, everything breaks)
require "nat.ffi";

errors = require "tal.errors";
load = require "tal.compiler.load";
is = require "tal.is";

newproxy = newproxy;
getfenv = getfenv;
setfenv = setfenv;

exit = os.exit;
--- Use this when untying recursive loops
--- Helps out mklua
unpack = table.unpack;

assert = errors.assert;
error = errors.throw;
throw = errors.throw;

spcall = errors.spcall;
sxpcall = errors.sxpcall;
catch = errors.catch;
ensure = errors.ensure;

debug = require "tal.debug";
table = require "tal.table";
io = require "tal.io";
os = require "tal.os";
jit = require "jit";
bit = require "bit";
utf8 = require "tal.fmt.utf8";
string = require "tal.string";
number = require "tal.number";
boolean = require "tal.boolean";
coroutine = require "tal.coroutine";
require "tal.nil";
require "tal.function";

package.loaded.io = io;
package.loaded.os = os;
package.loaded.debug = debug;
package.loaded.string = string;
package.loaded.coroutine = coroutine;
package.loaded.table = table;
package.loaded.utf8 = utf8;

function loadfile(filename, mode, env)
	return load(io.lines(filename, "c"), "@" .. filename, mode, env);
end
function loadstring(str, mode, env)
	return load(str, str, mode, env);
end
function dofile(filename, mode, env)
	return errors.assert(loadfile(filename, mode, env))();
end

return _G;
