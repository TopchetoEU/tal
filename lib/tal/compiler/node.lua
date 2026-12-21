-- Pre-compiler module: Don't use non-standard syntax

local node = {};

--- @class node.base
--- @field loc? tal.errors.loc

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
--- @field def_end? tal.errors.loc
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

return node;
