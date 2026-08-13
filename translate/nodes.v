module nodes

pub struct Node {
pub mut:
	attributes map[string]string
}

pub enum NodeName {
	function_decl
	compound_stmt
	decl_stmt
	var_decl
	integer_literal
	binary_operator
	unexposed_expr
	decl_ref_expr
	return_stmt
	struct_decl

	floating_literal
	character_literal
	cxx_bool_literal_expr
	string_literal

	unary_operator
	paren_expr
	implicit_cast_expr
	for_stmt

	if_stmt
	switch_stmt
	// 2 + children under VarDecl
	// call_expr
	// init_list_expr
	// conditional_operator
	// array_subscript_expr
	// member_expr
}

pub struct VarDecl {
pub:
	name string
	type string

pub mut:
	value ?string
	literal_type ?NodeName
}

pub struct UnaryOp {
pub:
	variable string
	operation string
	position string
}

pub struct BinaryOp {
pub:
	start_offset int
	end_offset int
pub mut:
	expr string
}
