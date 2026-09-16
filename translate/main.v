module main

import parser
import scanner
import lowerer
import os
import io

const file_name := '../examples/c_ast/basics.txt'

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
		println('end of file')
		return
	}
}

fn begin(mut reader io.BufferedReader) ! {
	for !reader.end_of_stream() {
		next_node := scanner.get_next(mut reader)!
		c_node := parser.handle_node(next_node, mut reader)!
		println('node is: ${c_node}')
		mut ctx := lowerer.Context{}
		lowerer.lower(c_node, mut ctx)
	}
}
