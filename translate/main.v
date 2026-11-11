module main

import parser
import scanner
import lowerer
import nodes
import oberon_nodes
import os
import io
import generator

pub const ast_file_name = '../examples/c_ast/pointsto.txt'
pub const source_file_name = '../examples/c_input/pointsto.c'

fn main() {
	// if os.args.len < 2 {
		// eprintln('usage: ./main <file>.pas')
		// return
	// }

	// file_name := os.args[1]
	// file_name := '../examples/c_ast/other.txt'
	mut file := os.open(ast_file_name) or {
		eprintln('Failed to open file "${ast_file_name}": ${err}')
		return
	}
	defer {
		file.close()
	}

	mut reader := io.new_buffered_reader(reader: file)
	begin(mut reader) or {
		println('error: ${err.msg()}')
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

	mut ctx := lowerer.Context{}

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
		full_c_node := parser.handle_full_node(next_node, mut reader)!
		// println('full C node is: ${full_c_node}')
		// c_nodes << c_node

		oberon_ir_nodes := lowerer.lower_full_node(full_c_node, mut ctx) or {
			mut message := ''
			match err {
        		NotImplementedError {
            		eprintln('NotImplementedError: ${err}')
          		}
            	RefactorError {
           			eprintln('RefactorError: ${err}')
            	}
            	else {
             		eprintln('Unexpected error: ${err}')
             	}
    		}
      		return
		}
		// println('Oberon nodes are: ${oberon_ir_nodes}')

		for node in oberon_ir_nodes {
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
