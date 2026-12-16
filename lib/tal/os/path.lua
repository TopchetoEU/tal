local jit = require "jit";
local path;

if jit.os == "Windows" then
	path = require "tal.path.dos";
else
	path = require "tal.path.unix";
end

return path;
