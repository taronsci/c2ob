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

pub fn for_stmt(vars []nodes.VarDecl, unary_op nodes.UnaryOp) {
	init_var := vars[0]
	init_val := init_var.value
	println('FOR ${init_var.lhs.base} := ${init_val} TO ... BY ... DO')
}

pub fn expr(node nodes.BinaryOp) {
	println('generating expression. To be read from:\n ${node}')
}

pub fn assign(node nodes.AssignNode) {
	println('assign op: ${node}')
}

pub fn unary(node nodes.UnaryOp) {
	println('unary op: ${node}')
}
