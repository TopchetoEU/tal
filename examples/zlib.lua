local zlib = require "tal.proto.zlib";
local mem = require "tal.str.mem";
local fs = require "tal.fs";
local path = require "tal.os.path";

local function compress(data, level)
	return zlib.deflate_reader { backend = mem.from(data), format = "raw", level = level }:to_string();
end
return function (fname)
	if fname == "--help" then
		print "Compresses a file with each zlib level and outputs the result size and coefficient";
		print "examples.zlib <file name>";
	end
	local data;
	if fname == "-" then
		data = io.stdin:read "a";
	else
		fname = path.parse(fname);
		data = fs.open(fname):to_string();
	end

	print "LVL %      IN           OUT";

	for level = 0, 9 do
		local res = #compress(data, level);
		print(("%d   %5.1f%% %-12d %-12d"):format(level, res * 100. / tonumber(#data), #data, res));
	end
end
