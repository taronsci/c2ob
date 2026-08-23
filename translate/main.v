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
}

struct Context {
	return_type string
}

fn main() {
	// if os.args.len < 2 {
		// eprintln('usage: ./main <file>.pas')
		// return
	// }

	// file_name := os.args[1]
	file_name := '../examples/c_ast/functions.txt'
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
	ctx := Context{}
	for !reader.end_of_stream() {
		next_node := get_next(mut reader)!
		handle_node(next_node, mut reader, ctx)!
	}
}

fn handle_compound_stmt(node nodes.Node, mut reader io.BufferedReader, ctx Context) ! {
	mut compound_stmt_stack := datatypes.Stack[int]{}
	mut count := node.get_child_count()

	nested_stmt(count, mut compound_stmt_stack)!

	for !compound_stmt_stack.is_empty() {
		next_node := get_next(mut reader)!

	  	if next_node.type == nodes.NodeName.compound_stmt {
			println('nested braces not supported??')
		}

		handle_node(next_node, mut reader, ctx)!

		nested_stmt(0, mut compound_stmt_stack)!
	}
}

// nested_stmt takes child count and a stack. It is for keeping track of nested elements of a node
// eg. finding out out when CompoundStmt ends
// the function returns false if the starting node has reached its end, and true if it still has children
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

fn handle_node(node nodes.Node, mut reader io.BufferedReader, ctx Context) ! {
	match node.type {
		.function_decl {
			handle_function_decl(node, mut reader)!
		}
		.compound_stmt {
			generator.compound_stmt_start() // this is probably not correct
			handle_compound_stmt(node, mut reader, ctx)!
		}
		.decl_stmt {
			handle_decl_stmt(node, mut reader)!
		}
		.for_stmt {
			handle_for_stmt(node, mut reader, ctx)!
		}
		.if_stmt {
			handle_if_stmt(node, mut reader, ctx)!
		}
		.switch_stmt {
			handle_switch_stmt(node, mut reader, ctx)!
		}
		// .case_stmt {
		// 	handle_case_stmt(node, mut reader, ctx)!
		// }
		.enum_decl {
			enm := handle_enum_decl(node, mut reader)!
			generator.enm(enm)
		}
		.struct_decl {
			strct := handle_struct_decl(node, mut reader)!
			generator.strct(strct)
		}
		.typedef_decl {
			type := handle_typedef_decl(node, mut reader)!
			generator.typedef(type)
		}
		.break_stmt {
			// handle_break_stmt(node, mut reader)
		}
		.unary_operator {
			unary_op := get_unary(node, mut reader)!
			generator.unary(unary_op)
		}
		.compound_assign_operator {
			assign_node := binary_operator_assign(node, mut reader)!
			generator.assign(assign_node)
		}
		.binary_operator {
			if node.attributes['name'] != '=' {
				println('probably pointless?')
				binary_op := binary_operator_non_assign(node, mut reader)!
				generator.expr(binary_op)
			} else {
				assign_node := binary_operator_assign(node, mut reader)!
				generator.assign(assign_node)
			}
		}
		.while_stmt {
			handle_while_stmt(node, mut reader, ctx)!
		}
		.do_stmt {
			handle_do_stmt(node, mut reader, ctx)!
		}
		.call_expr {
			func_call := handle_call_expr(node, mut reader)!
			generator.func_call(func_call)
		}
		.return_stmt {
			ret := handle_return_stmt(node, mut reader, ctx)!
			generator.return(ret)
		}
		else {
			println('Node not supported yet: ${node}')
			skip_node(node, mut reader)!
		}
	}
}

fn handle_return_stmt(node nodes.Node, mut reader io.BufferedReader, ctx Context) !nodes.ReturnNode {
	next_node := get_next(mut reader)!

	rhs := handle_expr_rhs(next_node, mut reader)!

	ret := nodes.ReturnNode {
		value: rhs
		expected_type: ctx.return_type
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

	mut param_type_list := next_node.attributes['type'].find_between('(', ')').split(',')
	for mut str in param_type_list {
		str = str.trim(' ')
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

fn handle_while_stmt(node nodes.Node, mut reader io.BufferedReader, ctx Context)! {
	count := node.get_child_count()
	assert count == 2, 'while stmt should have 2 children'

	mut next_node := get_next(mut reader)!
	if next_node.type != nodes.NodeName.binary_operator {
		println('unsupported while loop condition.')
	}

	while_ops := ['<','>','>=','<=']
	if next_node.attributes['name'] !in while_ops {
		println('not a good Oberon while loop')
	}

	binary_op := binary_operator_non_assign(next_node, mut reader)!
	generator.while(binary_op)

	next_node = get_next(mut reader)!

	if next_node.type == nodes.NodeName.compound_stmt {
		handle_compound_stmt(next_node, mut reader, ctx)!
	} else {
		println('while has 1 line')
		handle_node(next_node, mut reader, ctx)!
	}

	generator.compound_stmt_end(';')
}

fn handle_do_stmt(node nodes.Node, mut reader io.BufferedReader, ctx Context)! {
	println('do while stmt')
	count := node.get_child_count()
	assert count == 2, 'do stmt should have 2 children'

	mut next_node := get_next(mut reader)!

	generator.repeat()

	if next_node.type == nodes.NodeName.compound_stmt {
		handle_compound_stmt(next_node, mut reader, ctx)!
	} else {
		println('do has 1 line')
		handle_node(next_node, mut reader, ctx)!
	}

	next_node = get_next(mut reader)!
	if next_node.type != nodes.NodeName.binary_operator {
		println('unsupported do while loop condition.')
	}

	while_ops := ['<','>','>=','<=']
	if next_node.attributes['name'] !in while_ops {
		println('not a good Oberon do while loop')
	}

	binary_op := binary_operator_non_assign(next_node, mut reader)!
	generator.until(binary_op)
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

fn handle_function_decl(node nodes.Node, mut reader io.BufferedReader) ! {
	println('start of function')
	if node.attributes['name'] == 'main' {
		return
	}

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
	generator.function_decl(func_node)

	if !exists_body {
		return // need to do sth here
	}

	return_type := node.attributes['return']
	ctx := Context {
		return_type: return_type
	}
	next_node := get_next(mut reader)!
	assert next_node.type == nodes.NodeName.compound_stmt
	handle_compound_stmt(next_node, mut reader, ctx)!
	generator.compound_stmt_end(' ${func_node.name};')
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

fn handle_if_stmt(node nodes.Node, mut reader io.BufferedReader, ctx Context) ! {
	println('reached if stmt')
	mut count := node.get_child_count()

	if count != 2 {
		println('if stmt should have 2 children?')
	}
	mut next_node := get_next(mut reader)!

	println('IF')
	if next_node.type == nodes.NodeName.binary_operator {
		if next_node.attributes['name'] == '=' {
			println('WARNING: if stmt has = in condition')
		}
		mut expr := binary_operator_non_assign(next_node, mut reader)!
		generator.expr(expr)
	} else {
		if next_node.type == nodes.NodeName.unexposed_expr {
			println('if stmt: type is ${next_node.attributes['type']}')
		}
	}
	println('THEN')

	// body of if IfStmt
	next_node = get_next(mut reader)!
	count = next_node.get_child_count()

	if next_node.type == nodes.NodeName.compound_stmt {
		println('if has {}: chld count ${count}')
		handle_compound_stmt(next_node, mut reader, ctx)!
	} else {
		println('if has 1 line')
		handle_node(next_node, mut reader, ctx)!
	}
	generator.compound_stmt_end(';')
}

fn handle_switch_stmt(node nodes.Node, mut reader io.BufferedReader, ctx Context) ! {
	println('reached switch stmt')
  	mut count := node.get_child_count()
   	if count != 2 {
   		println('not a typical switch. Has ${count} children')
    }
    mut next_node := get_next(mut reader)!
    for next_node.type == nodes.NodeName.unexposed_expr {
   		next_node = get_next(mut reader)!
    }

    mut contr_expr := ' '
    if next_node.type == nodes.NodeName.binary_operator {
    	if next_node.attributes['name'] == '=' {
     		println('WARNING: switch stmt has = in controlling_expr')
     	}
		mut expr := binary_operator_non_assign(next_node, mut reader)!
		contr_expr = expr.expr
	} else if next_node.type == nodes.NodeName.decl_ref_expr {
		contr_expr = next_node.attributes['name']
	} else {
		println('unknown switch controlling_expr')
	}

	mut switch_node := nodes.SwitchNode {
		controlling_expr: contr_expr
	}
	println('CASE ${switch_node.controlling_expr} OF')

	next_node = get_next(mut reader)!
  	assert next_node.type == nodes.NodeName.compound_stmt

   	mut stack := datatypes.Stack[int]{}
	count = next_node.get_child_count()
	nested_stmt(count, mut stack)!

	mut cur_case_node := nodes.CaseNode{}
	mut first := true
	for !stack.is_empty() { // this is for compound_stmt
		next_node = get_next(mut reader)!

		if next_node.type == nodes.NodeName.case_stmt {
			if !first {
				switch_node.cases << cur_case_node
				println('|')
			}
			first = false

			cur_case_node = handle_case_stmt(next_node, mut reader, ctx)!
		} else if next_node.type == nodes.NodeName.break_stmt {
			println('exists break') // should handle brakes not being there
		} else {
			println('handling switch node')
			handle_node(next_node, mut reader, ctx)!
		}

		nested_stmt(0, mut stack)!
	}
	// handle ELSE
	println('finished switch')
	generator.compound_stmt_end(';')
}

fn handle_case_stmt(node nodes.Node, mut reader io.BufferedReader, ctx Context) !nodes.CaseNode {
	println('case stmt')
	if node.get_child_count() != 2 {
		println('case stmt with ${node.attributes['children']} childern. Expected 2.')
	}

	mut next_node := get_next(mut reader)!
	assert next_node.type == nodes.NodeName.unexposed_expr

	next_node = get_next(mut reader)!
	mut case := ' '
	if next_node.type == nodes.NodeName.binary_operator {
		assert next_node.attributes['name'] != '=', 'if stmt has = in condition'
		mut expr := binary_operator_non_assign(next_node, mut reader)!
		case = expr.expr
	} else if next_node.type == nodes.NodeName.decl_ref_expr {
		case = next_node.attributes['name']
	} else {
		println('unknown case case')
	}

	ans := nodes.CaseNode {
		case: case
	}
	println('${ans.case}:')

	next_node = get_next(mut reader)!
	println('2nd child of case node is ${next_node.type}')
	handle_node(next_node, mut reader, ctx)!

	return ans
}


fn handle_for_stmt(node nodes.Node, mut reader io.BufferedReader, ctx Context) ! {
	mut count := node.get_child_count()
	println('encountered for stmt with children ${count}')

	if count != 4 {
		println('this type of for stmt is not supported')
	}

	mut for_stmt_stack := datatypes.Stack[int]{}
	mut for_started := nested_stmt(count, mut for_stmt_stack)!

	// init part of for stmt
	mut next_node := get_next(mut reader)!
	mut vars := []nodes.VarDecl{}
	if next_node.type == nodes.NodeName.binary_operator {
		if next_node.attributes['name'] != '=' {
			println('for stmt has non-assign in init section')
		}
		mut expr := binary_operator_assign(next_node, mut reader)!
		generator.assign(expr) // this should be given to for
	} else if next_node.type == nodes.NodeName.decl_stmt{
		vars = handle_decl_stmt(next_node, mut reader)!
	} else {
		println('error in for stmt init: only decl_stmt is supported')
	}

	for_started = nested_stmt(0, mut for_stmt_stack)!

	assert for_stmt_stack.peek()! == 3

	// condition part of for stmt
	next_node = get_next(mut reader)!
	if next_node.type != nodes.NodeName.binary_operator {
		println('error in for stmt cond: only binary_operator is supported')
	}

	for_ops := ['<','>','>=','<=']
	if next_node.attributes['name'] !in for_ops {
		println('not a good Oberon for loop')
	}

	// handle for binary op
	if next_node.attributes['name'] == '=' {
		println('WARNING: for stmt has assign in update section. This will be infinite loop')
	}
	mut expr := binary_operator_non_assign(next_node, mut reader)!
	generator.expr(expr) //this should be given to for

	for_started = nested_stmt(0, mut for_stmt_stack)!
	assert for_stmt_stack.peek()! == 2

	// update part
	next_node = get_next(mut reader)!

	if next_node.type != nodes.NodeName.unary_operator {
		println('error in for stmt update: only unary_operator is supported')
	}

	unary_op := get_unary(next_node, mut reader)!

	for_started = nested_stmt(0, mut for_stmt_stack)!
	assert for_stmt_stack.peek()! == 1

	println('avrs is ${vars}.')
	if vars.len > 1 {
		println('for has multiple inits')
	}

	if vars.len != 0 && vars[0].lhs.base != unary_op.variable {
		println('maybe not a good oberon for')
	}
	if vars.len == 0 {
		println('no init vars given to for generator')
	} else {
	 	generator.for_stmt(vars, unary_op)
	}

	//body of for stmt
	next_node = get_next(mut reader)!
	count = next_node.get_child_count()

	if next_node.type == nodes.NodeName.compound_stmt {
		println('for has {}: chld count ${count}')
		handle_compound_stmt(next_node, mut reader, ctx)!
	} else {
		println('for has 1 line')
		handle_node(next_node, mut reader, ctx)!
	}

	generator.compound_stmt_end(';')
}

fn get_unary(node nodes.Node, mut reader io.BufferedReader) !nodes.UnaryOp {
	println('getting unary op from node ${node}')
	oper := node.attributes['op'] // this should be ++ or -- in case of for stmt
	pos := node.attributes['pos']

	next_node := get_next(mut reader)!
	if next_node.type != nodes.NodeName.decl_ref_expr {
		println('error is get_unary')
	}

	op := nodes.UnaryOp {
		variable: next_node.attributes['name']
		operation: oper // this should be ++ or -- in case of for stmt
		position: pos
	}// i could check here whether the operation is being done on an appropriate type.

	return op
}

fn handle_decl_stmt(node nodes.Node, mut reader io.BufferedReader) ![]nodes.VarDecl {
	println('start of decl_stmt')
	mut count := node.get_child_count()

	mut vars := []nodes.VarDecl{}
	for _ in 0 .. count {
		next_node := get_next(mut reader)!

		match next_node.type {
			.var_decl {
				var := var_decl(next_node, mut reader)!
				generator.var_decl(var)
				vars << var
			}
			else {
				println('unknown decl, type=${next_node.type} not supported')
			}
		}
	}
	println('end of decl_stmt')
	return vars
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
		/*
		struct Data d = {
    		.y = 50,
        	.arr = {
           		[1] = 100
            }
        }
        */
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

			next_node := get_next(mut reader)!
			if is_struct || (next_node.type != nodes.NodeName.string_literal && is_arr) {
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

				next_node = get_next(mut reader)!
				assert next_node.type == nodes.NodeName.init_list_expr, 'incorrect counts'

				var_decl.value = var_decl_init_list_expr(next_node, mut reader)!

				return var_decl
			}
			println('unknown var decl')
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
			rhs = handle_unexposed(node, mut reader)!
		}
		.init_list_expr {
			rhs = var_decl_init_list_expr(node, mut reader)!
		}
		else {
			rhs = handle_expr_rhs_simple(node, mut reader)!
		}

	}
	return rhs
}

fn handle_unexposed(node nodes.Node, mut reader io.BufferedReader) !nodes.RHS {
	mut next_node := get_next(mut reader)!

	mut rhs := nodes.RHS{}
	match next_node.type {
		.unexposed_expr {
			next_node = get_next(mut reader)!
			rhs = handle_expr_rhs_simple(next_node, mut reader)!
		}
		else {
			rhs = handle_expr_rhs(next_node, mut reader)!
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

fn binary_operator_non_assign(node nodes.Node, mut reader io.BufferedReader) !nodes.BinaryOp {
	txt := node.attributes['offsets']
	println('starting binary_op non assign: ${txt}')

	skip_node(node, mut reader)!

	println('expression end reached')

	query := r'^(\d+)-(\d+)$'
	mut re := regex.regex_opt(query) or { panic(err) }
	re.match_string(txt)

	mut ans := nodes.BinaryOp {
		start_offset: re.get_group_by_id(txt, 0).int()
		end_offset: re.get_group_by_id(txt, 1).int()
	}
	read_expr(mut ans)!

	return ans
}

fn handle_expr_lhs(node nodes.Node, mut reader io.BufferedReader) !nodes.LHS {
	mut lhs := nodes.LHS{}

	match node.type {
		.decl_ref_expr {
			lhs = lhs_decl_ref_expr(node)
		}
		.member_ref_expr, .array_subscript_expr {
			bin_op := binary_operator_non_assign(node, mut reader)!
			lhs = nodes.LHS {
				base: bin_op.expr
				type: 'complex'
			}
		}
		.unary_operator { // only dereferenced pointer
			println('dereferenced pointer not supported for lhs')
		}
		.paren_expr { // probably ok to ignore parenthesis
			next_node := get_next(mut reader)!
			lhs = handle_expr_lhs(next_node, mut reader)!
		}
		else {
			println('unknown for lhs: ${node}')
		}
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
		.member_ref_expr, .array_subscript_expr {
			bin_op := binary_operator_non_assign(node, mut reader)!
			rhs = nodes.SimpleRHS {
				value: bin_op.expr
				type: nodes.NodeName.default.str()
			}
		}
		.binary_operator {
			if node.attributes['name'] == '=' {
				assign_node := binary_operator_assign(node, mut reader)!
				generator.assign(assign_node)
				if assign_node.rhs !is nodes.SimpleRHS {
					println('unknown operation: rhs has unknown binary op')
				}
				rhs = assign_node.rhs as nodes.SimpleRHS
			} else {
				bin_op := binary_operator_non_assign(node, mut reader)!
				rhs = nodes.SimpleRHS {
					value: bin_op.expr
				}
			}
			rhs.type = 'complex'
		}
		.unary_operator { // a = -6; dereferenced pointer not covered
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
			bin_op := binary_operator_non_assign(next_node, mut reader)!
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
	println('cond is ${cond}')

	next_node = get_next(mut reader)!

	// print('IF')
	// print('${rhs.value} THEN')
	rhs_true := handle_expr_rhs(next_node, mut reader)!
	// print('${rhs_true.value} THEN')

	next_node = get_next(mut reader)!

	rhs_false := handle_expr_rhs(next_node, mut reader)!
	// print('${rhs_false.value} THEN')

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

fn read_expr(mut node nodes.BinaryOp) ! {
	file_name := '../examples/c_input/functions.c'

	mut file := os.open(file_name) or {
		eprintln('Failed to open file "${file_name}": ${err}')
		return
	}
	defer {
		file.close()
	}

	file.seek(node.start_offset, .start)!

	length := node.end_offset - node.start_offset
	mut buf := []u8{len: length}

	file.read(mut buf)!
	println('read expr: ${buf.bytestr()}')
	node.expr = buf.bytestr()
}
