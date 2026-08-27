module generator

import nodes


pub fn function_decl(node nodes.FuncNode) {
	mut str := '('
	for param in node.params {
		str = '${str}${param.name} : ${param.type}; '
	}
	if node.params.len != 0 {
		str = '${str[..str.len - 2]}'
	}
	str = '${str})'

	println('PROCEDURE ${node.name} ${str} : ${node.return}')
}

pub fn func_call(node nodes.FuncCall) {
	println('calling function ${node}')
}

pub fn var_decl(node nodes.VarDecl) {
	println('VAR DECL: ${node}')
}

pub fn compound_stmt_start() {
	println('BEGIN')
}

pub fn compound_stmt_end(suffix string) {
	println('END${suffix}')
}

pub fn for_stmt(node nodes.ForNode) {
	// println('FOR ${init_var.lhs.base} := ${init_val} TO ... BY ... DO')
	println('FOR ${node}')
	// if vars.len != 0 && vars[0].lhs.base != unary_op.variable {
	// 	println('maybe not a good oberon for')
	// }
	// if vars.len == 0 {
	// 	println('no init vars given to for generator')
	// } else {
	//  	generator.for_stmt(vars, unary_op)
	// }
}

//probably don't need this by itself
pub fn expr(node nodes.BinaryOp) {
	println('generating expression. To be read from:\n ${node}')
}

pub fn assign(node nodes.AssignNode) {
	println('assign op: ${node}')
}

pub fn unary(node nodes.UnaryOp) {
	println('unary op: ${node}')
}

pub fn enm(node nodes.EnumNode) {
	println('enum ${node}')
}

pub fn strct(node nodes.StructNode) {
	println('struct ${node}')
}

pub fn typedef(node nodes.TypedefNode) {
	println('typedef ${node}')
}

pub fn while(node nodes.BinaryOp) {
	println('WHILE ${node.expr} DO')
}

pub fn repeat() {
	println('REPEAT')
}

pub fn until(node nodes.BinaryOp) {
	println('UNTIL ~(${node.expr});')
}

pub fn return(node nodes.ReturnNode) {
	println('RETURN ${node}')
}

pub fn if_stmt(node nodes.IfNode) {
	println('IF ... ${node}')
}
