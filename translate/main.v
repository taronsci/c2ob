module main

import ast_extractor
import parser
import scanner
import lowerer
import generator
import os
import io
import log

fn main() {
	// log.set_level(.debug)

	if os.args.len < 2 {
		eprintln('usage: ./translate <path_to_c_file>\nError messages and logs are printed to stderr (2>).')
		return
	}

	source_file_path := os.args[1]
	if !source_file_path.ends_with('.c') {
		eprintln('Input must be .c file')
		return
	}

	ast_file_path := '${source_file_path[..source_file_path.len - 1]}txt'
	ast_extractor.extract(source_file_path, ast_file_path)

	mut input_file := os.open(ast_file_path) or {
		eprintln('Failed to open ast file "${ast_file_path}": ${err}')
		return
	} defer {
		input_file.close()
	}

	last_separator := source_file_path.last_index_u8(`/`)

	module_name := source_file_path[last_separator+1..].all_before('.c').snake_to_camel()

	mut source := scanner.Source {
		file_path: source_file_path
		reader: io.new_buffered_reader(reader: input_file)
	}

	code := begin(module_name, mut source) or {
		println('error: ${err.msg()}')
		println('end of file')
		return
	}

	mut output_file := os.create('${source_file_path[..last_separator+1]}${module_name}.Mod') or {
		eprintln('Failed to open output file: ${err}')
		return
	} defer {
		output_file.close()
	}

	output_file.write_string(code) or {
		println('Failed to write to output file')
	}
}

fn begin(module_name string, mut source scanner.Source) !string {
	mut lowerer_context := lowerer.Context{}
	mut generator_context := generator.Context{}

	for {
		source.reader.peek(1) or {
			if source.reader.end_of_stream() {
				break
			}
			println('Unknown error: "${err}"')
			println('Stopping execution')
			return err
		}

		next_node := scanner.get_next(mut source)!
		full_c_node := parser.handle_full_node(next_node, mut source)!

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
