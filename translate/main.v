module main

import os
import io
import generator
import datatypes
import nodes
import regex

const mp := {
	'default' : nodes.NodeName.default
	'FunctionDecl': nodes.NodeName.function_decl
	'CompoundStmt': nodes.NodeName.compound_stmt
	'DeclStmt': nodes.NodeName.decl_stmt
	'VarDecl': nodes.NodeName.var_decl
	'IntegerLiteral': nodes.NodeName.integer_literal
	'BinaryOperator': nodes.NodeName.binary_operator
	'UnexposedExpr': nodes.NodeName.unexposed_expr
	'DeclRefExpr': nodes.NodeName.decl_ref_expr
	'ReturnStmt': nodes.NodeName.return_stmt
	'StructDecl': nodes.NodeName.struct_decl

	'FloatingLiteral': nodes.NodeName.floating_literal
	'CharacterLiteral': nodes.NodeName.character_literal
	'StringLiteral': nodes.NodeName.string_literal

	'UnaryOperator': nodes.NodeName.unary_operator
	'ParenExpr': nodes.NodeName.paren_expr
	'CStyleCastExpr': nodes.NodeName.c_style_cast_expr
	'ForStmt': nodes.NodeName.for_stmt

	'IfStmt': nodes.NodeName.if_stmt
	'SwitchStmt': nodes.NodeName.switch_stmt
	'CaseStmt': nodes.NodeName.case_stmt
	'BreakStmt': nodes.NodeName.break_stmt
	'DefaultStmt' : nodes.NodeName.default_stmt
	'CompoundAssignOperator': nodes.NodeName.compound_assign_operator

	'EnumDecl': nodes.NodeName.enum_decl
	'EnumConstantDecl': nodes.NodeName.enum_constant_decl

	'ParmDecl': nodes.NodeName.parm_decl

	'FieldDecl': nodes.NodeName.field_decl
	'TypeRef': nodes.NodeName.type_ref
	'TypedefDecl' : nodes.NodeName.typedef_decl

	'WhileStmt' : nodes.NodeName.while_stmt
	'DoStmt' : nodes.NodeName.do_stmt

	'CallExpr' : nodes.NodeName.call_expr
	'InitListExpr' : nodes.NodeName.init_list_expr
	'ConditionalOperator' : nodes.NodeName.conditional_operator
	'ArraySubscriptExpr' : nodes.NodeName.array_subscript_expr
	'MemberRefExpr' : nodes.NodeName.member_ref_expr

	'ContinueStmt' : nodes.NodeName.continue_stmt
}

fn main() {
	// if os.args.len < 2 {
		// eprintln('usage: ./main <file>.pas')
		// return
	// }

	// file_name := os.args[1]
	file_name := '../examples/c_ast/other.txt'
	mut file := os.open(file_name) or {
		eprintln('Failed to open file "${file_name}": ${err}')
		return
	}
	defer {
		file.close()
	}

	mut reader := io.new_buffered_reader(reader: file)
	begin(mut reader) or {
		println('end of file')
		return
	}
}

fn begin(mut reader io.BufferedReader) ! {
	for !reader.end_of_stream() {
		next_node := get_next(mut reader)!
		stmt := handle_node(next_node, mut reader)!
		// println('stmt is ${stmt}')
	}
}

fn handle_compound_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.CompoundNode {
	mut compound_stmt_stack := datatypes.Stack[int]{}
	mut count := node.get_child_count()

	nested_stmt(count, mut compound_stmt_stack)!

	mut cmpd_node := nodes.CompoundNode{}
	for !compound_stmt_stack.is_empty() {
		next_node := get_next(mut reader)!

	  	if next_node.type == nodes.NodeName.compound_stmt {
			println('nested braces not supported??')
		}

		cmpd_node.statements << handle_node(next_node, mut reader)!

		nested_stmt(0, mut compound_stmt_stack)!
	}
	return cmpd_node
}

fn nested_stmt(child_count int, mut compound_stmt_stack datatypes.Stack[int]) !bool {
	if !compound_stmt_stack.is_empty() {
		mut top := compound_stmt_stack.pop()!
		top -= 1
		compound_stmt_stack.push(top)
	}

	compound_stmt_stack.push(child_count)

	for !compound_stmt_stack.is_empty() && compound_stmt_stack.peek()! == 0 {
		compound_stmt_stack.pop()!
	}

	return !compound_stmt_stack.is_empty()
}

fn handle_node(node nodes.Node, mut reader io.BufferedReader) !nodes.IRNode {
	mut ans := nodes.IRNode{}
	match node.type {
		.function_decl {
			ans = handle_function_decl(node, mut reader)!
		}
		.compound_stmt {
			ans = handle_compound_stmt(node, mut reader)!
		}
		.decl_stmt {
			ans = handle_decl_stmt(node, mut reader)!
		}
		.var_decl {
			ans = var_decl(node, mut reader)!
		}
		.for_stmt {
			ans = handle_for_stmt(node, mut reader)!
		}
		.if_stmt {
			ans = handle_if_stmt(node, mut reader)!
		}
		.switch_stmt {
			ans = handle_switch_stmt(node, mut reader)!
		}
		.enum_decl {
			ans = handle_enum_decl(node, mut reader)!
		}
		.struct_decl {
			ans = handle_struct_decl(node, mut reader)!
		}
		.typedef_decl {
			ans = handle_typedef_decl(node, mut reader)!
		}
		.break_stmt {
			ans = nodes.BreakNode{}
		}
		.continue_stmt {
			ans = nodes.ContinueNode{}
		}
		.unary_operator {
			ans = handle_unary_operator(node, mut reader)!
		}
		.compound_assign_operator {
			ans = binary_operator_assign(node, mut reader)!
		}
		.binary_operator {
			if node.attributes['name'] != '=' {
				println('probably pointless?')
				ans = binary_operator(node, mut reader)!
			} else {
				ans = binary_operator_assign(node, mut reader)!
			}
		}
		.while_stmt {
			ans = handle_while_stmt(node, mut reader)!
		}
		.do_stmt {
			ans = handle_do_stmt(node, mut reader)!
		}
		.call_expr {
			ans = handle_call_expr(node, mut reader)!
		}
		.return_stmt {
			ans = handle_return_stmt(node, mut reader)!
		}
		.c_style_cast_expr { // this should become a comment. Maybe i could have a separate comment node
			ans = read_from_file(node, mut reader)!
		}
		else {
			println('Unknown node, not supported yet: ${node}')
			skip_node(node, mut reader)!
		}
	}
	println('read node: ${ans}')
	return ans
}

fn handle_return_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.ReturnNode {
	next_node := get_next(mut reader)!

	rhs := handle_expr_rhs(next_node, mut reader)!

	ret := nodes.ReturnNode {
		value: rhs
	}

	return ret
}

fn handle_call_expr(node nodes.Node, mut reader io.BufferedReader) !nodes.FuncCall {
	count := node.get_child_count()

	mut next_node := get_next(mut reader)!
	assert next_node.type == nodes.NodeName.unexposed_expr

	next_node = get_next(mut reader)!
	assert next_node.type == nodes.NodeName.decl_ref_expr

	return_type := next_node.attributes['type'].all_before('(').trim(' ')

	mut param_type_list := []string{}
	if is_callback(next_node.attributes['type']) {
		param_type_list = next_node.attributes['type'].all_after(')').find_between('(', ')').split(',')
	} else {
		param_type_list = next_node.attributes['type'].find_between('(', ')').split(',')
	}

	for mut str in param_type_list {
		str = str.trim(' ')
	}
	if param_type_list[0] == '' {
		param_type_list.delete(0)
	}
	assert param_type_list.len == count - 1, 'function parameters error'

	mut call := nodes.FuncCall {
		name: next_node.attributes['name']
		return_type: return_type
	}

	mut params := []nodes.CallParam{}
	for i := 0; i < count - 1; i++ {
		next_node = get_next(mut reader)!
		mut call_param := get_call_param(next_node, mut reader)!
		call_param.expected_type = param_type_list[i]
		params << call_param
	}

	call.params = params

	return call
}

fn get_call_param(node nodes.Node, mut reader io.BufferedReader) !nodes.CallParam {
	mut next_node := node
	if node.type == nodes.NodeName.unexposed_expr {
		next_node = get_next(mut reader)!
	}
	rhs := handle_expr_rhs(next_node, mut reader)!

	param := nodes.CallParam {
		argument: rhs
	}

	return param
}

fn handle_while_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.WhileNode {
	count := node.get_child_count()
	assert count == 2, 'while stmt should have 2 children'

	mut next_node := get_next(mut reader)!
	if next_node.type == nodes.NodeName.binary_operator && next_node.attributes['name'] == '=' {
		println('WARNING: if stmt has = in condition')
	}

	while_cond := handle_expr_rhs(next_node, mut reader)!

	next_node = get_next(mut reader)!
	body := get_compound_node(next_node, mut reader)!

	ans := nodes.WhileNode {
		condition: while_cond
		body: body
		do_while: false
	}

	generator.compound_stmt_end(';')
	return ans
}

fn get_compound_node(node nodes.Node, mut reader io.BufferedReader) !nodes.CompoundNode {
	mut body := nodes.CompoundNode{}
	if node.type == nodes.NodeName.compound_stmt {
		body = handle_compound_stmt(node, mut reader)!
	} else {
		body.statements << handle_node(node, mut reader)!
	}
	return body
}

fn handle_do_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.WhileNode {
	println('do while stmt')
	count := node.get_child_count()
	assert count == 2, 'do stmt should have 2 children'

	mut next_node := get_next(mut reader)!
	body := get_compound_node(next_node, mut reader)!

	next_node = get_next(mut reader)!
	if next_node.type == nodes.NodeName.binary_operator && next_node.attributes['name'] == '=' {
		println('WARNING: if stmt has = in condition')
	}

	while_cond := handle_expr_rhs(next_node, mut reader)!

	ans := nodes.WhileNode {
		condition: while_cond
		body: body
		do_while: true
	}

	return ans
}

fn handle_typedef_decl(node nodes.Node, mut reader io.BufferedReader) !nodes.TypedefNode {
	count := node.get_child_count()

	typedef := nodes.TypedefNode {
		name: node.attributes['name']
		type: node.attributes['underlying']
	}

	if is_callback(node.attributes['underlying']) {
		println('callback typedef decl?')
	}

	for i in 0 .. count {
		next_node := get_next(mut reader)!
		assert next_node.type == nodes.NodeName.parm_decl
	}

	return typedef
}

fn is_callback(txt string) bool {
	query := r'\(\*[^)]*\)\('
  mut re := regex.regex_opt(query) or { panic(err) }

  matches := re.find_all(txt)
  return matches.len > 0
}

fn handle_struct_field(node nodes.Node, mut reader io.BufferedReader) !nodes.StructField {
	count := node.get_child_count()
	if count > 1 {
		println('unknown struct field decl.')
	}

	if count == 1 {
		next_node := get_next(mut reader)!
	}

	field := nodes.StructField {
		name: node.attributes['name']
		type: node.attributes['type']
	}

	return field
}

fn handle_struct_decl(node nodes.Node, mut reader io.BufferedReader) !nodes.StructNode {
	count := node.get_child_count()

	mut fields := []nodes.StructField{}
	for i in 0 .. count {
		next_node := get_next(mut reader)!
		assert next_node.type == nodes.NodeName.field_decl
		field := handle_struct_field(next_node, mut reader)!
		fields << field
	}

	strct := nodes.StructNode {
		name: node.attributes['name']
		fields: fields
	}

	return strct
}

fn handle_enum_const_decl(node nodes.Node, mut reader io.BufferedReader) !nodes.EnumConstNode {
	count := node.get_child_count()

	mut const_node := nodes.EnumConstNode {
		name: node.attributes['name']
	}

	if count == 1 {
		next_node := get_next(mut reader)!
		const_node.value = next_node.attributes['value']
	} else if count > 1 {
		println('unknown enum declaration')
	}

	return const_node
}

fn handle_enum_decl(node nodes.Node, mut reader io.BufferedReader) !nodes.EnumNode {
	println('starting enum definition')

	count := node.get_child_count()

	mut consts := []nodes.EnumConstNode{}
	mut next_node := nodes.Node{}
	for i in 0 .. count {
		next_node = get_next(mut reader)!
		assert next_node.type == nodes.NodeName.enum_constant_decl
		const_node := handle_enum_const_decl(next_node, mut reader)!
		consts << const_node
	}

	enm := nodes.EnumNode {
		name: node.attributes['name']
		type: next_node.attributes['type']
		consts: consts
	}

	return enm
}

fn handle_function_decl(node nodes.Node, mut reader io.BufferedReader) !nodes.FuncNode {
	println('start of function')

	mut func_node := nodes.FuncNode {
		name: node.attributes['name']
		return: node.attributes['return']
	}

	mut params := []nodes.ParamNode{}

	mut count := node.get_func_arg_count()!
	exists_body := node.get_child_count() - count > 0

	for ; count > 0; count-- {
		next_node := get_next(mut reader)!

		param := nodes.ParamNode {
			name: next_node.attributes['name']
			type: next_node.attributes['type']
		}
		for cou := next_node.get_child_count(); cou > 0; cou-- {
			get_next(mut reader)! // not needed yet
		}

		params << param
	}

	func_node.params = params

	if !exists_body {
		println('Function declaration;')
		return func_node
	}

	return_type := node.attributes['return']
	next_node := get_next(mut reader)!
	assert next_node.type == nodes.NodeName.compound_stmt

	cmpd_stmt := handle_compound_stmt(next_node, mut reader)!
	func_node.body = cmpd_stmt

	generator.compound_stmt_end(' ${func_node.name};')
	return func_node
}

fn skip_node(node nodes.Node, mut reader io.BufferedReader) ! {
	mut count := node.get_child_count()
	mut stack := datatypes.Stack[int]{}

	for nested_stmt(count, mut stack)! {
		print('skipping... ')
		next_node := get_next(mut reader)!
		count = next_node.get_child_count()
	}
}

fn handle_if_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.IfNode {
	println('reached if stmt')
	mut branches := []nodes.IfBranch{}

	mut next_node := get_next(mut reader)!
	mut if_branch := get_if_branch(next_node, mut reader)!
	branches << if_branch

	mut else_body := nodes.CompoundNode{}

	if node.get_child_count() == 3 {
		for {
			next_node = get_next(mut reader)!

			if next_node.type == nodes.NodeName.if_stmt {
				next_node = get_next(mut reader)!
				branches << get_if_branch(next_node, mut reader)!
				continue
			}

			else_body = get_compound_node(next_node, mut reader)!

			break
		}
	}

	if_node := nodes.IfNode {
		branches: branches
		else_body: else_body
	}

	generator.compound_stmt_end(';')
	return if_node
}

fn get_if_branch(node nodes.Node, mut reader io.BufferedReader) !nodes.IfBranch {
	if node.type == nodes.NodeName.binary_operator && node.attributes['name'] == '=' {
		println('WARNING: if stmt has = in condition')
	}
	if_cond := handle_expr_rhs(node, mut reader)!

	next_node := get_next(mut reader)!
	body := get_compound_node(next_node, mut reader)!

	if_branch := nodes.IfBranch {
		condition: if_cond
		body: body
	}

	return if_branch
}

fn handle_switch_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.SwitchNode {
	println('reached switch stmt')
  	mut count := node.get_child_count()
   	assert count == 2, 'not a typical switch. Has ${count} children'

    mut next_node := get_next(mut reader)!
   	rhs := handle_expr_rhs(next_node, mut reader)!

	mut switch_node := nodes.SwitchNode {
		controlling_expr: rhs
	}
	println('CASE ${switch_node.controlling_expr} OF')

	next_node = get_next(mut reader)!
  	assert next_node.type == nodes.NodeName.compound_stmt

   	mut stack := datatypes.Stack[int]{}
	count = next_node.get_child_count()
	nested_stmt(count, mut stack)!

	mut cur_case_node := nodes.CaseNode{}
	mut first := true

	for !stack.is_empty() {
		next_node = get_next(mut reader)!
		match next_node.type {
			.case_stmt {
				if !first {
					if cur_case_node.body.statements.last() is nodes.BreakNode {
						cur_case_node.break = true
					}
					switch_node.cases << cur_case_node
					// println('|')
				}
				first = false

				cur_case_node = handle_case_stmt(next_node, mut reader)!
			}
			.break_stmt {
				cur_case_node.break = true
			}
			.default_stmt {
				if !first {
					if cur_case_node.body.statements.last() is nodes.BreakNode {
						cur_case_node.break = true
					}
					switch_node.cases << cur_case_node
				}
				next_node = get_next(mut reader)!

				mut default := nodes.CompoundNode{}
				if next_node.type == nodes.NodeName.compound_stmt {
					default = handle_compound_stmt(next_node, mut reader)!
				} else {
					default.statements << handle_node(next_node, mut reader)!
				}

				default_node := nodes.CaseNode {
					body: default
				}
				cur_case_node = default_node
			}
			else {
				stmt := handle_node(next_node, mut reader)!
				cur_case_node.body.statements << stmt
			}
		}

		nested_stmt(0, mut stack)!
	}
	switch_node.cases << cur_case_node

	println('finished switch')
	generator.compound_stmt_end(';')
	return switch_node
}

fn handle_case_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.CaseNode {
	println('case stmt')
	assert node.get_child_count() == 2, 'case stmt with ${node.attributes['children']} childern. Expected 2.'

	mut next_node := get_next(mut reader)!
	if next_node.type == nodes.NodeName.unexposed_expr {
		next_node = get_next(mut reader)!
	}
	simple_rhs := handle_expr_rhs_simple(next_node, mut reader)!

	next_node = get_next(mut reader)!
	body := get_compound_node(next_node, mut reader)!

	ans := nodes.CaseNode {
		case: simple_rhs
		body: body
	}

	return ans
}

fn get_for_inits(node nodes.Node, mut reader io.BufferedReader) ![]nodes.Init {
	mut inits := []nodes.Init{}

	match node.type {
		.binary_operator {
			name := node.attributes['name']
			if name == ',' {
				mut next_node := get_next(mut reader)!
				inits << get_for_inits(next_node, mut reader)!

				next_node = get_next(mut reader)!
				inits << get_for_inits(next_node, mut reader)!
			} else if name == '=' {
				inits << binary_operator_assign(node, mut reader)!
			} else {
				println('unknown for init binary operator: `${name}`.')
			}
		}
		.decl_stmt{
			vars := handle_decl_stmt(node, mut reader)!
			inits << vars.vars
		}
		else {
			println('error in for stmt init: only decl_stmt is supported')
		}
	}
	return inits
}

fn get_for_incs(node nodes.Node, mut reader io.BufferedReader) ![]nodes.Increment {
	mut incs := []nodes.Increment{}

	match node.type {
		.binary_operator {
			name := node.attributes['name']
			if name == ',' {
				mut next_node := get_next(mut reader)!
				incs << get_for_incs(next_node, mut reader)!

				next_node = get_next(mut reader)!
				incs << get_for_incs(next_node, mut reader)!
			} else {
				println('unknown for init binary operator: `${name}`.')
			}
		}
		.unary_operator {
			incs << handle_unary_operator(node, mut reader)!
		}
		.compound_assign_operator {
			incs << binary_operator_assign(node, mut reader)!
		}
		else {
			println('error in for stmt update: only unary_operator and compound_assign_operator are supported')
		}
	}
	return incs
}

fn handle_for_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.ForNode {
	mut count := node.get_child_count()
	assert count == 4, 'for stmt wth ${count} children is not supported'

	// init part of for stmt
	mut next_node := get_next(mut reader)!
	init := get_for_inits(next_node, mut reader)!

	// condition part of for stmt
	next_node = get_next(mut reader)!
	assert next_node.type == nodes.NodeName.binary_operator, 'error in for stmt cond: only binary_operator is supported'

	for_ops := ['<','>','>=','<=']
	if next_node.attributes['name'] !in for_ops {
		println('not a good Oberon for loop')
	}

	if next_node.attributes['name'] == '=' {
		println('WARNING: for stmt has assign in update section. This will be infinite loop')
	}
	expr := binary_operator(next_node, mut reader)!

	// update part
	next_node = get_next(mut reader)!
	incs := get_for_incs(next_node, mut reader)!

	// body of for stmt
	next_node = get_next(mut reader)!
	body := get_compound_node(next_node, mut reader)!

	fr := nodes.ForNode {
		init: init
		condition: expr
		increment: incs
		body: body
	}

	generator.compound_stmt_end(';')
	return fr
}

fn handle_unary_operator(node nodes.Node, mut reader io.BufferedReader) !nodes.UnaryOp {
	oper := node.attributes['op']
	pos := node.attributes['pos']

	next_node := get_next(mut reader)!
	var := handle_expr_rhs(next_node, mut reader)!

	op := nodes.UnaryOp {
		operation: oper
		position: pos
		variable: var
	}

	return op
}

fn unary_op_deref(node nodes.Node, mut reader io.BufferedReader) !nodes.LHS {
	assert node.attributes['op'] == '*', 'lhs unary op is not dereference'

	mut deref_level := u8(0)
	deref_level += 1

	mut lhs := nodes.LHS{}

	mut next_node := get_next(mut reader)!
	if next_node.type == nodes.NodeName.unexposed_expr {
		next_node = get_next(mut reader)! // ignoring this cast
	}

	match next_node.type {
		.paren_expr {
			type := next_node.attributes['type']
			next_node = get_next(mut reader)!

			if next_node.type == nodes.NodeName.binary_operator {
				binary_op := binary_operator(next_node, mut reader)!

				lhs = nodes.LHS {
					base: binary_op
					type: type
				}
			} else if next_node.type == nodes.NodeName.decl_ref_expr {
				lhs = nodes.LHS {
					base: next_node.attributes['name']
					type: type
				}
			} else {
				println('unknown lhs node after paren expr')
			}
		}
		.unary_operator {
			deref_level += 1
			lhs = handle_expr_lhs(next_node, mut reader)!
		}
		else {
			lhs = nodes.LHS {
				base: next_node.attributes['name']
				type: next_node.attributes['type']
			}
		}
	}

	lhs.deref_level = deref_level
	return lhs
}

fn handle_decl_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.DeclNode {
	println('start of decl_stmt')
	mut count := node.get_child_count()

	mut vars := []nodes.VarDecl{}
	for _ in 0 .. count {
		next_node := get_next(mut reader)!

		match next_node.type {
			.var_decl {
				var := var_decl(next_node, mut reader)!
				vars << var
			}
			else {
				println('unknown decl, type=${next_node.type} not supported')
			}
		}
	}
	println('end of decl_stmt')
	decl_node := nodes.DeclNode{
		vars: vars
	}

	return decl_node
}

fn var_decl_no_init(node nodes.Node) nodes.VarDecl {
	lhs := nodes.LHS {
		base: node.attributes['name']
		type: node.attributes['type']
	}

	return nodes.VarDecl {
		lhs: lhs
	}
}

fn count_char(s string, c u8) int {
    mut count := 0
    for ch in s {
        if ch == c {
            count++
        }
    }
    return count
}

fn handle_init_list_matrix(node nodes.Node, mut reader io.BufferedReader) !nodes.InitArrayNode {
	mut init_node := nodes.InitArrayNode{}
	mut values := []nodes.Initializer{}

	count := node.get_child_count()

	for _ in 0 .. count {
		next_node := get_next(mut reader)!

		if next_node.type == nodes.NodeName.init_list_expr {
			nested := handle_init_list_matrix(next_node, mut reader,)!
			values << nested
		} else {
			rhs := handle_expr_rhs(next_node, mut reader)!
			values << rhs
		}
	}

	init_node.values = values
	return init_node
}

fn var_decl_init_list_expr(node nodes.Node, mut reader io.BufferedReader) !nodes.InitArrayNode {
	println('init list expr')
	mut init_node := nodes.InitArrayNode{}

	type := node.attributes['type']

	arr_count := count_char(type, `[`)
	if arr_count > 0 { // int a[5] = {1, 2, 3, 4};
		init_node = handle_init_list_matrix(node, mut reader)!
	} else if type.contains('struct') {
		println('unsuppported declaration of struct')
		skip_node(node, mut reader)!
	} else {
		println('unknown init_list_expr in var_decl_init_complex')
		skip_node(node, mut reader)!
	}

	return init_node
}

fn var_decl(node nodes.Node, mut reader io.BufferedReader) !nodes.VarDecl {
	count := node.get_child_count()

	mut var_decl := var_decl_no_init(node)
	match count {
		0 {} // sth like int a; char c;
		1 {	// int g[6]; char s1[] = "hello"; struct N n;
			is_arr := node.attributes['type'].contains('[')
			is_struct := node.attributes['type'].contains('struct')
			callback := is_callback(node.attributes['type'])

			next_node := get_next(mut reader)!
			if callback || is_struct || (next_node.type != nodes.NodeName.string_literal && is_arr) {
				return var_decl  // eg. int g[6]; not to get 6 as rhs
			}

			rhs := handle_expr_rhs(next_node, mut reader)!
			var_decl.value = rhs
		}
		2 {
			is_array := node.attributes['type'].contains('[')

			mut next_node := get_next(mut reader)!
			if next_node.type != nodes.NodeName.type_ref && next_node.type != nodes.NodeName.integer_literal {
				println('unknown var_decl_init_complex 1st')
			}

			next_node = get_next(mut reader)!
			if next_node.type == nodes.NodeName.integer_literal {
				if is_array { // eg. int matrix[3][4]
					return var_decl
				}
				println('unknown node in var_decl_init_complex')
			}

			// .init_list_expr and simple rhs are possible here
			rhs := handle_expr_rhs(next_node, mut reader)!
			var_decl.value = rhs
		}
		else {
			if node.attributes['type'].contains('[') {
				dimension := count_char(node.attributes['type'], `[`)

				mut next_node := node
				for i := dimension; i > 0; i-- {
					next_node = get_next(mut reader)!
				}
				if count == dimension + 1 {
					next_node = get_next(mut reader)!
					assert next_node.type == nodes.NodeName.init_list_expr, 'incorrect counts'
					var_decl.value = var_decl_init_list_expr(next_node, mut reader)!
				}
			} else {
				println('unknown var decl')
			}
		}
	}
	return var_decl
}

fn handle_expr_rhs(node nodes.Node, mut reader io.BufferedReader) !nodes.RHS {
	mut rhs := nodes.RHS{}
	match node.type {
		.conditional_operator {
			rhs = handle_conditional_operator(node, mut reader)!
		}
		.call_expr {
			rhs = handle_call_expr(node, mut reader)!
		}
		.unexposed_expr {
			// rhs = handle_unexposed(node, mut reader)!
			next_node := get_next(mut reader)!
			rhs = handle_expr_rhs(next_node, mut reader)!
		}
		.unary_operator {
			rhs = handle_unary_operator(node, mut reader)!
		}
		.init_list_expr {
			rhs = var_decl_init_list_expr(node, mut reader)!
		}
		.binary_operator {
			rhs = binary_operator(node, mut reader)!
		}
		.paren_expr {
			next_node := get_next(mut reader)!
			rhs = handle_expr_rhs(next_node, mut reader)!
		}
		.member_ref_expr, .array_subscript_expr {
			rhs = member_subscript_expr(node, mut reader)!
		}
		else {
			rhs = handle_expr_rhs_simple(node, mut reader)!
		}

	}
	return rhs
}

fn binary_operator_assign(node nodes.Node, mut reader io.BufferedReader) !nodes.AssignNode {
	mut next_node := get_next(mut reader)!
	lhs := handle_expr_lhs(next_node, mut reader)!

	next_node = get_next(mut reader)!
	mut rhs := handle_expr_rhs(next_node, mut reader)!

	ans := nodes.AssignNode {
		lhs: lhs
		rhs: rhs
		op: node.attributes['name']
	}

	return ans
}

fn binary_operator(node nodes.Node, mut reader io.BufferedReader) !nodes.BinaryOp {
	if node.type == nodes.NodeName.paren_expr {
		next_node := get_next(mut reader)!
		return binary_operator(next_node, mut reader)!
	} else if node.type != nodes.NodeName.binary_operator {
		value := handle_expr_rhs(node, mut reader)!
		expr := nodes.BinaryOp {
			value: value
		}
		return expr
	}

	op := node.attributes['name']

	mut next_node := get_next(mut reader)!
	left := binary_operator(next_node, mut reader)!

	next_node = get_next(mut reader)!
	right := binary_operator(next_node, mut reader)!

	expr := nodes.BinaryOp {
		operator: op
    	left: &left
     	right: &right
	}

	return expr
}

fn read_from_file(node nodes.Node, mut reader io.BufferedReader) !nodes.Expr {
	txt := node.attributes['offsets']
	println('reading from file: ${txt}')

	skip_node(node, mut reader)!

	println('expression end reached')

	query := r'^(\d+)-(\d+)$'
	mut re := regex.regex_opt(query) or { panic(err) }
	re.match_string(txt)

	start_offset := re.get_group_by_id(txt, 0).int()
	end_offset := re.get_group_by_id(txt, 1).int()

	expr := read_expr(start_offset, end_offset)!

	mut ans := nodes.Expr {
		expr: expr
	}

	return ans
}

struct State {
	location int // location in stack i.e. when I reach here I know it is a child
	position int // position in access list i.e. need to update access in this position
}

fn member_subscript_expr_pending(node nodes.Node, mut array_stack datatypes.Stack[State], mut steps []nodes.Access, mut reader io.BufferedReader) ! {
	rhs := handle_expr_rhs(node, mut reader)!

	state := array_stack.pop()!
	steps[state.position].expr = rhs
}

fn member_subscript_expr_body(next_node nodes.Node, stack datatypes.Stack[int], mut array_stack datatypes.Stack[State], mut steps []nodes.Access, mut reader io.BufferedReader) ! {
	mut kind := nodes.AccessKind.member
	if next_node.type == nodes.NodeName.array_subscript_expr {
		kind = nodes.AccessKind.subscript
	} else if next_node.type == nodes.NodeName.paren_expr {
		kind = nodes.AccessKind.parenthesis
	}

	mut expr := nodes.AccessExpr{}
	add_access := match next_node.type {
		.member_ref_expr {
			expr = next_node.attributes['name']
			true
		}
		.array_subscript_expr {
			state := State {
				location: stack.len()
				position: steps.len
			}
			array_stack.push(state)
			true
		}
		.paren_expr {
			expr = nodes.MemSubs {
				steps: []nodes.Access{}
			}
			true
		}
		.decl_ref_expr {
			base := handle_expr_rhs_simple(next_node, mut reader)!
			steps[0].expr = nodes.RHS(base)
			false
		}
		.unexposed_expr {
			false
		}
		else {
			println('unknown in member_subscript_expr ${next_node}')
			false
		}
	}

	if add_access {
		access := nodes.Access {
			kind: kind
			expr: expr
		}
		steps << access
	}
}

fn member_subscript_expr(node nodes.Node, mut reader io.BufferedReader) !nodes.MemSubs {
	mut steps := []nodes.Access{}
	base := nodes.Access {
		kind: nodes.AccessKind.base
	}
	steps << base

	mut stack := datatypes.Stack[int]{}
	mut array_subscript_stack := datatypes.Stack[State]{}

	mut next_node := node
	mut count := node.get_child_count()

	mut current_scope := []nodes.Access{}
	for {
		cond := !stack.is_empty() && stack.peek()! == 1 && !array_subscript_stack.is_empty() && stack.len() == array_subscript_stack.peek()!.location + 1
		if cond {
			member_subscript_expr_pending(next_node, mut array_subscript_stack, mut steps, mut reader)!
		} else {
			member_subscript_expr_body(next_node, stack, mut array_subscript_stack, mut steps, mut reader)!
		}

		if cond || next_node.type == nodes.NodeName.decl_ref_expr {
			nested_stmt(0, mut stack)!
		} else {
			nested_stmt(count, mut stack)!
		}

		if stack.is_empty() {
			break
		}
		next_node = get_next(mut reader)!
		count = next_node.get_child_count()
	}

	steps << steps.pop_left()

	steps = build_tree(steps)
	steps.reverse_in_place()

	memsubs := nodes.MemSubs {
		steps: steps
	}

	return memsubs
}

fn build_tree(steps []nodes.Access) []nodes.Access {
	mut parenthesis_index := -1
	for i, step in steps {
		if step.kind == nodes.AccessKind.parenthesis {
			parenthesis_index = i
			break
		}
	}
	if parenthesis_index == -1 {
		return steps
	}

	mut result := steps[..parenthesis_index].clone()

	mut container := steps[parenthesis_index]

	mut inner := build_tree(steps[parenthesis_index + 1..])
	inner.reverse_in_place()
	container.expr.steps = inner

	result << container

	return result
}

fn handle_expr_lhs(node nodes.Node, mut reader io.BufferedReader) !nodes.LHS {
	mut lhs := nodes.LHS{}

	match node.type {
		.decl_ref_expr {
			lhs = lhs_decl_ref_expr(node)
		}
		.member_ref_expr, .array_subscript_expr {
			memsubs := member_subscript_expr(node, mut reader)!
			lhs = nodes.LHS {
				base: memsubs
			}
		}
		.unary_operator {
			lhs = unary_op_deref(node, mut reader)!
		}
		.paren_expr { // probably ok to ignore parenthesis in this case
			next_node := get_next(mut reader)!
			lhs = handle_expr_lhs(next_node, mut reader)!
		}
		else {
			println('unknown for lhs: ${node}')
		}
	}
	if node.type != nodes.NodeName.unary_operator {
		lhs.deref_level = u8(0)
	}
	return lhs
}

fn lhs_decl_ref_expr(node nodes.Node) nodes.LHS {
	assert node.get_child_count() == 0
	lhs := nodes.LHS {
		base: node.attributes['name']
		type: node.attributes['type']
	}

	return lhs
}

fn handle_expr_rhs_simple(node nodes.Node, mut reader io.BufferedReader) !nodes.SimpleRHS {
	mut rhs := nodes.SimpleRHS{}

	match node.type {
		.integer_literal, .floating_literal, .string_literal {
			rhs = nodes.SimpleRHS {
				value: node.attributes['value'] // getting 4.5f from here
				type: node.attributes['type']
			}
		}
		.character_literal {
			mut type := 'char'
			if !node.attributes['value'].contains('\'') {
				println('unknown thing happening here')
				type = node.attributes['type']
			}
			rhs = nodes.SimpleRHS {
				value: node.attributes['value']
				type: type
			}
		}
		.decl_ref_expr { // eg. int[n];
			rhs = nodes.SimpleRHS {
				value: node.attributes['name']
				type: node.attributes['type']
			}
		}
		.unexposed_expr {
			next_node := get_next(mut reader)!
			rhs = handle_expr_rhs_simple(next_node, mut reader)!
		}
		.unary_operator { // a = -6;
			next_node := get_next(mut reader)!
			rhs = handle_expr_rhs_simple(next_node, mut reader)!
			rhs.value = '-${rhs.value}'
		}
		.paren_expr { // this should be ok
			next_node := get_next(mut reader)!
			rhs = handle_expr_rhs_simple(next_node, mut reader)!
			rhs.value = '(${rhs.value})'
		}
		.c_style_cast_expr {
			next_node := get_next(mut reader)!
			rhs = handle_expr_rhs_simple(next_node, mut reader)!
		}
		else {
			println('unknown rhs node: ${node}')
		}
	}
	return rhs
}

fn handle_conditional_operator(node nodes.Node, mut reader io.BufferedReader) !nodes.Conditional {
	println('handling conditional op')
	count := node.get_child_count()
	assert count == 3, 'conditional op does not have 3 children'

	mut next_node := get_next(mut reader)! 	// can be parenthesis then conditional op

	mut cond := nodes.Cond{}
	match next_node.type {
		.binary_operator {
			if next_node.attributes['name'] == '=' {
				println('pointless')
			}
			bin_op := binary_operator(next_node, mut reader)!
			cond = nodes.Cond(bin_op)
		}
		.paren_expr {
			println('please refactor..')
			skip_node(next_node, mut reader)!
			next_node = get_next(mut reader)!

			skip_node(next_node, mut reader)!
			next_node = get_next(mut reader)!

			skip_node(next_node, mut reader)!
			return nodes.Conditional{}
		}
		else {
			rhs := handle_expr_rhs_simple(next_node, mut reader)! as nodes.SimpleRHS
			cond = nodes.Cond(rhs)
		}
	}

	next_node = get_next(mut reader)!
	rhs_true := handle_expr_rhs(next_node, mut reader)!

	next_node = get_next(mut reader)!
	rhs_false := handle_expr_rhs(next_node, mut reader)!

	conditional := nodes.Conditional {
		condition: cond
		result_true: rhs_true
		result_false: rhs_false
	}

	return conditional
}

fn get_node_info(line string) nodes.Node {
	txt := line.trim(' ') // remove later
	println('translating line: ${txt}')

  	query := r'^([A-Za-z]+)((?:\s+[A-Za-z]+=`[^`]*`)*\s+)$'
   	mut re := regex.regex_opt(query) or { panic(err) }

    start, end := re.match_string(txt)

    node_num := mp[re.get_group_by_id(txt, 0)]

 	mut node := nodes.Node{
  		type: node_num
  	}
   	get_attr(mut node, re.get_group_by_id(txt, 1))

	return node
}

fn get_attr(mut node nodes.Node, txt string) {
  	query := r'([A-Za-z]+)=`([^`]*)`'

   	mut re := regex.regex_opt(query) or { panic(err) }
    matches := re.find_all_str(txt)
    for m in matches {
    	mut pair_re := regex.regex_opt(query) or { panic(err) }

    	pair_re.match_string(m)

     	key := pair_re.get_group_by_id(m, 0)
      	value := pair_re.get_group_by_id(m, 1)

       	node.attributes[key] = value
    }
}

fn get_next(mut reader io.BufferedReader) !nodes.Node {
	line := reader.read_line()!
	next_node := get_node_info(line)
	return next_node
}

fn read_expr(start_offset int, end_offset int) !string {
	file_name := '../examples/c_input/decl.c'

	mut file := os.open(file_name) or {
		eprintln('Failed to open file "${file_name}": ${err}')
		return error('unable to open file')
	}
	defer {
		file.close()
	}

	file.seek(start_offset, .start)!

	length := end_offset - start_offset
	mut buf := []u8{len: length}

	file.read(mut buf)!
	println('read expr: ${buf.bytestr()}')
	return buf.bytestr()
}
