module lowerer

import nodes
import oberon_nodes
import generator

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

// not used for now
// pub fn lower_nodes(c_nodes []nodes.IRNode, mut ctx Context) {
// 	for node in c_nodes {
// 		lowerer.lower(node, mut ctx)
// 	}
// }

// takes c_node, outputs Oberon node
pub fn lower(c_node nodes.IRNode, mut ctx Context) {
	// println('ctx is ${ctx}')

	match c_node {
		nodes.StructNode {
			record := lower_struct_node(c_node)
			println('lowered struct: ${record}')

			str := generator.generate_type_section(record)
			println('${str}')
		}
		nodes.EnumNode {
			type, constant := lower_enum_node(c_node)
			println('lowered enum: ${constant}')

			typ_sec := generator.generate_type_section([type])
			println('${typ_sec}')

			str := generator.generate_const_section(constant)
			println('${str}')
		}
		nodes.TypedefNode {
			type := lower_typedef_node(c_node)

			typ_sec := generator.generate_type_section([type])
			println('${typ_sec}')
		}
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

			str := generator.generate_var_section([var_decl])
			println('${str}')

			if rhs := c_node.value {
				assign := lower_rhs(rhs, c_node.lhs.type)
				println('lowered rhs is: ${assign}')
			}
			// give var_decl name to assign: c := 6;
		}
		nodes.AssignNode {
			assignment := lower_assign_node(c_node, mut ctx)
			println('lowered assign node is: ${assignment}')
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
	mut val_set := false

	for constant in node.consts {
		mut const_decl := oberon_nodes.ConstDecl {
			identdef: oberon_nodes.IdentDef {
				name: constant.name
			}
		}

		if const_val := constant.value {
			val_set = true
			cur_val = const_val
			const_decl.const_expr = const_val
		} else {
			val_set = false
			val := get_next_value_from_type(type, cur_val)
			const_decl.const_expr = val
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

	if type.contains('struct') {
		mut temp := type[7..]
		if type.contains('*') {
			temp = temp[..temp.len - 2]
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

	if index := type.index('[') {
		base_type := to_oberon_type(type[..index])
		return oberon_nodes.ArrayType {
			length: extract_indices(type[index..])
			type: base_type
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
			expr = lower_rhs(rhs, 'int')
		}
		.base {
			assert node.expr is nodes.RHS, 'c_step_to_ob_step: base should be RHS'
			rhs := node.expr as nodes.RHS
			assert rhs is nodes.SimpleRHS, 'c_step_to_ob_step: base should be SimpleRHS'

			kind = oberon_nodes.AccessKind.base
			expr = lower_rhs(rhs, '')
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

fn lower_assign_lhs(node nodes.LHS, mut ctx Context) oberon_nodes.Designator {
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

fn lower_assign_node(node nodes.AssignNode, mut ctx Context) oberon_nodes.Assignment {
	if node.op in compound_assignment_operators {
		// need to transform rhs to binary op
		println('unknown: compound_assignment_operators in binary op')
	}

	designator := lower_assign_lhs(node.lhs, mut ctx)
	expression := lower_rhs(node.rhs, node.lhs.type)

	assignment := oberon_nodes.Assignment {
		designator: designator
		expression: expression
	}

	return assignment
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

// todo: add support for RHS / (SimpleRHS + BinaryOp)
fn lower_rhs(var_decl_rhs nodes.RHS, expected_type string) oberon_nodes.Expression {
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
		expr := lower_rhs(param.argument, param.expected_type)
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
		if op == '=' {
			println('unknown = case')
			// need to return 2+ nodes in this case.
		}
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
		bin_expr.value = lower_rhs(val, expected_type)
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
		type : mp[var_decl_lhs.type] // this is if its a basic type
		// in case of array, pointerm record, this part should be different
	}

	return decl
}

// todo
fn lower_func_node(func_node nodes.FuncNode, mut ctx Context) {
	println('lowering func node')

	lower(func_node.body, mut ctx)
}
