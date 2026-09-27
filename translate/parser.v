module parser

import io
import datatypes
import nodes
import scanner
import regex

const file_name := '../examples/c_ast/decl.txt'

pub struct StructContext {
pub mut:
	field_type map[[2]string]string
}

fn (mut strct_ctx StructContext) add(key [2]string, value string) {
	strct_ctx.field_type[key] = value
}

fn (strct_ctx StructContext) get(key [2]string) string {
	return strct_ctx.field_type[key]
}

pub fn handle_node(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.IRNode {
	mut ans := nodes.IRNode{}
	match node.type {
		.function_decl {
			ans = handle_function_decl(node, mut reader, mut strct_ctx)!
		}
		.compound_stmt {
			ans = handle_compound_stmt(node, mut reader, mut strct_ctx)!
		}
		.decl_stmt {
			ans = handle_decl_stmt(node, mut reader, mut strct_ctx)!
		}
		.var_decl {
			ans = var_decl(node, mut reader, mut strct_ctx)!
		}
		.for_stmt {
			ans = handle_for_stmt(node, mut reader, mut strct_ctx)!
		}
		.if_stmt {
			ans = handle_if_stmt(node, mut reader, mut strct_ctx)!
			println('i am here')
		}
		.switch_stmt {
			ans = handle_switch_stmt(node, mut reader, mut strct_ctx)!
		}
		.enum_decl {
			ans = handle_enum_decl(node, mut reader)!
		}
		.struct_decl {
			ans = handle_struct_decl(node, mut reader, mut strct_ctx)!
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
			ans = handle_unary_operator(node, mut reader, mut strct_ctx)!
		}
		.compound_assign_operator {
			ans = binary_operator_assign(node, mut reader, mut strct_ctx)!
		}
		.binary_operator {
			if node.attributes['name'] != '=' {
				println('probably pointless?')
				ans = binary_operator(node, mut reader, mut strct_ctx)!
			} else {
				ans = binary_operator_assign(node, mut reader, mut strct_ctx)!
			}
		}
		.while_stmt {
			ans = handle_while_stmt(node, mut reader, mut strct_ctx)!
		}
		.do_stmt {
			ans = handle_do_stmt(node, mut reader, mut strct_ctx)!
		}
		.call_expr {
			ans = handle_call_expr(node, mut reader, mut strct_ctx)!
		}
		.return_stmt {
			ans = handle_return_stmt(mut reader, mut strct_ctx)!
		}
		.c_style_cast_expr { // this should become a comment. Maybe i could have a separate comment node
			ans = scanner.read_from_file(node, file_name, mut reader)!
		}
		else {
			println('Unknown node, not supported yet: ${node}')
			scanner.skip_node(node, mut reader)!
		}
	}
	// println('read node: ${ans}')
	return ans
}

fn handle_compound_stmt(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.CompoundNode {
	mut compound_stmt_stack := datatypes.Stack[int]{}
	mut count := node.get_child_count()

	scanner.nested_stmt(count, mut compound_stmt_stack)!

	mut cmpd_node := nodes.CompoundNode{}
	for !compound_stmt_stack.is_empty() {
		next_node := scanner.get_next(mut reader)!

	  	if next_node.type == nodes.NodeName.compound_stmt {
			println('nested braces not supported??')
		}

		cmpd_node.statements << handle_node(next_node, mut reader, mut strct_ctx)!

		scanner.nested_stmt(0, mut compound_stmt_stack)!
	}
	return cmpd_node
}

fn handle_return_stmt(mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.ReturnNode {
	next_node := scanner.get_next(mut reader)!

	rhs := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!

	ret := nodes.ReturnNode {
		value: rhs
	}

	return ret
}

fn handle_call_expr(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.FuncCall {
	count := node.get_child_count()

	mut next_node := scanner.get_next(mut reader)!
	assert next_node.type == nodes.NodeName.unexposed_expr

	next_node = scanner.get_next(mut reader)!
	assert next_node.type == nodes.NodeName.decl_ref_expr

	return_type := next_node.attributes['type'].all_before('(').trim(' ')

	mut param_type_list := []string{}
	if is_callback(next_node.attributes['type']) {
		param_type_list = next_node.attributes['type'].all_after(')').find_between('(', ')').split(',')
	} else {
		param_type_list = next_node.attributes['type'].find_between('(', ')').split(',')
	}// need to change this for functions like printf with ...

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
		next_node = scanner.get_next(mut reader)!
		mut call_param := get_call_param(next_node, mut reader, mut strct_ctx)!
		call_param.expected_type = param_type_list[i]
		params << call_param
	}

	call.params = params

	return call
}

fn get_call_param(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.CallParam {
	mut next_node := node
	if node.type == nodes.NodeName.unexposed_expr {
		next_node = scanner.get_next(mut reader)!
	}
	rhs := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!

	param := nodes.CallParam {
		argument: rhs
	}

	return param
}

fn handle_while_stmt(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.WhileNode {
	count := node.get_child_count()
	assert count == 2, 'while stmt should have 2 children'

	mut next_node := scanner.get_next(mut reader)!
	if next_node.type == nodes.NodeName.binary_operator && next_node.attributes['name'] == '=' {
		println('WARNING: if stmt has = in condition')
	}

	while_cond := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!

	next_node = scanner.get_next(mut reader)!
	body := get_compound_node(next_node, mut reader, mut strct_ctx)!

	ans := nodes.WhileNode {
		condition: while_cond
		body: body
		do_while: false
	}

	return ans
}

fn get_compound_node(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.CompoundNode {
	mut body := nodes.CompoundNode{}
	if node.type == nodes.NodeName.compound_stmt {
		body = handle_compound_stmt(node, mut reader, mut strct_ctx)!
	} else {
		body.statements << handle_node(node, mut reader, mut strct_ctx)!
	}
	return body
}

fn handle_do_stmt(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.WhileNode {
	// println('do while stmt')
	count := node.get_child_count()
	assert count == 2, 'do stmt should have 2 children'

	mut next_node := scanner.get_next(mut reader)!
	body := get_compound_node(next_node, mut reader, mut strct_ctx)!

	next_node = scanner.get_next(mut reader)!
	if next_node.type == nodes.NodeName.binary_operator && next_node.attributes['name'] == '=' {
		println('WARNING: if stmt has = in condition')
	}

	while_cond := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!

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

	for _ in 0 .. count {
		next_node := scanner.get_next(mut reader)!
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
		next_node := scanner.get_next(mut reader)!
	}

	field := nodes.StructField {
		name: node.attributes['name']
		type: node.attributes['type']
	}

	return field
}

fn handle_struct_decl(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.StructNode {
	count := node.get_child_count()

	mut fields := []nodes.StructField{}

	mut key := [2]string{}
	key[0] = node.attributes['type']

	for _ in 0 .. count {
		next_node := scanner.get_next(mut reader)!
		assert next_node.type == nodes.NodeName.field_decl
		field := handle_struct_field(next_node, mut reader)!

		key[1] = field.name
		strct_ctx.add(key, field.type)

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
		next_node := scanner.get_next(mut reader)!
		const_node.value = next_node.attributes['value']
	} else if count > 1 {
		println('unknown enum declaration')
	}

	return const_node
}

fn handle_enum_decl(node nodes.Node, mut reader io.BufferedReader) !nodes.EnumNode {
	// println('starting enum definition')

	count := node.get_child_count()

	mut consts := []nodes.EnumConstNode{}
	mut next_node := nodes.Node{}
	for _ in 0 .. count {
		next_node = scanner.get_next(mut reader)!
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

fn handle_function_decl(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.FuncNode {
	// println('start of function')

	mut func_node := nodes.FuncNode {
		name: node.attributes['name']
		return: node.attributes['return']
	}

	mut params := []nodes.ParamNode{}

	mut count := node.get_func_arg_count()!
	exists_body := node.get_child_count() - count > 0

	for ; count > 0; count-- {
		next_node := scanner.get_next(mut reader)!

		param := nodes.ParamNode {
			name: next_node.attributes['name']
			type: next_node.attributes['type']
		}
		for cou := next_node.get_child_count(); cou > 0; cou-- {
			scanner.get_next(mut reader)! // not needed yet
		}

		params << param
	}

	func_node.params = params

	if !exists_body {
		println('Function declaration;')
		return func_node
	}

	// return_type := node.attributes['return']
	next_node := scanner.get_next(mut reader)!
	assert next_node.type == nodes.NodeName.compound_stmt

	cmpd_stmt := handle_compound_stmt(next_node, mut reader, mut strct_ctx)!
	func_node.body = cmpd_stmt

	return func_node
}

fn handle_if_stmt(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.IfNode {
	// println('reached if stmt')
	mut branches := []nodes.IfBranch{}

	mut next_node := scanner.get_next(mut reader)!
	mut if_branch := get_if_branch(next_node, mut reader, mut strct_ctx)!
	branches << if_branch

	mut if_node := nodes.IfNode {}

	if node.get_child_count() == 3 {
		mut stack := datatypes.Stack[int]{}
		scanner.nested_stmt(1, mut stack)!

		for !stack.is_empty() {
			next_node = scanner.get_next(mut reader)!

			count := next_node.get_child_count()
			scanner.nested_stmt(count, mut stack)!

			if next_node.type == nodes.NodeName.if_stmt {
				next_node = scanner.get_next(mut reader)!
				scanner.nested_stmt(0, mut stack)!
				scanner.nested_stmt(0, mut stack)!

				branches << get_if_branch(next_node, mut reader, mut strct_ctx)!
			} else {
				else_body := get_compound_node(next_node, mut reader, mut strct_ctx)!
				if_node.else_body = else_body

				scanner.nested_stmt(0, mut stack)!
			}
		}
	}

	if_node.branches = branches

	return if_node
}

fn get_if_branch(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.IfBranch {
	if node.type == nodes.NodeName.binary_operator && node.attributes['name'] == '=' {
		println('WARNING: if stmt has = in condition')
	}
	if_cond := handle_expr_rhs(node, mut reader, mut strct_ctx)!

	next_node := scanner.get_next(mut reader)!
	body := get_compound_node(next_node, mut reader, mut strct_ctx)!

	if_branch := nodes.IfBranch {
		condition: if_cond
		body: body
	}

	return if_branch
}

fn handle_switch_stmt(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.SwitchNode {
	// println('reached switch stmt')
  	mut count := node.get_child_count()
   	assert count == 2, 'not a typical switch. Has ${count} children'

    mut next_node := scanner.get_next(mut reader)!
   	rhs := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!

	mut switch_node := nodes.SwitchNode {
		controlling_expr: rhs
	}
	println('CASE ${switch_node.controlling_expr} OF')

	next_node = scanner.get_next(mut reader)!
  	assert next_node.type == nodes.NodeName.compound_stmt

   	mut stack := datatypes.Stack[int]{}
	count = next_node.get_child_count()
	scanner.nested_stmt(count, mut stack)!

	mut cur_case_node := nodes.CaseNode{}
	mut first := true

	for !stack.is_empty() {
		next_node = scanner.get_next(mut reader)!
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

				cur_case_node = handle_case_stmt(next_node, mut reader, mut strct_ctx)!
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
				next_node = scanner.get_next(mut reader)!

				mut default := nodes.CompoundNode{}
				if next_node.type == nodes.NodeName.compound_stmt {
					default = handle_compound_stmt(next_node, mut reader, mut strct_ctx)!
				} else {
					default.statements << handle_node(next_node, mut reader, mut strct_ctx)!
				}

				default_node := nodes.CaseNode {
					body: default
				}
				cur_case_node = default_node
			}
			else {
				stmt := handle_node(next_node, mut reader, mut strct_ctx)!
				cur_case_node.body.statements << stmt
			}
		}

		scanner.nested_stmt(0, mut stack)!
	}
	switch_node.cases << cur_case_node

	// println('finished switch')
	return switch_node
}

fn handle_case_stmt(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.CaseNode {
	// println('case stmt')
	assert node.get_child_count() == 2, 'case stmt with ${node.attributes['children']} childern. Expected 2.'

	mut next_node := scanner.get_next(mut reader)!
	if next_node.type == nodes.NodeName.unexposed_expr {
		next_node = scanner.get_next(mut reader)!
	}
	simple_rhs := handle_expr_rhs_simple(next_node, mut reader)!

	next_node = scanner.get_next(mut reader)!
	body := get_compound_node(next_node, mut reader, mut strct_ctx)!

	ans := nodes.CaseNode {
		case: simple_rhs
		body: body
	}

	return ans
}

fn get_for_inits(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) ![]nodes.Init {
	mut inits := []nodes.Init{}

	match node.type {
		.binary_operator {
			name := node.attributes['name']
			if name == ',' {
				mut next_node := scanner.get_next(mut reader)!
				inits << get_for_inits(next_node, mut reader, mut strct_ctx)!

				next_node = scanner.get_next(mut reader)!
				inits << get_for_inits(next_node, mut reader, mut strct_ctx)!
			} else if name == '=' {
				inits << binary_operator_assign(node, mut reader, mut strct_ctx)!
			} else {
				println('unknown for init binary operator: `${name}`.')
			}
		}
		.decl_stmt{
			vars := handle_decl_stmt(node, mut reader, mut strct_ctx)!
			inits << vars.vars
		}
		else {
			println('error in for stmt init: only decl_stmt is supported')
		}
	}
	return inits
}

fn get_for_incs(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) ![]nodes.Increment {
	mut incs := []nodes.Increment{}

	match node.type {
		.binary_operator {
			name := node.attributes['name']
			if name == ',' {
				mut next_node := scanner.get_next(mut reader)!
				incs << get_for_incs(next_node, mut reader, mut strct_ctx)!

				next_node = scanner.get_next(mut reader)!
				incs << get_for_incs(next_node, mut reader, mut strct_ctx)!
			} else {
				println('unknown for init binary operator: `${name}`.')
			}
		}
		.unary_operator {
			incs << handle_unary_operator(node, mut reader, mut strct_ctx)!
		}
		.compound_assign_operator {
			incs << binary_operator_assign(node, mut reader, mut strct_ctx)!
		}
		else {
			println('error in for stmt update: only unary_operator and compound_assign_operator are supported')
		}
	}
	return incs
}

fn handle_for_stmt(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.ForNode {
	mut count := node.get_child_count()
	assert count == 4, 'for stmt wth ${count} children is not supported'

	// init part of for stmt
	mut next_node := scanner.get_next(mut reader)!
	init := get_for_inits(next_node, mut reader, mut strct_ctx)!

	// condition part of for stmt
	next_node = scanner.get_next(mut reader)!
	assert next_node.type == nodes.NodeName.binary_operator, 'error in for stmt cond: only binary_operator is supported'

	for_ops := ['<','>','>=','<=']
	if next_node.attributes['name'] !in for_ops {
		println('not a good Oberon for loop')
	}

	if next_node.attributes['name'] == '=' {
		println('WARNING: for stmt has assign in update section. This will be infinite loop')
	}
	expr := binary_operator(next_node, mut reader, mut strct_ctx)!

	// update part
	next_node = scanner.get_next(mut reader)!
	incs := get_for_incs(next_node, mut reader, mut strct_ctx)!

	// body of for stmt
	next_node = scanner.get_next(mut reader)!
	body := get_compound_node(next_node, mut reader, mut strct_ctx)!

	fr := nodes.ForNode {
		init: init
		condition: expr
		increment: incs
		body: body
	}

	return fr
}

fn handle_unary_operator(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.UnaryOp {
	oper := node.attributes['op']
	pos := node.attributes['pos']

	next_node := scanner.get_next(mut reader)!
	var := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!

	op := nodes.UnaryOp {
		operation: oper
		position: pos
		variable: var
	}

	return op
}

fn unary_op_deref(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.LHS {
	assert node.attributes['op'] == '*', 'lhs unary op is not dereference'

	mut deref_level := u8(0)
	deref_level += 1

	mut lhs := nodes.LHS{}

	mut next_node := scanner.get_next(mut reader)!
	if next_node.type == nodes.NodeName.unexposed_expr {
		next_node = scanner.get_next(mut reader)! // ignoring this cast
	}

	match next_node.type {
		.paren_expr {
			type := next_node.attributes['type']
			next_node = scanner.get_next(mut reader)!

			if next_node.type == nodes.NodeName.binary_operator {
				binary_op := binary_operator(next_node, mut reader, mut strct_ctx)!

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
			lhs = handle_expr_lhs(next_node, mut reader, mut strct_ctx)!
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

fn handle_decl_stmt(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.DeclNode {
	// println('start of decl_stmt')
	mut count := node.get_child_count()

	mut vars := []nodes.VarDecl{}
	for _ in 0 .. count {
		next_node := scanner.get_next(mut reader)!

		match next_node.type {
			.var_decl {
				var := var_decl(next_node, mut reader, mut strct_ctx)!
				vars << var
			}
			else {
				println('unknown decl, type=${next_node.type} not supported')
			}
		}
	}
	// println('end of decl_stmt')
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

fn handle_init_list_matrix(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.InitArrayNode {
	mut init_node := nodes.InitArrayNode{}
	mut values := []nodes.Initializer{}

	count := node.get_child_count()

	for _ in 0 .. count {
		next_node := scanner.get_next(mut reader)!

		if next_node.type == nodes.NodeName.init_list_expr {
			nested := handle_init_list_matrix(next_node, mut reader, mut strct_ctx)!
			values << nested
		} else {
			rhs := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!
			values << rhs
		}
	}

	init_node.values = values
	return init_node
}

fn var_decl_init_list_expr(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.InitArrayNode {
	// println('init list expr')
	mut init_node := nodes.InitArrayNode{}

	type := node.attributes['type']

	arr_count := count_char(type, `[`)
	if arr_count > 0 { // int a[5] = {1, 2, 3, 4};
		init_node = handle_init_list_matrix(node, mut reader, mut strct_ctx)!
	} else if type.contains('struct') {
		println('unsuppported declaration of struct')
		scanner.skip_node(node, mut reader)!
	} else {
		println('unknown init_list_expr in var_decl_init_complex')
		scanner.skip_node(node, mut reader)!
	}

	return init_node
}

fn var_decl(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.VarDecl {
	count := node.get_child_count()

	mut var_decl := var_decl_no_init(node)
	match count {
		0 {} // sth like int a; char c;
		1 {	// int g[6]; char s1[] = "hello"; struct N n;
			is_arr := node.attributes['type'].contains('[')
			is_struct := node.attributes['type'].contains('struct')
			callback := is_callback(node.attributes['type'])

			next_node := scanner.get_next(mut reader)!
			if callback || is_struct || (next_node.type != nodes.NodeName.string_literal && is_arr) {
				return var_decl  // eg. int g[6]; not to get 6 as rhs
			}

			rhs := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!
			var_decl.value = rhs
		}
		2 {
			is_array := node.attributes['type'].contains('[')

			mut next_node := scanner.get_next(mut reader)!
			if next_node.type != nodes.NodeName.type_ref && next_node.type != nodes.NodeName.integer_literal {
				println('unknown var_decl_init_complex 1st')
			}

			next_node = scanner.get_next(mut reader)!
			if next_node.type == nodes.NodeName.integer_literal {
				if is_array { // eg. int matrix[3][4]
					return var_decl
				}
				println('unknown node in var_decl_init_complex')
			}

			// .init_list_expr and simple rhs are possible here
			rhs := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!
			var_decl.value = rhs
		}
		else {
			if node.attributes['type'].contains('[') {
				dimension := count_char(node.attributes['type'], `[`)

				mut next_node := node
				for i := dimension; i > 0; i-- {
					next_node = scanner.get_next(mut reader)!
				}
				if count == dimension + 1 {
					next_node = scanner.get_next(mut reader)!
					assert next_node.type == nodes.NodeName.init_list_expr, 'incorrect counts'
					var_decl.value = var_decl_init_list_expr(next_node, mut reader, mut strct_ctx)!
				}
			} else {
				println('unknown var decl')
			}
		}
	}
	return var_decl
}

fn handle_expr_rhs(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.RHS {
	mut rhs := nodes.RHS{}
	match node.type {
		.conditional_operator {
			rhs = handle_conditional_operator(node, mut reader, mut strct_ctx)!
		}
		.call_expr {
			rhs = handle_call_expr(node, mut reader, mut strct_ctx)!
		}
		.unexposed_expr {
			next_node := scanner.get_next(mut reader)!
			rhs = handle_expr_rhs(next_node, mut reader, mut strct_ctx)!
		}
		.unary_operator {
			rhs = handle_unary_operator(node, mut reader, mut strct_ctx)!
		}
		.init_list_expr {
			rhs = var_decl_init_list_expr(node, mut reader, mut strct_ctx)!
		}
		.binary_operator {
			rhs = binary_operator(node, mut reader, mut strct_ctx)!
		}
		.paren_expr {
			next_node := scanner.get_next(mut reader)!
			rhs = handle_expr_rhs(next_node, mut reader, mut strct_ctx)!
		}
		.member_ref_expr, .array_subscript_expr {
			rhs = member_subscript_expr(node, mut reader, mut strct_ctx)!
		}
		else {
			rhs = handle_expr_rhs_simple(node, mut reader)!
		}

	}
	return rhs
}

fn binary_operator_assign(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.AssignNode {
	mut next_node := scanner.get_next(mut reader)!
	lhs := handle_expr_lhs(next_node, mut reader, mut strct_ctx)!

	next_node = scanner.get_next(mut reader)!
	mut rhs := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!

	ans := nodes.AssignNode {
		lhs: lhs
		rhs: rhs
		op: node.attributes['name']
	}

	return ans
}

fn binary_operator(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.BinaryOp {
	if node.type == nodes.NodeName.paren_expr {
		next_node := scanner.get_next(mut reader)!
		return binary_operator(next_node, mut reader, mut strct_ctx)!
	} else if node.type != nodes.NodeName.binary_operator {
		value := handle_expr_rhs(node, mut reader, mut strct_ctx)!
		expr := nodes.BinaryOp {
			value: value
		}
		return expr
	}

	op := node.attributes['name']

	mut next_node := scanner.get_next(mut reader)!
	left := binary_operator(next_node, mut reader, mut strct_ctx)!

	next_node = scanner.get_next(mut reader)!
	right := binary_operator(next_node, mut reader, mut strct_ctx)!

	expr := nodes.BinaryOp {
		operator: op
    	left: &left
     	right: &right
	}

	return expr
}

struct State {
	location int // location in stack i.e. when I reach here I know it is a child
	position int // position in access list i.e. need to update access in this position
}

fn member_subscript_expr_pending(node nodes.Node, mut array_stack datatypes.Stack[State], mut steps []nodes.Access, mut reader io.BufferedReader, mut strct_ctx StructContext) ! {
	rhs := handle_expr_rhs(node, mut reader, mut strct_ctx)!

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

fn member_subscript_expr(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.MemSubs {
	mut steps := []nodes.Access{}
	base := nodes.Access {
		kind: nodes.AccessKind.base
	}
	steps << base

	mut stack := datatypes.Stack[int]{}
	mut array_subscript_stack := datatypes.Stack[State]{}

	mut next_node := node
	mut count := node.get_child_count()

	for {
		cond := !stack.is_empty() && stack.peek()! == 1 && !array_subscript_stack.is_empty() && stack.len() == array_subscript_stack.peek()!.location + 1
		if cond {
			member_subscript_expr_pending(next_node, mut array_subscript_stack, mut steps, mut reader, mut strct_ctx)!
		} else {
			member_subscript_expr_body(next_node, stack, mut array_subscript_stack, mut steps, mut reader)!
		}

		if cond || next_node.type == nodes.NodeName.decl_ref_expr {
			scanner.nested_stmt(0, mut stack)!
		} else {
			scanner.nested_stmt(count, mut stack)!
		}

		if stack.is_empty() {
			break
		}
		next_node = scanner.get_next(mut reader)!
		count = next_node.get_child_count()
	}

	steps << steps.pop_left()

	steps = build_tree(steps)
	steps.reverse_in_place()

	mut memsubs := nodes.MemSubs {
		steps: steps
		type: get_memsubs_type(steps, mut strct_ctx)!
	}

	return memsubs
}

fn get_memsubs_type(steps []nodes.Access, mut strct_ctx StructContext) !string {
	mut key := [2]string{}

	mut curr_name := ''
	mut curr_type := ''
	for step in steps {
		key[0] = curr_type.all_before('*').trim(' ')

		match step.kind {
			.base {
				if step.expr is nodes.RHS {
					if step.expr is nodes.SimpleRHS {
						curr_type = step.expr.type
						continue
					}
				} else {
					return error('unknown base in get_memsubs_type')
				}
			}
			.member {
				if step.expr is string {
					curr_name = step.expr
					key[1] = curr_name
				} else {
					error('unknown member in get_memsubs_type')
				}

				curr_type = strct_ctx.get(key)
			}
			.subscript {
				curr_type = key[0].all_before('[')
			}
			.parenthesis {
				println('parenthesis encounter')
				if step.expr is nodes.MemSubs {
					curr_type = get_memsubs_type(step.expr.steps, mut strct_ctx)!
					// we do not need types of inner memsubs
				} else {
					error('unknown parenthesis in get_memsubs_type')
				}
			}
		}
	}

	return curr_type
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

fn handle_expr_lhs(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.LHS {
	mut lhs := nodes.LHS{}

	match node.type {
		.decl_ref_expr {
			lhs = lhs_decl_ref_expr(node)
		}
		.member_ref_expr, .array_subscript_expr {
			memsubs := member_subscript_expr(node, mut reader, mut strct_ctx)!
			lhs = nodes.LHS {
				base: memsubs
				type: memsubs.type
			}
		}
		.unary_operator {
			lhs = unary_op_deref(node, mut reader, mut strct_ctx)!
		}
		.paren_expr { // probably ok to ignore parenthesis in this case
			next_node := scanner.get_next(mut reader)!
			lhs = handle_expr_lhs(next_node, mut reader, mut strct_ctx)!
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
			next_node := scanner.get_next(mut reader)!
			rhs = handle_expr_rhs_simple(next_node, mut reader)!
		}
		.unary_operator { // a = -6;
			next_node := scanner.get_next(mut reader)!
			rhs = handle_expr_rhs_simple(next_node, mut reader)!
			rhs.value = '-${rhs.value}'
		}
		.paren_expr { // this should be ok
			next_node := scanner.get_next(mut reader)!
			rhs = handle_expr_rhs_simple(next_node, mut reader)!
			rhs.value = '(${rhs.value})'
		}
		.c_style_cast_expr {
			next_node := scanner.get_next(mut reader)!
			rhs = handle_expr_rhs_simple(next_node, mut reader)!
		}
		else {
			println('unknown rhs node: ${node}')
		}
	}
	return rhs
}

fn handle_conditional_operator(node nodes.Node, mut reader io.BufferedReader, mut strct_ctx StructContext) !nodes.Conditional {
	// println('handling conditional op')
	count := node.get_child_count()
	assert count == 3, 'conditional op does not have 3 children'

	mut next_node := scanner.get_next(mut reader)! 	// can be parenthesis then conditional op

	mut cond := nodes.Cond{}
	match next_node.type {
		.binary_operator {
			if next_node.attributes['name'] == '=' {
				println('pointless')
			}
			bin_op := binary_operator(next_node, mut reader, mut strct_ctx)!
			cond = nodes.Cond(bin_op)
		}
		.paren_expr {
			println('please refactor..')
			scanner.skip_node(next_node, mut reader)!
			next_node = scanner.get_next(mut reader)!

			scanner.skip_node(next_node, mut reader)!
			next_node = scanner.get_next(mut reader)!

			scanner.skip_node(next_node, mut reader)!
			return nodes.Conditional{}
		}
		else {
			rhs := handle_expr_rhs_simple(next_node, mut reader)! as nodes.SimpleRHS
			cond = nodes.Cond(rhs)
		}
	}

	next_node = scanner.get_next(mut reader)!
	rhs_true := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!

	next_node = scanner.get_next(mut reader)!
	rhs_false := handle_expr_rhs(next_node, mut reader, mut strct_ctx)!

	conditional := nodes.Conditional {
		condition: cond
		result_true: rhs_true
		result_false: rhs_false
	}

	return conditional
}
