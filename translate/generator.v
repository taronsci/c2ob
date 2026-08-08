module generator


pub struct Node {
pub mut:
	attributes map[string]string
}

pub fn function_decl(node Node) {
	println('function_decl: ${node}')
}

pub fn compound_stmt_start() {
	println('compound_stmt begin') // BEGIN
}

pub fn compound_stmt_end() {
	println('compound_stmt end') // END
}
