--- @class function: functionlib
--- @class functionlib
local functionlib = {};
functionlib.__metatable = "function";

debug.setmetatable(debug.setmetatable, functionlib);

return functionlib;
