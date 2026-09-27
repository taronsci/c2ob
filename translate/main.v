module main

import parser
import scanner
import lowerer
import nodes
import os
import io
import generator

const file_name := '../examples/c_ast/control_flow.txt'

fn main() {
	// if os.args.len < 2 {
		// eprintln('usage: ./main <file>.pas')
		// return
	// }

	// file_name := os.args[1]
	// file_name := '../examples/c_ast/other.txt'
	mut file := os.open(file_name) or {
		eprintln('Failed to open file "${file_name}": ${err}')
		return
	}
	defer {
		file.close()
	}

	mut reader := io.new_buffered_reader(reader: file)
	begin(mut reader) or {
		println('error: ${err}')
		println('end of file')
		return
	}
}

fn begin(mut reader io.BufferedReader) ! {
	// mut c_nodes := []nodes.IRNode{}

	mut file := os.create('results.txt') or {
		eprintln('Failed to open file "result.txt": ${err}')
		return
	} defer {
		file.close()
	}

	mut struct_context := parser.StructContext{}
	for {
		reader.peek(1) or {
			if reader.end_of_stream() {
				break
			}
			println('Unknown error: "${err}"')
			println('Stopping execution')
			return
		}

		next_node := scanner.get_next(mut reader)!
		c_node := parser.handle_node(next_node, mut reader, mut struct_context)!
		println('node is: ${c_node}')
		// c_nodes << c_node

		mut ctx := lowerer.Context {}

		oberon_nodes := lowerer.lower(c_node, mut ctx)
		for node in oberon_nodes {
			line := generator.generate(node)
			file.write_string(line) or {
				println('failed to write to file')
			}
			file.write_string('\n') or {println('failed to write to file')}
		}
	}

	// println('Finished parsing file.\nStarting Analysis')
	// println('Finished Analysis.\nStarting Lowering')
}
