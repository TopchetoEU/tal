--- @type tal._backend

local yaooi = require "tal._backend.libyaooi";
if yaooi ~= true then return yaooi() end

error "no backend found";
