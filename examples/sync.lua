-- An example use of tal's pipes

local pipe = require "std.sync.pipe";
local loop = require "std.loop";

return function()
	loop.fork(function()
		local pin = pipe.new();
		local pout = pipe.new();

		loop.fork(function()
			while true do
				local num = pin:read();
				if not num then break end

				pout:write(math.sqrt(num));
			end
		end);

		for i = 1, 2 do
			pin:write(i);
			print("SQRT", pout:read());
		end

		pin:write();
	end);

	loop.fork(function()
		local i = 1;
		while true do
			print(i);
			i += 1;
			loop.rest();
			coroutine.cancelpt();
		end
	end):daemon(true);
end
