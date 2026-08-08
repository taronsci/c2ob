module main

import os
import io
import generator
import datatypes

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
}


fn main() {
	// if os.args.len < 2 {
		// eprintln('usage: ./main <file>.pas')
		// return
	// }

	// file_name := os.args[1]
	file_name := '../examples/c_ast/basics.txt'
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
			cmpt_started = compound_stmt_started(count, mut compound_stmt_stack)!
		}
	}
}

fn compound_stmt_started(child_count int, mut compound_stmt_stack datatypes.Stack[int]) !bool {
	if !compound_stmt_stack.is_empty() {
		mut top := compound_stmt_stack.pop()!
		top -= 1
		compound_stmt_stack.push(top)
	}

	compound_stmt_stack.push(child_count)

	for !compound_stmt_stack.is_empty() && compound_stmt_stack.peek()! == 0 {
		compound_stmt_stack.pop()!
	}

	if compound_stmt_stack.is_empty() {
		generator.compound_stmt_end()
		return false
	}
	return true
}

fn handle_node(node_num int, node generator.Node, mut reader io.BufferedReader) ! {
	match node_num {
		0 {
			generator.function_decl(node)
		}
		1 {
			generator.compound_stmt_start()
		}
		2 {
			// line := reader.read_line()!
			// println('line is ${line}')
		}
		else {

		}
	}
}

// attribute = identifier "=" value ;
fn attribute(attribute string, mut node generator.Node) {
	pair := attribute.split("=")
	node.attributes[pair[0]] = pair[1]
}

// child_count = "children=" integer ;
fn child_count(count string) int {
	pair := count.split("=")
	println('end of line reached. child count is ${pair[1]}')
	return pair[1].int()
}

fn get_node_info(line string) (generator.Node, int) {
	lin := line.trim(' ') // remove later
	println('translating line: ${lin}')

	words := lin.split(" ")
	node_num := mp[words[0]]

	mut node := generator.Node{}
	for i := 1; i < words.len; i++ { //was -2
		attribute(words[i], mut node)
	}

	return node, node_num
}
