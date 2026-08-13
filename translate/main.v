module main

import os
import io
import generator
import datatypes
import nodes
import regex

const mp := {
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
	'CXXBoolLiteralExpr': nodes.NodeName.cxx_bool_literal_expr
	'StringLiteral': nodes.NodeName.string_literal

	'UnaryOperator': nodes.NodeName.unary_operator
	'ParenExpr': nodes.NodeName.paren_expr
	'ImplicitCastExpr': nodes.NodeName.implicit_cast_expr
	'ForStmt': nodes.NodeName.for_stmt

	'IfStmt': nodes.NodeName.if_stmt
	'SwitchStmt': nodes.NodeName.switch_stmt

	// 2 + children under VarDecl
	// CallExpr
	// InitListExpr
	// ConditionalOperator
	// ArraySubscriptExpr
	// MemberExpr
}


fn main() {
	// if os.args.len < 2 {
		// eprintln('usage: ./main <file>.pas')
		// return
	// }

	// file_name := os.args[1]
	file_name := '../examples/c_ast/control_flow.txt'
	mut file := os.open(file_name) or {
		eprintln('Failed to open file "${file_name}": ${err}')
		return
	}
	defer {
		file.close()
	}

	mut reader := io.new_buffered_reader(reader: file)
	node(mut reader) or {
		println('end of file')
		return
	}
}

// node = node_type, {attribute}, child_count, {node};
fn node(mut reader io.BufferedReader) ! {
	mut compound_stmt_stack := datatypes.Stack[int]{}
	mut cmpt_started := false

	for !reader.end_of_stream() {
		mut line := reader.read_line()!

		node, node_num := get_node_info(line)

		handle_node(node_num, node, mut reader)!
	  if node_num == nodes.NodeName.compound_stmt {
			if cmpt_started == false {
				cmpt_started = true
			} else {
				println('nested braces not supported??')
			}
		}

		if cmpt_started {
			count := node.attributes['children'].int()
			cmpt_started = nested_stmt(count, mut compound_stmt_stack)!
			if !cmpt_started {
				generator.compound_stmt_end()
			}
		}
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

fn handle_node(node_num nodes.NodeName, node nodes.Node, mut reader io.BufferedReader) ! {
	match node_num {
		.function_decl {
			generator.function_decl(node)
		}
		.compound_stmt {
			generator.compound_stmt_start()
		}
		.decl_stmt {
			handle_decl_stmt(node, mut reader)!
		}
		.for_stmt {
			handle_for_stmt(node, mut reader)!
		}
		.if_stmt {
			handle_if_stmt(node, mut reader)!
		}
		.switch_stmt {
			handle_switch_stmt(node, mut reader)!
		}
		.return_stmt {
			println('return stmt not supported yet')
		}
		else {
			println('not supported yet')
		}
	}
}

fn handle_if_stmt(node nodes.Node, mut reader io.BufferedReader) ! {
	println('reached if stmt')
	mut count := node.attributes['children'].int()

	if count != 2 {
		println('if stmt should have 2 children?')
	}
	mut line := reader.read_line()!
	mut next_node, mut num := get_node_info(line)

	println('IF')
	if num == nodes.NodeName.binary_operator {
		mut expr := expression(next_node, mut reader)!
		read_expr(mut expr)!
		generator.expr(expr)
	} else {
		if num == nodes.NodeName.unexposed_expr {
			println('if stmt: type is ${next_node.attributes['type']}')
		}
	}
	println('THEN')

	// body of if IfStmt
	line = reader.read_line()!
	next_node, num = get_node_info(line)
	count = next_node.attributes['children'].int()

	if num == nodes.NodeName.compound_stmt {
		println('if has {}: chld count ${count}')
	} else {
		println('if has 1 line')
	}

	mut if_stack := datatypes.Stack[int]{}
	mut cmpt_started := nested_stmt(count, mut if_stack)!

	for !if_stack.is_empty() {
		line = reader.read_line()!
		next_node, num = get_node_info(line)

		handle_node(num, next_node, mut reader)!

		if cmpt_started {
			count = next_node.attributes['children'].int()
			cmpt_started = nested_stmt(count, mut if_stack)!
			if !cmpt_started {
				generator.compound_stmt_end()
			}
		}
	}

	assert if_stack.is_empty()
	assert cmpt_started == false
}

fn handle_switch_stmt(node nodes.Node, mut reader io.BufferedReader) ! {
	println('reached switch stmt')
}

fn handle_for_stmt(node nodes.Node, mut reader io.BufferedReader) ! {
	mut count := node.attributes['children'].int()
	println('encountered for stmt with children ${count}')

	if count != 4 {
		println('this type of for stmt is not supported')
	}

	mut for_stmt_stack := datatypes.Stack[int]{}
	mut for_started := nested_stmt(count, mut for_stmt_stack)!

	// init part of for stmt
	mut line := reader.read_line()!
	mut next_node, mut num := get_node_info(line)
	if num != nodes.NodeName.decl_stmt {
		println('error in for stmt init: only decl_stmt is supported')
	}

	vars := handle_decl_stmt(next_node, mut reader)!
	for_started = nested_stmt(0, mut for_stmt_stack)!

	assert for_stmt_stack.peek()! == 3

	// condition part of for stmt
	line = reader.read_line()!
	next_node, num = get_node_info(line)
	if num != nodes.NodeName.binary_operator {
		println('error in for stmt cond: only binary_operator is supported')
	}

	for_ops := ['<','>','>=','<=']
	if next_node.attributes['name'] !in for_ops {
		println('not a good Oberon for loop')
	}

	// handle for binary op
	mut expr := expression(next_node, mut reader)!
	read_expr(mut expr)!
	generator.expr(expr)

	for_started = nested_stmt(0, mut for_stmt_stack)!
	assert for_stmt_stack.peek()! == 2

	// update part
	line = reader.read_line()!
	next_node, num = get_node_info(line)

	if num != nodes.NodeName.unary_operator {
		println('error in for stmt update: only unary_operator is supported')
	}

	unary_op := get_unary(next_node, mut reader)!

	for_started = nested_stmt(0, mut for_stmt_stack)!
	assert for_stmt_stack.peek()! == 1

	println('avrs is ${vars}.')
	if vars.len > 1 {
		println('for has multiple inits')
	}

	if vars.len != 0 && vars[0].name != unary_op.variable {
		println('maybe not a good oberon for')
	}
	if vars.len == 0 {
		println('no init vars given to for generator')
	} else {
	 generator.for_stmt(vars, unary_op)
	}

	//body of for stmt
	line = reader.read_line()!
	next_node, num = get_node_info(line)
	count = next_node.attributes['children'].int()

	if num == nodes.NodeName.compound_stmt {
		println('for has {}: chld count ${count}')
	} else {
		println('for has 1 line')
	}

	mut for_stack := datatypes.Stack[int]{}
	mut cmpt_started := nested_stmt(count, mut for_stack)!

	for !for_stack.is_empty() {
		line = reader.read_line()!
		next_node, num = get_node_info(line)

		handle_node(num, next_node, mut reader)!

		if cmpt_started {
			count = next_node.attributes['children'].int()
			cmpt_started = nested_stmt(count, mut for_stack)!
			if !cmpt_started {
				generator.compound_stmt_end()
			}
		}
	}

	assert for_stack.is_empty()
	assert cmpt_started == false
}

fn get_unary(node nodes.Node, mut reader io.BufferedReader) !nodes.UnaryOp {
	println('getting unary op from node ${node}')
	oper := node.attributes['op'] // this should be ++ or -- in case of for stmt
	pos := node.attributes['pos']

	line := reader.read_line()!
	next_node, num := get_node_info(line)
	if num != nodes.NodeName.decl_ref_expr {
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
	mut count := node.attributes['children'].int()
	// println('decl_stmt node: ${node} has ${count} children')

	mut decl_stmt_stack := datatypes.Stack[int]{}
	mut started := nested_stmt(count, mut decl_stmt_stack)!

	mut vars := []nodes.VarDecl{}
	for !decl_stmt_stack.is_empty() {
		line := reader.read_line()! // these should be direct children of DeclStmt
		next_node, num := get_node_info(line)

		count = next_node.attributes['children'].int()
		_ = nested_stmt(count, mut decl_stmt_stack)!

		match num {
			.var_decl {
				var := var_decl(next_node, mut decl_stmt_stack, mut reader)!
				generator.var_decl(var)
				vars << var
			}
			.struct_decl {
				println('struct decl not supported')
			}
			else {
				println('unknown decl, not supported: ${line}')
			}
		}
	}
	println('end of decl_stmt')
	return vars
}

fn var_decl(node nodes.Node, mut decl_stmt_stack datatypes.Stack[int], mut reader io.BufferedReader) !nodes.VarDecl {
	// println('processing var_decl node: ${node}')

	mut count := node.attributes['children'].int()

	match count {
		0 { // sth like int a; char c;
			mut var := nodes.VarDecl {
				name: node.attributes['name']
				type: node.attributes['type']
			}
			return var
		}
		1 {
			mut var := nodes.VarDecl {
				name: node.attributes['name']
				type: node.attributes['type']
			}

			mut line := reader.read_line()! // child of var_decl
			mut next_node, mut num := get_node_info(line)

			count = next_node.attributes['children'].int()

			if count == 0 { // sth like int a = 5;
				var.value = next_node.attributes['value']
				var.literal_type = num
			} else if count == 1 {
				match num {
					.unary_operator { // int a = -6
						line = reader.read_line()! // child of unary op
						next_node, num = get_node_info(line)
						count = next_node.attributes['children'].int()
						if count != 0 { // can be paren followed by binary op
							println('not supported')
						}
						_ = nested_stmt(count, mut decl_stmt_stack)!

						var.value = '-${next_node.attributes['value']}'
						var.literal_type = num
					}
					.paren_expr { // paren expr
						println('not supported 15')
						// this can have a binary op child
					}
					else {
						println('not supported unary op')
					}
				}
			} else if count == 2 {
				match num {
					.binary_operator { // like int a = b + 5;
						println('processing expression (Binary operator)')
						expression(next_node, mut reader)!
						//i dont have to count nested expressions here, I can somehow skip it
					}
					else{
						println('not supported 2+ children varDecl')
					}
				}
			}
			_ = nested_stmt(count, mut decl_stmt_stack)!

			return var
		}
		2 {
			/* sth like
				struct Data d = {
        	.y = 50,
         	.arr = {
          	[1] = 100
          }
        };

        or

        enum Color color = GREEN;
      */
      println('var_decl 2 not supported yet')
      return nodes.VarDecl{}
		}
		else{
			println('else')
		}
	}
	return error('error in var_decl')
}

// node (BinaryOperator)
 // ├─ leaf?       → output its value // eg. 4,7,10,11,12,13
 // ├─ wrapper?    → output child			// eg. 15, 16
 // ├─ unary?      → operator + child	// eg. 14
 // ├─ binary?     → left + operator + right	// eg. 5
 // ├─ call?       → function + "(" + args + ")" // eg. CallExpr
 // ├─ array subscript → array + "[" + index + "]" // ?
 // ├─ member access → object + . + member // eg. MemberExpr
 // ├─ ConditionalOperator → condition + ? + true + : + false // eg. ConditionalOperator
 // ├─ InitListExpr → comma-separated children // eg. InitListExpr
 // └─ X
fn expression(node nodes.Node, mut reader io.BufferedReader) !nodes.BinaryOp {
	txt := node.attributes['offsets']
	println('starting binary_op: {txt}')

	mut count := node.attributes['children'].int()
	mut stack := datatypes.Stack[int]{}
	mut binary_op_started := nested_stmt(count, mut stack)!

	for binary_op_started {
		line := reader.read_line()!
		next_node, _ := get_node_info(line)
		count = next_node.attributes['children'].int()
		binary_op_started = nested_stmt(count, mut stack)!
	}
	println('expression end reached')

	query := r'^(\d+)-(\d+)$'
	mut re := regex.regex_opt(query) or { panic(err) }
	re.match_string(txt)

	ans := nodes.BinaryOp {
		start_offset: re.get_group_by_id(txt, 0).int()
		end_offset: re.get_group_by_id(txt, 1).int()
	}

	return ans
}

// attribute = identifier "=" value ;
fn attribute(attribute string, mut node nodes.Node) {
	pair := attribute.split("=")
	if pair.len == 1 {
		node.attributes[pair[0]] = 'null'
		return
	}
	node.attributes[pair[0]] = pair[1]
}

// child_count = "children=" integer ;
fn child_count(count string) int {
	pair := count.split("=")
	println('end of line reached. child count is ${pair[1]}')
	return pair[1].int()
}

fn get_node_info(line string) (nodes.Node, nodes.NodeName) {
	lin := line.trim(' ') // remove later
	println('translating line: ${lin}')

	words := lin.split(" ")
	node_num := mp[words[0]]

	mut node := nodes.Node{}
	for i := 1; i < words.len; i++ { //was -2
		attribute(words[i], mut node)
	}

	return node, node_num
}

fn read_expr(mut node nodes.BinaryOp) ! {
	file_name := '../examples/c_input/control_flow.c'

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
