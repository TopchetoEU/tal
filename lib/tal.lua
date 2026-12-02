#!/bin/env luajit

--- @type string
local root = arg[0]:match "^(.-)[\\/]*[^\\/]+[\\/]*$" or error "invalid arg[0]";

local env = dofile(root .. "/tal/bootstrap.lua")(root);
return env.require "tal.entry"("tal.cli", ...);
