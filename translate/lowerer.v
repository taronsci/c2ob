module lowerer

import nodes

// takes c_node, outputs Oberon node
pub fn lower(c_node nodes.IRNode) {
	println('lowering')

	if c_node is nodes.FuncNode {
		println('lowering func node')
	}
}
