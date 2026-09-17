module lowerer

import nodes
import oberon_nodes

const mp := {
	'int': oberon_nodes.BasicType.longint
}

// scope for functions
struct Symbol {
	name string
	id int
	prefix int // ?
}

pub struct Context {
mut:
	symbols []Symbol
	scope int = -1
	start_index []int
}

fn (mut ctx Context) add_symbol(name string) Symbol {
	mut id := 0
	mut prefix := 0
	if s := ctx.find_symbol(name) {
		id = s.id + 1
		prefix = s.prefix + 1
	}

	symb := Symbol {
		name : name
		id : id
		prefix : prefix
	}

	ctx.symbols << symb
	return symb
}

fn (ctx Context) find_symbol(name string) ?Symbol {
	symbs := ctx.symbols
	for i := symbs.len - 1; i >= 0; i-- {
		if symbs[i].name == name {
			return symbs[i]
		}
	}
	return none
}

fn (mut ctx Context) start_context() {
	ctx.scope++
	ctx.start_index << ctx.symbols.len
}

fn (mut ctx Context) end_context() {
	idx := ctx.start_index.pop()
	ctx.symbols.delete_many(idx, ctx.symbols.len - idx)
	ctx.scope--
}

// takes c_node, outputs Oberon node
pub fn lower(c_node nodes.IRNode, mut ctx Context) {
	// println('ctx is ${ctx}')

	match c_node {
		nodes.FuncNode {
			ctx.start_context()
			lower_func_node(c_node, mut ctx)
			ctx.end_context()
		}
		nodes.DeclNode {
			for var_decl in c_node.vars {
				lower(var_decl, mut ctx)
			}
		}
		nodes.VarDecl {
			var_decl := lower_var_decl_lhs(c_node.lhs, mut ctx)
			println('lowered lhs is: ${var_decl}')

			if rhs := c_node.value {
				assign := lower_var_decl_rhs(rhs, c_node.lhs.type)
				println('lowered rhs is: ${assign}')
			}
		}
		nodes.ForNode { // for testing, not final version
			ctx.start_context()
			lower(c_node.body, mut ctx)
			ctx.end_context()
		}
		nodes.CompoundNode {
			println('lowering cmpd node')
			for stmt in c_node.statements {
				lower(stmt, mut ctx)
			}
		}
		else {
			println('unknown lowering')
		}
	}
}

fn get_cast_type(type string, expected_type string) oberon_nodes.CastType {
	if type == expected_type {
		return oberon_nodes.CastType.none
	}
// give warning if not good cast
	if type == 'int' {
		if expected_type == 'char' {
			return oberon_nodes.CastType.int_to_char
		}
	} else if type == 'char' {
		if expected_type == 'int' {
			return oberon_nodes.CastType.char_to_int
		}
	}

	println('unknown cast from ${type} to ${expected_type}')
	return oberon_nodes.CastType.none
}

// todo: add support for RHS / (SimpleRHS + BinaryOp)
fn lower_var_decl_rhs(var_decl_rhs nodes.RHS, expected_type string) oberon_nodes.Expression {
	mut ans := oberon_nodes.Expression{}
	match var_decl_rhs {
		nodes.SimpleRHS {
			cast_type := get_cast_type(var_decl_rhs.type, expected_type)
			ans = oberon_nodes.SimpleExpression {
				value: var_decl_rhs.value
				cast: cast_type
			}
		}
		nodes.BinaryOp {
			ans = binary_op_to_binary_expression(var_decl_rhs, expected_type)
		}
		nodes.FuncCall {
			ans = func_call_to_function_call(var_decl_rhs, expected_type)
		}
		else {
			println('unknown rhs lowering type ${var_decl_rhs}')
		}
	}

	return ans
}

fn func_call_to_function_call(node nodes.FuncCall, expected_type string) oberon_nodes.FunctionCall {
	mut function_call := oberon_nodes.FunctionCall {
		name: node.name
		cast: get_cast_type(node.return_type, expected_type)
	}

	mut params := []oberon_nodes.CallParameter{}
	for param in node.params {
		expr := lower_var_decl_rhs(param.argument, param.expected_type)
		prm := oberon_nodes.CallParameter {
			argument: expr
		}
		params << prm
	}

	function_call.params = params
	return function_call
}

fn binary_op_to_binary_expression(node nodes.BinaryOp, expected_type string) oberon_nodes.BinaryExpression {
	mut bin_expr := oberon_nodes.BinaryExpression {}
	if op := node.operator {
		bin_expr.operator = op

		if left := node.left {
			l := binary_op_to_binary_expression(left, expected_type)
			bin_expr.left = &l
		}

		if right := node.right {
			r := binary_op_to_binary_expression(right, expected_type)
			bin_expr.right = &r
		}
	} else {
		val := node.value or { panic('error in binary_op_to_binary_expression') }
		bin_expr.value = lower_var_decl_rhs(val, expected_type)
	}

	return bin_expr
}


// todo: global scopes
fn lower_var_decl_lhs(var_decl_lhs nodes.LHS, mut ctx Context) oberon_nodes.VarDecl {
	assert var_decl_lhs.base is string, 'lhs base is not string in var_decl'
	base := var_decl_lhs.base as string

	ctx.add_symbol(base)

	assert var_decl_lhs.deref_level == 0, 'lhs deref_level is not 0 in var_decl'

	decl := oberon_nodes.VarDecl {
		identdef: oberon_nodes.IdentDef {
			name: base
			// scope:
		}
		type : mp[var_decl_lhs.type]
	}

	return decl
}

// todo
fn lower_func_node(func_node nodes.FuncNode, mut ctx Context) {
	println('lowering func node')

	lower(func_node.body, mut ctx)
}
