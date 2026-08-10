module generator

import nodes

pub fn function_decl(node nodes.Node) {
	println('function_decl: ${node}')
}

pub fn var_decl(node nodes.VarDecl) {
	println('VAR DECL: ${node}')
}

pub fn compound_stmt_start() {
	println('BEGIN') // BEGIN
}

pub fn compound_stmt_end() {
	println('END') // END
}
