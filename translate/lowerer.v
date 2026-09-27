module lowerer

import nodes
import oberon_nodes
import os

const mp := {
	'char': oberon_nodes.BasicType.char
	'short': oberon_nodes.BasicType.integer
	'int': oberon_nodes.BasicType.longint
	'const int': oberon_nodes.BasicType.longint
	'long': oberon_nodes.BasicType.hugeint
	'float': oberon_nodes.BasicType.real
	'double':  oberon_nodes.BasicType.longreal
}

// scope for functions
struct Symbol {
	name string
	id int
	prefix int // ?
}

fn (symb Symbol) get_name() string {
	if symb.prefix == 0 {
		return symb.name
	}
	return '${symb.name}${symb.prefix}'
}

pub struct Context {
mut:
	symbols []Symbol
	scope int = -1
	start_index []int
// pub mut:
	// file os.File
}

// fn (mut ctx Context) write_to_file(line string) {
	// ctx.file.write_string(line) or {
		// println('failed to write to file')
	// }
// }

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

// not used for now
// pub fn lower_nodes(c_nodes []nodes.IRNode, mut ctx Context) {
// 	for node in c_nodes {
// 		lowerer.lower(node, mut ctx)
// 	}
// }

// takes c_node, outputs Oberon node
pub fn lower(c_node nodes.IRNode, mut ctx Context) []oberon_nodes.OberonIRNode {
	// println('ctx is ${ctx}')
	mut lowered_nodes := []oberon_nodes.OberonIRNode{}

	match c_node {
		nodes.StructNode {
			record := lower_struct_node(c_node)
			lowered_nodes << record
			println('lowered struct: ${record}')
		}
		nodes.EnumNode {
			type, constant := lower_enum_node(c_node)
			println('lowered enum: ${constant}')
			lowered_nodes << type
			lowered_nodes << constant
		}
		nodes.TypedefNode {
			type := lower_typedef_node(c_node)
			lowered_nodes << type
		}
		nodes.FuncNode {
			ctx.start_context()
			// lower_func_node(c_node, mut ctx)
			lowered_nodes << lower(c_node.body, mut ctx)
			ctx.end_context()
		}
		nodes.DeclNode {
			for var_decl in c_node.vars {
				lowered_nodes << lower(var_decl, mut ctx)
			}
		}
		nodes.VarDecl {
			decl_and_init := lower_var_decl(c_node, mut ctx)
			lowered_nodes << decl_and_init.decl
			if list := decl_and_init.init {
				lowered_nodes << list
			}
		}
		nodes.AssignNode {
			if c_node.rhs is nodes.Conditional {
				// need to output if stmt
				println('unknown rhs lowering type: conditional ')
			}

			assignments := lower_assign_node(c_node.lhs, c_node.rhs, c_node.op, mut ctx)
			println('lowered assign node is: ${assignments}')
			lowered_nodes << assignments
		}
		nodes.ForNode { // for testing, not final version
			ctx.start_context()
			lowered_nodes << lower(c_node.body, mut ctx)
			ctx.end_context()
		}
		nodes.CompoundNode {
			println('lowering cmpd node')
			for stmt in c_node.statements {
				lowered_nodes << lower(stmt, mut ctx)
			}
		}
		nodes.IfNode {
			ctx.start_context()
			if_node := lower_if_node(c_node, mut ctx)
			lowered_nodes << if_node
			ctx.end_context()
			println('lowered if node ${if_node}')
		}
		nodes.UnaryOp {
			// i should make sure this is called for standalone ++ or -- operations
			if c_node.operation.len == 2 {
				func_call := lower_increment(c_node, mut ctx)
				lowered_nodes << func_call
			}
		}
		else {
			println('unknown lowering')
		}
	}

	return lowered_nodes
}

fn lower_increment(node nodes.UnaryOp, mut ctx Context) oberon_nodes.FunctionCall {
	assert (node.operation == '--' || node.operation == '++'), 'unary op error'
	mut name := 'INC'
	if node.operation == '--' {
		name = 'DEC'
	}

	// i need to cast to non-floating numeric: short, int, long, short
	expression := lower_rhs(node.variable, 'int', mut ctx)
	assert expression is oberon_nodes.SimpleExpression, 'unary op expr for ++ -- is not simple'

	simple_expression := expression as oberon_nodes.SimpleExpression
	symb := ctx.find_symbol(simple_expression.value) or {panic('symbol not found')}

	call_param := oberon_nodes.CallParameter {
		argument: oberon_nodes.SimpleExpression {
			value: symb.get_name()
		}
		cast: simple_expression.cast
	}

	return oberon_nodes.FunctionCall {
		name: name
		params: [call_param]
	}
}

fn lower_if_node(node nodes.IfNode, mut ctx Context) oberon_nodes.IfStatement {
	mut branches := []oberon_nodes.IfBranch{}

	for branch in node.branches {
		branches << lower_if_branch(branch, mut ctx)
	}

	mut if_stmt := oberon_nodes.IfStatement {
		branches: branches
	}

	if else_body := node.else_body {
		cmpd_node := oberon_nodes.CompoundNode {
			statements: lower(else_body, mut ctx)
		}
		if_stmt.else_body = cmpd_node
	}

	return if_stmt
}

fn lower_if_branch(if_branch nodes.IfBranch, mut ctx Context) oberon_nodes.IfBranch {
	return oberon_nodes.IfBranch {
		condition: lower_rhs(if_branch.condition, 'boolean', mut ctx)
		body: oberon_nodes.CompoundNode {
			statements: lower(if_branch.body, mut ctx)
		}
	}
}

struct DeclAndInit {
pub:
	decl oberon_nodes.VarDecl
mut:
	init ?[]oberon_nodes.Assignment
}

fn lower_var_decl(node nodes.VarDecl, mut ctx Context) DeclAndInit {
	var_decl := lower_var_decl_lhs(node.lhs, mut ctx)
	println('lowered lhs is: ${var_decl}')

	mut result := DeclAndInit {
		decl: var_decl
	}

	if rhs := node.value {
		assignments := lower_assign_node(node.lhs, rhs, '=', mut ctx)
		result.init = assignments
	}

	return result
}

fn lower_typedef_node(node nodes.TypedefNode) oberon_nodes.TypeDecl {
	return oberon_nodes.TypeDecl {
		identdef: oberon_nodes.IdentDef {
			name: node.name
			scope: oberon_nodes.Scope.readwrite // I assume this is global typedef in C
		}
		type: to_oberon_type(node.type)
	}
}

fn lower_enum_node(node nodes.EnumNode) (oberon_nodes.TypeDecl, []oberon_nodes.ConstDecl) {
	type := to_oberon_type(node.type)

	type_decl := oberon_nodes.TypeDecl {
		identdef: oberon_nodes.IdentDef {
			name: node.name
			scope: oberon_nodes.Scope.readwrite // I assume this is global enum in C
		}
		type: type
	}

	mut decls := []oberon_nodes.ConstDecl{}
	mut cur_val := ''

	for constant in node.consts {
		mut const_decl := oberon_nodes.ConstDecl {
			identdef: oberon_nodes.IdentDef {
				name: constant.name
			}
		}

		if const_val := constant.value {
			cur_val = const_val
			const_decl.const_expr = const_val
		} else {
			val := get_next_value_from_type(type, cur_val)
			const_decl.const_expr = val
			cur_val = val
		}

		decls << const_decl
	}

	return type_decl, decls
}

fn get_next_value_from_type(type oberon_nodes.Type, cur_val string) string {
	if type is oberon_nodes.BasicType {
		return 'type="${type}", current_val="${cur_val}", next=...'
	}
	return 'idk'
}

// "[" i "]" { "[" i "]" } eg. [6][N][10]
fn extract_indices(s string) []string {
	mut res := []string{}

	for part in s.split('[')[1..] {
		res << part.all_before(']')
	}

	return res
}

// todo: handle primitive type pointer
fn to_oberon_type(type string) oberon_nodes.Type {
	if basic := mp[type] {
		return basic
	}

	if index := type.index('[') {
		base_type := to_oberon_type(type[..index])
		return oberon_nodes.ArrayType {
			length: extract_indices(type[index..])
			type: base_type
		}
	}

	if type.contains('struct') {
		mut temp := type[7..]
		if type.contains('*') {
			temp = temp[..temp.len - 2]
		} else {
			temp = '${temp}Desc'
		}
		return oberon_nodes.Qualident {
			name: temp
		}
	}

	if type.contains('enum') {
		return oberon_nodes.Qualident {
			name: type.all_after('enum ')
		}
	}

	// pointer can happen here?
	// this could be unknown case
	return oberon_nodes.Qualident {
		name: type
	}
}

fn c_field_to_ob_var_decl(node nodes.StructField) oberon_nodes.VarDecl {
	ans := oberon_nodes.VarDecl {
		identdef: oberon_nodes.IdentDef {
			name: node.name
		}
		type: to_oberon_type(node.type)
	}

	return ans
}

fn lower_struct_node(node nodes.StructNode) []oberon_nodes.TypeDecl {
	// if we use heap allocated for all pointers
	mut defs := []oberon_nodes.TypeDecl{}

	// always adding this becasue strcuts are usually used with pointers
	desc_name := "${node.name}Desc"

	mut def := oberon_nodes.TypeDecl {
		identdef: oberon_nodes.IdentDef {
			name: "${node.name}"
		}
		type: oberon_nodes.PointerType {
			type: oberon_nodes.Qualident {
				name: desc_name
			}
		}
	}
	defs << def

	mut fields := []oberon_nodes.VarDecl{}
	for field in node.fields {
		fields << c_field_to_ob_var_decl(field)
	}

	def = oberon_nodes.TypeDecl {
		identdef: oberon_nodes.IdentDef {
			name: desc_name
		}
		type: oberon_nodes.RecordType {
			fields: fields
		}
	}

	defs << def

	return defs
}

fn lhs_base_string_to_qualident(base string) oberon_nodes.Qualident {
	ans := oberon_nodes.Qualident {
		// not sure about module_name
		name: base
	}
	return ans
}

fn c_step_to_ob_step(node nodes.Access, mut ctx Context) oberon_nodes.Access {
	// get AccessKind from here
	mut kind := oberon_nodes.AccessKind.base
 	mut expr := oberon_nodes.AccessExpr{}
	match node.kind {
		.member {
			assert node.expr is string, 'c_step_to_ob_step: member should be string'
			expr = node.expr as string

			kind = oberon_nodes.AccessKind.member
		}
		.subscript {
			assert node.expr is nodes.RHS, 'c_step_to_ob_step: subscript should be RHS'
			rhs := node.expr as nodes.RHS

			kind = oberon_nodes.AccessKind.subscript
			expr = lower_rhs(rhs, 'int', mut ctx)
		}
		.base {
			assert node.expr is nodes.RHS, 'c_step_to_ob_step: base should be RHS'
			rhs := node.expr as nodes.RHS
			assert rhs is nodes.SimpleRHS, 'c_step_to_ob_step: base should be SimpleRHS'

			kind = oberon_nodes.AccessKind.base
			expr = lower_rhs(rhs, '', mut ctx)
		}
		.parenthesis {
			assert node.expr is nodes.MemSubs, 'c_step_to_ob_step: parenthesis should be MemSubs'
			// need to think about this
			println('unknown: c_step_to_ob_step parenthesis is not implemented')
		}
	}

	ans := oberon_nodes.Access {
		kind: kind
		expr: expr
	}

	return ans
}

fn lhs_base_memsubs_to_memsubs(node nodes.MemSubs, mut ctx Context) oberon_nodes.MemSubs {
	mut ob_steps := []oberon_nodes.Access{}

	for c_step in node.steps {
		ob_step := c_step_to_ob_step(c_step, mut ctx)
		ob_steps << ob_step
	}

	ans := oberon_nodes.MemSubs {
		steps: ob_steps
	}

	return ans
}

fn to_designator(node nodes.LHS, mut ctx Context) oberon_nodes.Designator {
	if node.deref_level != 0 {
		println('unknown: pointers not supported yet')
		return oberon_nodes.Designator{}
	}

	mut base := oberon_nodes.DesignatorBase{}
	mut symbol := Symbol{}
	match node.base {
		string {
			symbol = ctx.find_symbol(node.base) or {panic('assignment with non-declared var')}
			base = lhs_base_string_to_qualident(node.base)
		}
		nodes.MemSubs {
			// symbol here?
			base = lhs_base_memsubs_to_memsubs(node.base, mut ctx)
		}
		nodes.BinaryOp {
			println('unknown: this should be handled in pointers section')
		}
	}

	ans := oberon_nodes.Designator {
		base: base
		symbol_name: symbol.get_name()
	}

	return ans
}

// to transform to INC or binaryOp
const compound_assignment_operators = {
	// arithmetic ops
	'+=': u8(1)
	'-=': 1
	'*=': 1
	'/=': 1
	'%=': 1

	// bitwise ops
	'&=': 1
	'|=': 1
	'^=': 1
	'<<=': 1
	'>>=': 1
}

fn lower_assign_node(lhs nodes.LHS, rhs nodes.RHS, operator string, mut ctx Context) []oberon_nodes.Assignment {
	designator := to_designator(lhs, mut ctx)

	mut assignments := []oberon_nodes.Assignment{}

	if rhs is nodes.InitArrayNode {
		// eg. arr = {1, 2, 3, 4};
		expressions := lower_init_array_node(rhs, lhs.type, mut ctx) // not good method, should change
		println('init array node ${expressions}')

		for expr in expressions {
			assignments << oberon_nodes.Assignment {
				designator: designator
				expression: expr
			}
		}
	} else if rhs is nodes.BinaryOp {
		// eg. a = t = 6; 			 // need 1+ Assignments lower_assign_node()
		if str := rhs.operator {
			if str == '=' {
				println('hello theere')
			}
		}

		// eg. a = t + 6;
		binary_expression := binary_op_to_binary_expression(rhs, lhs.type, mut ctx)

		assignments << oberon_nodes.Assignment {
			designator: designator
			expression: binary_expression
		}
	} else {
		expression := lower_rhs(rhs, lhs.type, mut ctx)

		assignments << oberon_nodes.Assignment {
			designator: designator
			expression: expression
		}
	}

	if operator in compound_assignment_operators {
		// need to transform expression to (designator op expression)
		println('unknown: compound_assignment_operators in binary op')
	}

	return assignments
}

// not good: this is not preserving number of vars in init
fn lower_init_array_node(node nodes.InitArrayNode, expected_type string, mut ctx Context) []oberon_nodes.Expression {
	mut expressions := []oberon_nodes.Expression{}
	println('lowering init_array_node')
	for value in node.values {
		match value {
        	nodes.RHS {
             	expressions << lower_rhs(value, expected_type, mut ctx)
         	}
          	nodes.InitArrayNode {
            	expressions << lower_init_array_node(value, expected_type, mut ctx)
           	}
		}
	}

	return expressions
}

fn get_cast_type(type string, expected_type string) oberon_nodes.CastType {
	if type == expected_type || expected_type == '' {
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

fn lower_rhs(var_decl_rhs nodes.RHS, expected_type string, mut ctx Context) oberon_nodes.Expression {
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
			ans = binary_op_to_binary_expression(var_decl_rhs, expected_type, mut ctx)
		}
		nodes.FuncCall {
			ans = func_call_to_function_call(var_decl_rhs, expected_type, mut ctx)
		}
		nodes.MemSubs {
			mut memsubs := lhs_base_memsubs_to_memsubs(var_decl_rhs, mut ctx)
			memsubs.cast = get_cast_type(var_decl_rhs.type, expected_type)
			ans = memsubs
		}
		nodes.UnaryOp {
			println('lowering unary op')
			// ++ -- becomes binaryOp
			// & becomes SYSTEM.ADR

			if var_decl_rhs.operation == '-' {
				ans = oberon_nodes.Negation {
					expression: lower_rhs(var_decl_rhs.variable, expected_type, mut ctx)
				}
			} else {
				println('unknown unaryOp rhs lowering type ${var_decl_rhs}')
			}
		}
		else {
			println('unknown rhs lowering type ${var_decl_rhs}')
		}
	}

	return ans
}

fn func_call_to_function_call(node nodes.FuncCall, expected_type string, mut ctx Context) oberon_nodes.FunctionCall {
	mut function_call := oberon_nodes.FunctionCall {
		name: node.name
		cast: get_cast_type(node.return_type, expected_type)
	}

	mut params := []oberon_nodes.CallParameter{}
	for param in node.params {
		expr := lower_rhs(param.argument, param.expected_type, mut ctx)
		prm := oberon_nodes.CallParameter {
			argument: expr
		}
		params << prm
	}

	function_call.params = params
	return function_call
}

fn binary_op_to_binary_expression(node nodes.BinaryOp, expected_type string, mut ctx Context) oberon_nodes.BinaryExpression {
	mut bin_expr := oberon_nodes.BinaryExpression{}
	if op := node.operator {
		bin_expr.operator = op

		if left := node.left {
			l := binary_op_to_binary_expression(left, expected_type, mut ctx)
			bin_expr.left = &l
		}

		if right := node.right {
			r := binary_op_to_binary_expression(right, expected_type, mut ctx)
			bin_expr.right = &r
		}
	} else {
		val := node.value or { panic('error in binaryOp to binaryExpression') }
		bin_expr.value = lower_rhs(val, expected_type, mut ctx)
	}

	return bin_expr
}


// todo: global scopes
fn lower_var_decl_lhs(var_decl_lhs nodes.LHS, mut ctx Context) oberon_nodes.VarDecl {
	assert var_decl_lhs.base is string, 'lhs base is not string in var_decl'
	base := var_decl_lhs.base as string

	symb := ctx.add_symbol(base)

	assert var_decl_lhs.deref_level == 0, 'lhs deref_level is not 0 in var_decl'

	decl := oberon_nodes.VarDecl {
		identdef: oberon_nodes.IdentDef {
			name: symb.get_name()
			// scope:
		}
		type : to_oberon_type(var_decl_lhs.type)
	}

	return decl
}

// // todo
// fn lower_func_node(func_node nodes.FuncNode, mut ctx Context) {
// 	println('lowering func node')
//
// 	lower(func_node.body, mut ctx)
// }
