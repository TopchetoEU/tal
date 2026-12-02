-- Pre-compiler module: Don't use non-standard syntax

local node = {};

--- @class node.base
--- @field loc? tal.compiler.loc_lazy

--- @class node.error: node.base
--- @field type "error"

--- @class node.decl: node.base
--- @field type "decl"
--- @field pre boolean
--- @field names node.name[]
--- @field values? node.exp[]

--- @class node.assign: node.base
--- @field type "assign"
--- @field targets node.assign_target[]
--- @field values node.exp[]

--- @class node.if: node.base
--- @field type "if"
--- @field conds node.exp[]
--- @field bodies node.body[]
--- @field default? node.body

--- @class node.while: node.base
--- @field type "while"
--- @field cond node.exp
--- @field body node.body

--- @class node.for: node.base
--- @field type "for"
--- @field name node.name
--- @field first node.exp
--- @field last node.exp
--- @field step? node.exp
--- @field body node.body

--- @class node.for_in: node.base
--- @field type "for_in"
--- @field names node.name[]
--- @field values node.exp[]
--- @field body node.body

--- @class node.repeat: node.base
--- @field type "repeat"
--- @field cond node.exp
--- @field body node.body

--- @class node.scope: node.base
--- @field type "scope"
--- @field body node.body

--- @class node.return: node.base
--- @field type "return"
--- @field vals node.exp[]

--- @class node.break: node.base
--- @field type "break"

--- @class node.continue: node.base
--- @field type "continue"

--- @class node.goto: node.base
--- @field type "goto"
--- @field target node.label

--- @class node.label: node.base
--- @field type "label"
--- @field name string

--- @class node.call: node.base
--- @field type "call"
--- @field func node.exp
--- @field args node.exp[]

--- @class node.method: node.base
--- @field type "method"
--- @field obj node.exp
--- @field name string
--- @field args node.exp[]

--- @class node.index: node.base
--- @field type "index"
--- @field obj node.exp
--- @field key node.exp

--- @class node.op: node.base
--- @field type "op"
--- @field op integer
--- @field a node.exp
--- @field b? node.exp

--- @class node.paren: node.base
--- @field type "paren"
--- @field val node.exp


--- @class node.func: node.base
--- @field type "func"
--- @field def_end? tal.compiler.loc_lazy
--- @field args node.name[]
--- @field var boolean
--- @field body node.body

--- @class node.table: node.base
--- @field type "table"
--- @field keys node.exp[]
--- @field vals node.exp[]
--- @field arr node.exp[]

--- @class node.name: node.base
--- @field type "name"
--- @field name string
--- @field global boolean

--- @class node.var: node.base
--- @field type "var"
--- @field name node.name

--- @class node.nil: node.base
--- @field type "nil"

--- @class node.args: node.base
--- @field type "args"

--- @class node.str: node.base
--- @field type "str"
--- @field val string

--- @class node.bool: node.base
--- @field type "bool"
--- @field val boolean

--- @class node.int: node.base
--- @field type "int"
--- @field val integer

--- @class node.fl: node.base
--- @field type "fl"
--- @field val number

--- @alias node.exp node.func | node.call | node.method | node.index | node.op | node.table | node.var | node.args | node.nil | node.str | node.bool | node.fl | node.int | node.paren | node.error
--- @alias node.assign_target node.index | node.name
--- @alias node.stm node.decl | node.assign | node.if | node.while | node.repeat | node.for | node.for_in | node.scope | node.return | node.break | node.continue | node.call | node.goto | node.label
--- @alias node node.stm | node.exp | node.name

--- @alias node.body node.stm[]

node.ops = {
	PREC_PAREN = -100,
	PREC_CONST = -50,

	POW = 1,

	NOT = 2,
	NEG = 3,
	LEN = 4,
	B_NEG = 5,

	MUL = 10,
	DIV = 11,
	MOD = 12,
	IDIV = 13,

	ADD = 14,
	SUB = 15,

	CAT = 16,

	B_SHL = 21,
	B_SHR = 22,
	B_AND = 23,
	B_OR = 24,
	B_XOR = 25,

	EQ = 30,
	NEQ = 31,
	LE = 32,
	GR = 33,
	LEQ = 34,
	GREQ = 35,

	AND = 36,
	OR = 37,

	PREC_NONE = 100,
};

--- @param arr node.stm[]
function node.body(arr)
	return arr --[[@as node.body]];
end

--- @param loc? tal.compiler.loc_lazy
function node.error(loc)
	return { type = "error", loc = loc } --[[@as node.error]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param pre? boolean If the variables are declared before or after the values
--- @param values? node.exp[]
function node.decl(loc, pre, names, values)
	return { type = "decl", loc = loc, pre = pre or false, names = names, values = values } --[[@as node.decl]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param targets node.assign_target[]
--- @param values node.exp[]
function node.assign(loc, targets, values)
	return { type = "assign", loc = loc, targets = targets, values = values } --[[@as node.assign]];
end

--- @param loc? tal.compiler.loc_lazy
--- @param conds node.exp[]
--- @param bodies node.body[]
--- @param default? node.body
function node._if(loc, conds, bodies, default)
	return { type = "if", loc = loc, conds = conds, bodies = bodies, default = default } --[[@as node.if]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param cond node.exp
--- @param body node.body
function node._while(loc, cond, body)
	return { type = "while", loc = loc, cond = cond, body = body } --[[@as node.while]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param cond node.exp
--- @param body node.body
function node._repeat(loc, cond, body)
	return { type = "repeat", loc = loc, cond = cond, body = body } --[[@as node.repeat]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param name node.name
--- @param first node.exp
--- @param last node.exp
--- @param step? node.exp
--- @param body node.body
function node._for(loc, name, first, last, step, body)
	return { type = "for", loc = loc, name = name, first = first, last = last, step = step, body = body } --[[@as node.for]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param names node.name[]
--- @param values node.exp[]
--- @param body node.body
function node.for_in(loc, names, values, body)
	return { type = "for_in", loc = loc, names = names, values = values, body = body } --[[@as node.for_in]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param body node.body
function node.scope(loc, body)
	return { type = "scope", loc = loc, body = body } --[[@as node.scope]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param vals node.exp
function node._return(loc, vals)
	return { type = "return", loc = loc, vals = vals } --[[@as node.return]];
end
--- @param loc? tal.compiler.loc_lazy
function node._break(loc)
	return { type = "break", loc = loc } --[[@as node.break]];
end
--- @param loc? tal.compiler.loc_lazy
function node._continue(loc)
	return { type = "continue", loc = loc } --[[@as node.continue]];
end
--- @param loc? tal.compiler.loc_lazy
function node._goto(loc, target)
	return { type = "goto", target = target, loc = loc } --[[@as node.goto]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param name string
function node.label(loc, name)
	return { type = "label", name = name, loc = loc } --[[@as node.label]];
end

--- @param name string
--- @param global boolean
function node.name(loc, name, global)
	return { type = "name", loc = loc, name = name, global = global } --[[@as node.name]];
end
--- @param name node.name
function node.var(loc, name)
	return { type = "var", loc = loc, name = name } --[[@as node.var]];
end
--- @param loc? tal.compiler.loc_lazy
function node.args(loc)
	return { type = "args", loc = loc } --[[@as node.args]];
end
--- @param loc? tal.compiler.loc_lazy
function node._nil(loc)
	return { type = "nil", loc = loc } --[[@as node.nil]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param val boolean
function node.bool(loc, val)
	return { type = "bool", loc = loc, val = val } --[[@as node.bool]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param val string
function node.str(loc, val)
	return { type = "str", loc = loc, val = val } --[[@as node.str]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param val integer
function node.int(loc, val)
	return { type = "int", loc = loc, val = val } --[[@as node.int]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param val number
function node.fl(loc, val)
	return { type = "fl", loc = loc, val = val } --[[@as node.fl]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param op integer
--- @param a node.exp
--- @param b? node.exp
function node.op(loc, op, a, b)
	return { type = "op", loc = loc, op = op, a = a, b = b } --[[@as node.op]];
end

--- @param loc? tal.compiler.loc_lazy
--- @param val node.exp
function node.paren(loc, val)
	return { type = "paren", loc = loc, val = val } --[[@as node.paren]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param def_end? tal.compiler.loc_lazy
--- @param args node.name[]
--- @param var boolean
--- @param body node.body
function node.func(loc, def_end, args, var, body)
	return { type = "func", loc = loc, def_end = def_end, args = args, var = var, body = body } --[[@as node.func]];
end

--- @param loc? tal.compiler.loc_lazy
--- @param func node.exp
--- @param args node.exp[]
function node.call(loc, func, args)
	return { type = "call", loc = loc, func = func, args = args } --[[@as node.call]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param obj node.exp
--- @param name string
--- @param args node.exp[]
function node.method(loc, obj, name, args)
	return { type = "method", loc = loc, obj = obj, name = name, args = args } --[[@as node.method]];
end
--- @param loc? tal.compiler.loc_lazy
--- @param keys node.exp[]
--- @param vals node.exp[]
--- @param arr node.exp[]
function node.table(loc, keys, vals, arr)
	return { type = "table", loc = loc, keys = keys, vals = vals, arr = arr } --[[@as node.table]];
end

--- @param loc? tal.compiler.loc_lazy
--- @param obj node.exp
--- @param key node.exp
function node.index(loc, obj, key)
	return { type = "index", loc = loc, obj = obj, key = key } --[[@as node.index]];
end

return node;
