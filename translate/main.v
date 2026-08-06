module main

import os
import io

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
	// for {
		line := reader.read_line() or {
			println('end of file')
			// break
			return
		}
		node(line)
	// }

}

// node = node_type, {attribute}, child_count;
fn node(line string) {
	println('translating line: ${line}')
	words := line.split(" ")

	node_type(words[0])

	for i := 1; i < words.len - 2; i++ {
		attribute(words[i])
	}

	child_count(words[words.len - 1])
}

// attribute = identifier "=" value ;
fn attribute(attribute string) {

}

// value = identifier
//       | integer
//       | string
//       | list ;

// list = "[" {value} "]" ;

// integer = digit, {digit} ;

// node_type = identifier ;
fn node_type(type string) {

}

// child_count = "children=" integer ;
fn child_count(count string) {

}
