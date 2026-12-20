module main

import parser
import scanner
import lowerer
import os
import io
import generator
import log

// pub const ast_file_name = '../examples/c_ast/func_pointer_param.txt'
// pub const source_file_name = '../examples/c_input/func_pointer_param.c'

pub const ast_file_name = '../examples/evaluation/template.txt'
pub const source_file_name = '../examples/evaluation/template.c'

fn main() {
	log.set_level(.debug)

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

	module_name := 'results'
	mut reader := io.new_buffered_reader(reader: file)
	code := begin(module_name, mut reader) or {
		println('error: ${err.msg()}')
		println('end of file')
		return
	}

	mut output_file := os.create('${module_name}.mod') or {
		eprintln('Failed to open file "result.mod": ${err}')
		return
	} defer {
		output_file.close()
	}

	output_file.write_string(code) or {
		println('failed to write to output file')
	}
}

fn begin(module_name string, mut reader io.BufferedReader) !string {
	mut lowerer_context := lowerer.Context{}
	mut generator_context := generator.Context{}

	for {
		reader.peek(1) or {
			if reader.end_of_stream() {
				break
			}
			println('Unknown error: "${err}"')
			println('Stopping execution')
			return err
		}

		next_node := scanner.get_next(mut reader)!
		full_c_node := parser.handle_full_node(next_node, mut reader)!

		oberon_ir_nodes := lowerer.lower_full_node(full_c_node, mut lowerer_context) or {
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
      		return err
		}

		for node in oberon_ir_nodes {
			generator.generate_code(node, mut generator_context)
		}
	}

	return generator.generate_code_buffer(module_name, generator_context)
}
