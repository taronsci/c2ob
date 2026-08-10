module main

import os
import io
import generator
import datatypes
import nodes

const mp := {
	'FunctionDecl': 0
	'CompoundStmt': 1
	'DeclStmt': 2
	'VarDecl': 3
	'IntegerLiteral': 4
	'BinaryOperator': 5
	'UnexposedExpr': 6
	'DeclRefExpr': 7
	'ReturnStmt': 8
	'StructDecl': 9

	'FloatingLiteral': 10
	'CharacterLiteral': 11
	'CXXBoolLiteralExpr': 12
	'StringLiteral': 13

	'UnaryOperator': 14
	'ParenExpr': 15
	'ImplicitCastExpr' : 16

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
	file_name := '../examples/c_ast/decl.txt'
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
	  if node_num == 1 {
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

fn handle_node(node_num int, node nodes.Node, mut reader io.BufferedReader) ! {
	match node_num {
		0 {
			generator.function_decl(node)
		}
		1 {
			generator.compound_stmt_start()
		}
		2 {
			handle_decl_stmt(node, mut reader)!
		}
		8 {
			println('return stmt not supported yet')
		}
		else {
			println('not supported yet')
		}
	}
}

fn handle_decl_stmt(node nodes.Node, mut reader io.BufferedReader) ! {
	println('start of decl_stmt')
	mut count := node.attributes['children'].int()
	// println('decl_stmt node: ${node} has ${count} children')

	mut decl_stmt_stack := datatypes.Stack[int]{}
	mut started := nested_stmt(count, mut decl_stmt_stack)!

	for !decl_stmt_stack.is_empty() {
		line := reader.read_line()! // these should be direct children of DeclStmt
		next_node, num := get_node_info(line)

		count = next_node.attributes['children'].int()
		_ = nested_stmt(count, mut decl_stmt_stack)!

		match num {
			3 {
				var := var_decl(next_node, mut decl_stmt_stack, mut reader)!
				generator.var_decl(var)
			}
			9 {
				println('struct decl not supported')
			}
			else {
				println('unknown decl, not supported: ${line}')
			}
		}
	}
	println('end of decl_stmt')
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
					14 { // int a = -6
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
					15 { // paren expr
						println('not supported 15')
						// this can have a binary op child
					}
					else {
						println('not supported unary op')
					}
				}
			} else if count == 2 {
				match num {
					5 { // like int a = b + 5;
						println('processing expression (Binary operator)')
						expression(next_node, mut reader)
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
      */
      println('var_decl 2 not supported yet')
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
fn expression(node nodes.Node, mut reader io.BufferedReader) {
	println('not today :)')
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

fn get_node_info(line string) (nodes.Node, int) {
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
