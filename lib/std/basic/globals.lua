_TAL = "0.5.4-beta";

_G._ENV = _G;

-- First, we import package to load all further packages using our require functions
package = require "std.package";
require = package.require;
require_alt = package.require;

local printing = require "std.con.printing";

print = printing.print;
pprint = printing.pprint;
eprint = printing.eprint;

-- Then, we import our ffi, to add our custom load function (without it, everything breaks)
require "nat.ffi";

errors = require "std.errors";
load = require "std.compiler.load";
is = require "std.basic.is";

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

debug = require "std.basic.debug";
table = require "std.basic.table";
io = require "std.io";
os = require "std.os";
jit = require "jit";
bit = require "bit";
utf8 = require "std.fmt.utf8";
string = require "std.basic.string";
number = require "std.basic.number";
boolean = require "std.basic.boolean";
coroutine = require "std.basic.coroutine";
require "std.basic.nil";
require "std.basic.function";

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
