module main

import parser
import scanner
import lowerer
import nodes
import oberon_nodes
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

	mut reader := io.new_buffered_reader(reader: file)
	begin(mut reader) or {
		println('error: ${err.msg()}')
		println('end of file')
		return
	}
}

fn begin(mut reader io.BufferedReader) ! {
	// mut c_nodes := []nodes.IRNode{}

	mut file := os.create('results.mod') or {
		eprintln('Failed to open file "result.mod": ${err}')
		return
	} defer {
		file.close()
	}

	mut ctx := lowerer.Context{}

	mut generated_code := []generator.Code{}
	mut index_of_main := -1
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
			// log.info('generating ${node.oberon_node.type_name()}')

			code := generator.generate_global(node)
			generated_code << code
			if code.is_main {
				index_of_main = generated_code.len - 1
			}
		}
	}

	file.write_string('MODULE results;\n') or {
		println('failed to write to file')
	}

	if index_of_main >= 0 {
		write_pre_begin(mut file, generated_code[index_of_main])
	}

	for i, code in generated_code {
		if i != index_of_main {
			// if code.type_section.len > 0 {
			// 	file.write_string('TYPE\n${code.type_section.join_lines()}\n\n') or {
			// 		println('failed to write to file')
			// 	}
			// }
			if code.body.len > 0 {
				file.write_string('${code.body.join_lines()}\n\n') or {
					println('failed to write to file')
				}
			}
		}
	}

	if index_of_main >= 0 {
		file.write_string('${generated_code[index_of_main].body.join_lines()}\n') or {
			println('failed to write to file')
		}
	}

	file.write_string('END results.\n') or {
		println('failed to write to file')
	}
}

fn write_pre_begin(mut file os.File, generated_code generator.Code) {
	if generated_code.const_section.len > 0 {
		file.write_string('CONST\n${generated_code.const_section.join_lines()}\n\n') or {
			println('failed to write to file')
		}
	}

	if generated_code.type_section.len > 0 {
		file.write_string('TYPE\n${generated_code.type_section.join_lines()}\n\n') or {
			println('failed to write to file')
		}
	}

	if generated_code.var_section.len > 0 {
		file.write_string('VAR\n${generated_code.var_section.join_lines()}\n\n') or {
			println('failed to write to file')
		}
	}
}
