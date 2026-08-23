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

pub fn for_stmt(vars []nodes.VarDecl, unary_op nodes.UnaryOp) {
	init_var := vars[0]
	init_val := init_var.value
	println('FOR ${init_var.lhs.base} := ${init_val} TO ... BY ... DO')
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
