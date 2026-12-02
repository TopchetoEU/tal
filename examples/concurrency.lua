local loop = require "tal.loop";
local time = require "tal.os.time";
local fetch = require "tal.proto.http.fetch";

return function (fn)
	loop.fork(function ()
		local f = assert(io.open("test2.lua", "r"));

		for line in f:lines() do
			print("+++++++", line);
		end

		f:close();
	end);
	loop.fork(function ()
		local f = assert(io.open("test3.lua", "r"));

		for line in f:lines() do
			print("=======", line);
		end

		f:close();
	end);
	loop.fork(function ()
		local res = assert(fetch "https://topcheto.eu");
		for el in res.body:to_text():lines(32, true) do
			print("```````", el);
		end
		res.body:close();
	end);
	loop.fork(function ()
		local res = assert(fetch "https://google.com");
		for el in res.body:to_text():lines(32, true) do
			print("```````", el);
		end
		res.body:close();
	end);
	loop.fork(function ()
		for _ in time.timer(.01) do
			print("!!!!", ("%.2f"):format(time.time "mono"));
		end
	end):daemon(true);

end
