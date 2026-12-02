-- Demonstrates tal's concurrent capabilities

local loop = require "tal.loop";
local time = require "tal.os.time";

return function ()
	loop.fork(function ()
		while true do
			time.sleep(.5);
			print("a");
		end
	end)
	loop.fork(function ()
		while true do
			time.sleep(.3333);
			print("b");
		end
	end)
end
