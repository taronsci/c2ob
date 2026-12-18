module parser

import io
import datatypes
import nodes
import scanner
import regex
import log

pub fn handle_full_node(node nodes.Node, mut reader io.BufferedReader) !nodes.FullCNode {
	c_node := handle_node(node, mut reader)!

	ans := nodes.FullCNode {
		c_node: c_node
		line: node.line
		column: node.column
	}

	return ans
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
				log.info('${node.line}:${node.column} probably pointless binary operator with =')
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
			ans = handle_return_stmt(mut reader)!
		}
		.c_style_cast_expr { // this should become a comment. Maybe i could have a separate comment node
			ans = scanner.read_from_file(node, mut reader)!
			scanner.skip_node(node, mut reader)!
		}
		.unexposed_expr { // add eg. *test++;
			next_node := scanner.get_next(mut reader)!
			ans = handle_node(next_node, mut reader)!
		}
		.null_stmt {

		}
		else {
			println('Unknown node, not supported yet: ${node}')
			scanner.skip_node(node, mut reader)!
		}
	}
	return ans
}

fn handle_compound_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.CompoundNode {
	mut compound_stmt_stack := datatypes.Stack[int]{}
	mut count := node.get_child_count()

	scanner.nested_stmt(count, mut compound_stmt_stack)!

	mut cmpd_node := nodes.CompoundNode{}
	for !compound_stmt_stack.is_empty() {
		next_node := scanner.get_next(mut reader)!

	  	if next_node.type == nodes.NodeName.compound_stmt {
			println('nested braces not supported??')
		}

		cmpd_node.statements << handle_full_node(next_node, mut reader)!

		scanner.nested_stmt(0, mut compound_stmt_stack)!
	}
	return cmpd_node
}

fn handle_return_stmt(mut reader io.BufferedReader) !nodes.ReturnNode {
	next_node := scanner.get_next(mut reader)!

	rhs := handle_expr_rhs(next_node, mut reader)!

	ret := nodes.ReturnNode {
		value: rhs
	}

	return ret
}

fn handle_call_expr(node nodes.Node, mut reader io.BufferedReader) !nodes.FuncCall {
	count := node.get_child_count()

	mut next_node := scanner.get_next(mut reader)!
	assert next_node.type == nodes.NodeName.unexposed_expr

	next_node = scanner.get_next(mut reader)!
	assert next_node.type == nodes.NodeName.decl_ref_expr

	type, _ := parse_type(next_node.attributes['type'], 0)

	mut j := 0
	for type.layers[j].layer_type !is nodes.FunctionLayer {
		j++
	}
	func_layer := type.layers[j].layer_type as nodes.FunctionLayer
	param_type_list := func_layer.param_types

	mut call := nodes.FuncCall {
		name: next_node.attributes['name']
		type: type
	}

	mut params := []nodes.CallParam{}
	for i := 0; i < count - 1; i++ {
		next_node = scanner.get_next(mut reader)!
		mut call_param := get_call_param(next_node, mut reader)!
		if param_type_list.len > i {
			call_param.expected_type = param_type_list[i]
		} else {
			call_param.expected_type = nodes.Type{}
		}
		params << call_param
	}

	call.params = params

	return call
}

fn get_call_param(node nodes.Node, mut reader io.BufferedReader) !nodes.CallParam {
	mut next_node := node
	if node.type == nodes.NodeName.unexposed_expr {
		next_node = scanner.get_next(mut reader)!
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

	mut next_node := scanner.get_next(mut reader)!
	if next_node.type == nodes.NodeName.binary_operator && next_node.attributes['name'] == '=' {
		println('WARNING: if stmt has = in condition')
	}

	while_cond := handle_expr_rhs(next_node, mut reader)!

	next_node = scanner.get_next(mut reader)!
	body := get_compound_node(next_node, mut reader)!

	ans := nodes.WhileNode {
		condition: while_cond
		body: body
		do_while: false
	}

	return ans
}

fn get_compound_node(node nodes.Node, mut reader io.BufferedReader) !nodes.CompoundNode {
	mut body := nodes.CompoundNode{}
	if node.type == nodes.NodeName.compound_stmt {
		body = handle_compound_stmt(node, mut reader)!
	} else {
		body.statements << handle_full_node(node, mut reader)!
	}
	return body
}

fn handle_do_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.WhileNode {
	// println('do while stmt')
	count := node.get_child_count()
	assert count == 2, 'do stmt should have 2 children'

	mut next_node := scanner.get_next(mut reader)!
	body := get_compound_node(next_node, mut reader)!

	next_node = scanner.get_next(mut reader)!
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

	type, _ := parse_type(node.attributes['underlying'], 0)

	typedef := nodes.TypedefNode {
		name: node.attributes['name']
		type: type
	}

	for _ in 0 .. count {
		next_node := scanner.get_next(mut reader)!
		assert (next_node.type == nodes.NodeName.parm_decl || next_node.type == nodes.NodeName.type_ref)
	}

	return typedef
}

fn handle_struct_field(node nodes.Node, mut reader io.BufferedReader) !nodes.StructField {
	count := node.get_child_count()
	if count > 1 {
		println('unknown struct field decl.')
	}

	if count == 1 {
		next_node := scanner.get_next(mut reader)!
	}

	type, _ := parse_type(node.attributes['type'], 0)

	field := nodes.StructField {
		name: node.attributes['name']
		type: type
	}

	return field
}

fn handle_struct_decl(node nodes.Node, mut reader io.BufferedReader) !nodes.StructNode {
	count := node.get_child_count()

	mut fields := []nodes.StructField{}

	for _ in 0 .. count {
		next_node := scanner.get_next(mut reader)!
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
		next_node := scanner.get_next(mut reader)!
		const_node.value = next_node.attributes['value']
	} else if count > 1 {
		println('unknown enum declaration')
	}

	return const_node
}

fn handle_enum_decl(node nodes.Node, mut reader io.BufferedReader) !nodes.EnumNode {
	count := node.get_child_count()

	mut consts := []nodes.EnumConstNode{}
	mut next_node := nodes.Node{}
	for _ in 0 .. count {
		next_node = scanner.get_next(mut reader)!
		assert next_node.type == nodes.NodeName.enum_constant_decl
		const_node := handle_enum_const_decl(next_node, mut reader)!
		consts << const_node
	}

	type, _ := parse_type(next_node.attributes['type'], 0)

	enm := nodes.EnumNode {
		name: node.attributes['name']
		type: type
		consts: consts
	}

	return enm
}

fn handle_function_decl(node nodes.Node, mut reader io.BufferedReader) !nodes.FuncNode {
	return_type, _ := parse_type(node.attributes['return'], 0)

	mut func_node := nodes.FuncNode {
		name: node.attributes['name']
		return: return_type
		variadic: node.attributes['variadic'].bool()
	}

	mut params := []nodes.ParamNode{}

	mut count := node.attributes['args_count'].int()
	num := node.get_child_count() - count
	exists_body := num > 0

	for i := num; i > 1; i-- { // for return type. Present if struct typedef
		_ := scanner.get_next(mut reader)!
	}

	for ; count > 0; count-- {
		next_node := scanner.get_next(mut reader)!

		type, _ := parse_type(next_node.attributes['type'], 0)
		param := nodes.ParamNode {
			name: next_node.attributes['name']
			type: type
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

	next_node := scanner.get_next(mut reader)!
	assert next_node.type == nodes.NodeName.compound_stmt, 'not sure what is wrong here line=${node.line}'

	cmpd_stmt := handle_compound_stmt(next_node, mut reader)!
	func_node.body = cmpd_stmt

	return func_node
}

fn handle_if_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.IfNode {
	mut branches := []nodes.IfBranch{}

	mut next_node := scanner.get_next(mut reader)!
	mut if_branch := get_if_branch(next_node, mut reader)!
	branches << if_branch

	mut if_node := nodes.IfNode {}

	if node.get_child_count() == 3 {
		mut stack := datatypes.Stack[int]{}
		scanner.nested_stmt(1, mut stack)!

		for !stack.is_empty() {
			next_node = scanner.get_next(mut reader)!

			if next_node.type == nodes.NodeName.if_stmt {
				count := next_node.get_child_count()
				scanner.nested_stmt(count, mut stack)!

				next_node = scanner.get_next(mut reader)!
				branches << get_if_branch(next_node, mut reader)!

				scanner.nested_stmt(0, mut stack)!
				scanner.nested_stmt(0, mut stack)!
			} else {
				else_body := get_compound_node(next_node, mut reader)!
				if_node.else_body = else_body

				scanner.nested_stmt(0, mut stack)!
			}
		}
	}

	if_node.branches = branches

	return if_node
}

fn get_if_branch(node nodes.Node, mut reader io.BufferedReader) !nodes.IfBranch {
	if node.type == nodes.NodeName.binary_operator && node.attributes['name'] == '=' {
		println('WARNING: if stmt has = in condition')
	}
	if_cond := handle_expr_rhs(node, mut reader)!

	next_node := scanner.get_next(mut reader)!
	body := get_compound_node(next_node, mut reader)!

	if_branch := nodes.IfBranch {
		condition: if_cond
		body: body
	}

	return if_branch
}

fn handle_switch_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.SwitchNode {
  	mut count := node.get_child_count()
   	assert count == 2, 'not a typical switch. Has ${count} children'

    mut next_node := scanner.get_next(mut reader)!
   	controlling_expr := handle_expr_rhs(next_node, mut reader)!

	mut switch_node := nodes.SwitchNode {
		controlling_expr: controlling_expr
	}

	next_node = scanner.get_next(mut reader)!
  	assert next_node.type == nodes.NodeName.compound_stmt, 'switch does not have compound stmt'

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
					if cur_case_node.body.statements.last().c_node is nodes.BreakNode {
						cur_case_node.break = true
					}
					switch_node.cases << cur_case_node
				}
				first = false

				cur_case_node = handle_case_stmt(next_node, mut reader)!
			}
			.break_stmt {
				cur_case_node.break = true
			}
			.default_stmt {
				if !first {
					if cur_case_node.body.statements.last().c_node is nodes.BreakNode {
						cur_case_node.break = true
					}
					switch_node.cases << cur_case_node
				}

				next_node = scanner.get_next(mut reader)!
				body := get_compound_node(next_node, mut reader)!

				default_node := nodes.CaseNode {
					body: body
				}

				cur_case_node = default_node
			}
			else {
				stmt := handle_full_node(next_node, mut reader)!
				cur_case_node.body.statements << stmt
			}
		}

		scanner.nested_stmt(0, mut stack)!
	}
	switch_node.cases << cur_case_node

	return switch_node
}

fn handle_case_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.CaseNode {
	assert node.get_child_count() == 2, 'unknown number of case stmt childern.'

	mut next_node := scanner.get_next(mut reader)!
	case_expr := handle_expr_rhs(next_node, mut reader)!

	next_node = scanner.get_next(mut reader)!
	body := get_compound_node(next_node, mut reader)!

	ans := nodes.CaseNode {
		case: case_expr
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
				mut next_node := scanner.get_next(mut reader)!
				inits << get_for_inits(next_node, mut reader)!

				next_node = scanner.get_next(mut reader)!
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
				mut next_node := scanner.get_next(mut reader)!
				incs << get_for_incs(next_node, mut reader)!

				next_node = scanner.get_next(mut reader)!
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

	mut next_node := scanner.get_next(mut reader)!
	init := get_for_inits(next_node, mut reader)!

	next_node = scanner.get_next(mut reader)!
	assert (next_node.type == nodes.NodeName.binary_operator || next_node.type == nodes.NodeName.unary_operator), 'error in for stmt cond: only binary & unary operators are supported'

	mut condition := nodes.Condition{}
	if next_node.type == nodes.NodeName.binary_operator {
		condition = binary_operator(next_node, mut reader)!
	} else if next_node.type == nodes.NodeName.unary_operator {
		condition = handle_unary_operator(next_node, mut reader)!
	}

	next_node = scanner.get_next(mut reader)!
	incs := get_for_incs(next_node, mut reader)!

	next_node = scanner.get_next(mut reader)!
	body := get_compound_node(next_node, mut reader)!

	fr := nodes.ForNode {
		init: init
		condition: condition
		increment: incs
		body: body
	}

	return fr
}

fn handle_unary_operator(node nodes.Node, mut reader io.BufferedReader) !nodes.UnaryOp {
	next_node := scanner.get_next(mut reader)!
	var := handle_expr_rhs(next_node, mut reader)!

	type, _ := parse_type(node.attributes['type'], 0)
	op := nodes.UnaryOp {
		operator: node.attributes['op']
		position: node.attributes['pos']
		variable: var
		type: type
	}

	return op
}

fn unary_op_deref(node nodes.Node, mut reader io.BufferedReader) !nodes.LHS {
	assert node.attributes['op'] == '*', 'lhs unary op is not dereference line=${node.line}'

	mut deref_level := u8(1)

	mut lhs := nodes.LHS{}

	mut next_node := scanner.get_next(mut reader)!
	if next_node.type == nodes.NodeName.unexposed_expr {
		next_node = scanner.get_next(mut reader)! // ignoring this cast
	}

	match next_node.type {
		.paren_expr {
			type, _ := parse_type(next_node.attributes['type'], 0)

			next_node = scanner.get_next(mut reader)!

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
			if next_node.attributes['op'] == '*' {
				deref_level += 1
				lhs = handle_expr_lhs(next_node, mut reader)!
			} else {
				// this can be ++ eg. *arry++
			}
		}
		else {
			lhs = handle_expr_lhs(next_node, mut reader)!
		}
	}

	lhs.deref_level = deref_level
	return lhs
}

fn handle_decl_stmt(node nodes.Node, mut reader io.BufferedReader) !nodes.DeclNode {
	mut count := node.get_child_count()

	mut vars := []nodes.VarDecl{}
	for _ in 0 .. count {
		next_node := scanner.get_next(mut reader)!

		match next_node.type {
			.var_decl {
				var := var_decl(next_node, mut reader)!
				vars << var
			}
			.function_decl {
				scanner.skip_node(next_node, mut reader)!
			}
			else {
				println('unknown decl, type=${next_node.type} not supported')
			}
		}
	}

	decl_node := nodes.DeclNode {
		vars: vars
	}

	return decl_node
}

fn var_decl_no_init(node nodes.Node) nodes.VarDecl {
	type, _ := parse_type(node.attributes['type'], 0)

	lhs := nodes.LHS {
		base: node.attributes['name']
		type: type
	}

	return nodes.VarDecl {
		lhs: lhs
	}
}

fn handle_init_list_matrix(node nodes.Node, mut reader io.BufferedReader) !nodes.InitArrayNode {
	type, _ := parse_type(node.attributes['type'], 0)

	mut init_node := nodes.InitArrayNode{
		type: type
	}
	mut values := []nodes.Initializer{}

	count := node.get_child_count()

	for _ in 0 .. count {
		next_node := scanner.get_next(mut reader)!

		if next_node.type == nodes.NodeName.init_list_expr {
			nested := handle_init_list_matrix(next_node, mut reader)!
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
	mut init_node := nodes.InitArrayNode{}

	type, _ := parse_type(node.attributes['type'], 0)

	if type.layers.len > 0 && type.layers[0].layer_type is nodes.ArrayLayer { // int a[5] = {1, 2, 3, 4};
		init_node = handle_init_list_matrix(node, mut reader)!
	} else if type.category == nodes.Category.struct {
		println('unsuppported declaration of struct')
		scanner.skip_node(node, mut reader)!
	} else {
		println('unknown init_list_expr in var_decl_init_complex')
		scanner.skip_node(node, mut reader)!
	}

	return init_node
}

fn var_decl(node nodes.Node, mut reader io.BufferedReader) !nodes.VarDecl {
	count := node.get_child_count()

	mut var_decl := var_decl_no_init(node)
	match count {
		0 {} // sth like int a; char c;
		1 {	// int g[6]; char s1[] = "hello"; struct N n;
			next_node := scanner.get_next(mut reader)!

			if var_decl.lhs.type.layers.len > 0 && var_decl.lhs.type.layers[0].layer_type is nodes.ArrayLayer && var_decl.lhs.type.layers[0].layer_type.dimension == none {
				rhs := handle_expr_rhs(next_node, mut reader)!
				assert rhs is nodes.SimpleRHS
				simple_rhs := rhs as nodes.SimpleRHS
				var_decl.lhs.type.layers[0].layer_type.dim = simple_rhs
			}

			if var_decl.lhs.type.is_callback() || var_decl.lhs.type.category == nodes.Category.struct || (next_node.type != nodes.NodeName.string_literal && var_decl.lhs.type.is_array()) {
				return var_decl  // eg. int g[6]; not to get 6 as rhs
			}

			rhs := handle_expr_rhs(next_node, mut reader)!
			var_decl.value = rhs
		}
		2 {
			type, _ := parse_type(node.attributes['type'], 0)
			is_array := type.layers.len > 0 && type.layers[0].layer_type is nodes.ArrayLayer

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
			rhs := handle_expr_rhs(next_node, mut reader)!
			var_decl.value = rhs
		}
		else {
			type, _ := parse_type(node.attributes['type'], 0)

			if type.is_array() {
				mut dimension := 0

				for layer in type.layers {
					if layer.layer_type is nodes.ArrayLayer {
						dimension += 1
						next_node := scanner.get_next(mut reader)!
						assert next_node.type == nodes.NodeName.integer_literal, 'array dimension is not integer literal'
					} else {
						// not supported
					}
				}

				if count == dimension + 1 {
					next_node := scanner.get_next(mut reader)!
					assert next_node.type == nodes.NodeName.init_list_expr, 'incorrect counts'
					var_decl.value = var_decl_init_list_expr(next_node, mut reader)!
				}
			} else {
				log.warn('unknown var decl')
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
			if node.get_child_count() == 0 {
				expr := scanner.read_from_file(node, mut reader)!
				return error('Unexposed expression, cannot proceed: ${expr}')
			} else {
				next_node := scanner.get_next(mut reader)!
				rhs = handle_expr_rhs(next_node, mut reader)!
			}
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
			next_node := scanner.get_next(mut reader)!
			rhs = handle_expr_rhs(next_node, mut reader)!
		}
		.member_ref_expr, .array_subscript_expr {
			rhs = member_subscript_expr(node, mut reader)!
		}
		.unary_expr {
			rhs = handle_unary_expr(node, mut reader)!
		}
		.c_style_cast_expr {
			next_node := scanner.get_next(mut reader)! // ignoring cast here :)
			rhs = handle_expr_rhs(next_node, mut reader)!
		}
		.parm_decl {
			// add. callback function?
		}
		else {
			rhs = handle_expr_rhs_simple(node, mut reader)!
		}

	}
	return rhs
}

fn handle_unary_expr(node nodes.Node, mut reader io.BufferedReader) !nodes.UnaryOp {
	expr := scanner.read_from_file(node, mut reader)!

	code := expr.expr
	if !code.starts_with('sizeof') {
		return error('unary expression "${code}" not supported')
	}

	count := node.get_child_count()
	mut var := nodes.RHS{}
	if count == 0 {
		type := code.find_between('(', ')')

		mp := ['char', 'short', 'int', 'long', 'float', 'double']
		if type !in mp {return error('sizeof with type "${type}" not supported')}

		var = nodes.SimpleRHS {
			type: nodes.Type {
				base_name: type
			}
		}
	} else if count == 1 {
		next_node := scanner.get_next(mut reader)!
		inner_expr := handle_expr_rhs(next_node, mut reader)!

		var = inner_expr
	} else {
		panic('unknown expression "${expr}" not supported')
	}

	ans := nodes.UnaryOp {
		operator: 'sizeof'
		variable: var
	}

	return ans
}

fn binary_operator_assign(node nodes.Node, mut reader io.BufferedReader) !nodes.AssignNode {
	mut next_node := scanner.get_next(mut reader)!
	lhs := handle_expr_lhs(next_node, mut reader)!

	next_node = scanner.get_next(mut reader)!
	mut rhs := handle_expr_rhs(next_node, mut reader)!

	ans := nodes.AssignNode {
		lhs: lhs
		rhs: rhs
		operator: node.attributes['name']
	}

	return ans
}

fn binary_operator(node nodes.Node, mut reader io.BufferedReader) !nodes.BinaryOp {
	if node.type == nodes.NodeName.paren_expr {
		next_node := scanner.get_next(mut reader)!
		return binary_operator(next_node, mut reader)!
	} else if node.type != nodes.NodeName.binary_operator {
		value := handle_expr_rhs(node, mut reader)!
		expr := nodes.BinaryOp {
			value: value
			type: value.type
		}
		return expr
	}

	op := node.attributes['name']

	mut next_node := scanner.get_next(mut reader)!
	left := binary_operator(next_node, mut reader)!

	next_node = scanner.get_next(mut reader)!
	right := binary_operator(next_node, mut reader)!

	type, _ := parse_type(node.attributes['type'], 0)

	expr := nodes.BinaryOp {
		operator: op
    	left: &left
     	right: &right
      	type: type
	}

	return expr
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

	for {
		cond := !stack.is_empty() && stack.peek()! == 1 && !array_subscript_stack.is_empty() && stack.len() == array_subscript_stack.peek()!.location + 1
		if cond {
			member_subscript_expr_pending(next_node, mut array_subscript_stack, mut steps, mut reader)!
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

	type, _ := parse_type(node.attributes['type'], 0)

	mut memsubs := nodes.MemSubs {
		steps: steps
		type: type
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

	if container.expr is nodes.MemSubs {
		container.expr.steps = inner
	} else {
		panic('Access node with kind: parenthesis must have expr type: Memsubs')
	}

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
				type: memsubs.type
			}
		}
		.unary_operator {
			lhs = unary_op_deref(node, mut reader)!
		}
		.paren_expr { // probably ok to ignore parenthesis in this case
			next_node := scanner.get_next(mut reader)!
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
	type, _ := parse_type(node.attributes['type'], 0)

	lhs := nodes.LHS {
		base: node.attributes['name']
		type: type
	}

	return lhs
}

fn handle_expr_rhs_simple(node nodes.Node, mut reader io.BufferedReader) !nodes.SimpleRHS {
	mut rhs := nodes.SimpleRHS{}

	match node.type {
		.integer_literal, .floating_literal, .string_literal {
			type, _ := parse_type(node.attributes['type'], 0)

			rhs = nodes.SimpleRHS {
				value: node.attributes['value'] // getting 4.5f from here
				type: type
			}
		}
		.character_literal {
			mut type := nodes.Type {
				category: nodes.Category.primitive
				base_name: 'char'
			}
			if !node.attributes['value'].contains('\'') {
				panic('unknown thing happening here')
			}
			rhs = nodes.SimpleRHS {
				value: node.attributes['value']
				type: type
			}
		}
		.decl_ref_expr { // eg. int[n];
			type, _ := parse_type(node.attributes['type'], 0)

			rhs = nodes.SimpleRHS {
				value: node.attributes['name']
				type: type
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
		else {
			println('unknown rhs node: ${node}')
		}
	}
	return rhs
}

fn handle_conditional_operator(node nodes.Node, mut reader io.BufferedReader) !nodes.Conditional {
	count := node.get_child_count()
	assert count == 3, 'conditional op does not have 3 children'

	mut next_node := scanner.get_next(mut reader)! 	// can be parenthesis then conditional op

	mut cond := nodes.RHS{}
	match next_node.type {
		.binary_operator {
			if next_node.attributes['name'] == '=' {
				println('pointless')
			}
			bin_op := binary_operator(next_node, mut reader)!
			cond = bin_op
		}
		.paren_expr {
			log.warn('${node.line}:${node.column} please remove parenthesis..')
			scanner.skip_node(next_node, mut reader)!
			next_node = scanner.get_next(mut reader)!

			scanner.skip_node(next_node, mut reader)!
			next_node = scanner.get_next(mut reader)!

			scanner.skip_node(next_node, mut reader)!
			return nodes.Conditional{}
		}
		else {
			rhs := handle_expr_rhs_simple(next_node, mut reader)! as nodes.SimpleRHS
			cond = rhs
		}
	}

	next_node = scanner.get_next(mut reader)!
	rhs_true := handle_expr_rhs(next_node, mut reader)!

	next_node = scanner.get_next(mut reader)!
	rhs_false := handle_expr_rhs(next_node, mut reader)!

	type, _ := parse_type(node.attributes['type'], 0)

	conditional := nodes.Conditional {
		condition: cond
		result_true: rhs_true
		result_false: rhs_false
		type: type
	}

	return conditional
}

fn parse_qualifiers(type string, begin u8) (nodes.Qualifiers, u8) {
	mut qualifiers := nodes.Qualifiers{}

	mut i := begin
	mut ch := type[i]

	for ch == `C` || ch == `V` || ch == `R` {
		if ch == `C` {
			qualifiers.const = true
		} else if ch == `V` {
			qualifiers.volatile = true
		} else if ch == `R` {
			qualifiers.reserved = true
		} else {
			panic('Expected: C,V,R: got "${ch}"')
		}
		i++
		ch = type[i]
	}

	return qualifiers, i
}

fn parse_type(type string, begin u8) (nodes.Type, u8) {
	if type.len == 0 || ! type.contains(':') {
		panic('sth wrong here: "${type}"')
		return nodes.Type{}, 0
	}

	mut i := begin
	mut qualifiers := nodes.Qualifiers{}

	qualifiers, i = parse_qualifiers(type, i)
	mut ch := type[i]

	mut category := nodes.Category.primitive
	if ch < 114 {
		if ch == `p` {

		} else if ch == `e` {
			category = .enum
		} else {
			panic('Expected: p,e,s,u: got "${ch}"')
		}
	} else {
		if ch == `s` {
			category = .struct
		} else if ch == `u` {
			category = .union
		} else {
			panic('Expected: p,e,s,u: got "${ch}"')
		}
	}
	i++

	assert type[i] == `:`, 'expected ":"'

	i++
	ch = type[i]

	start := i
	for ch != `|` {
		i++
		ch = type[i]
	}

	assert ch == `|`
	base_name := type[start..i]

	mut ret := nodes.Type {
		qualifiers: qualifiers
		category: category
		base_name: base_name
	}

	i++

	if i >= type.len || type[i] == `)` || type[i] == `;` {
		return ret, i
	}

	mut layers := []nodes.Layer{}

	mut layer := nodes.Layer{}
	layer, i = parse_layer(type, i)
	layers << layer

	for i < type.len && type[i] != `)` && type[i] != `;`  {
		assert type[i] == `,`

		i++

		layer, i = parse_layer(type, i)
		layers << layer
	}

	ret.layers = layers

	return ret, i
}

fn parse_number(type string, idx u8) (int, u8) {
	mut i := idx

	for i < type.len && type[i] >= `0` && type[i] <= `9` {
		i++
	}

	if i == idx {
		panic('expected positive digit')
	}

	return type[idx..i].int(), i
}

fn parse_layer(type string, idx u8) (nodes.Layer, u8) {
	mut qualifiers, mut i := parse_qualifiers(type, idx)
	mut ch := type[i]

	mut layer_type := nodes.LayerType{}
	if ch == `P` {
		layer_type = nodes.PointerLayer{}
		i++
	} else if ch == `A` {
		i++

		mut array_layer := nodes.ArrayLayer{}

		if type[i] != `?` {
			mut num := -1
			num, i = parse_number(type, i)

			array_layer.dimension = num
		} else {
			i++
		}

		layer_type = array_layer
	} else if ch == `F` {
		i++
		ch = type[i]

		mut function_layer := nodes.FunctionLayer{}

		if ch == `?` {

		} else if ch == `0` {
			function_layer.param_count = 0
			i++
		} else if ch > `0` && ch <= `9` {
			mut num := -1
			num, i = parse_number(type, i)

			function_layer.param_count = num

			if type[i] == `v` {
				function_layer.variadic = true
				i++
			}

			assert type[i] == `(`
			i++

			mut param_types := []nodes.Type{}

			mut parsed_type := nodes.Type{}
			parsed_type, i = parse_type(type, i)
			param_types << parsed_type

			for type[i] == `;` {
				i++

				parsed_type, i= parse_type(type, i)
				param_types << parsed_type
			}

			assert type[i] == `)`
			function_layer.param_types = param_types
		} else {
			panic('Expected: digit or ?: got "${ch}"')
		}

		layer_type = function_layer
	} else {
		panic('Expected: P,A,F; got "${ch}"')
	}

	layer := nodes.Layer {
		qualifiers: qualifiers
		layer_type: layer_type
	}

	return layer, i
}
