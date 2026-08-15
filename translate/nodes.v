module nodes

pub struct Node {
pub:
	type NodeName
pub mut:
	attributes map[string]string
}

pub fn (node Node) get_children() int {
	return node.attributes['children'].int()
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
	case_stmt
	break_stmt
	compound_assign_operator

	enum_decl
	// 2 + children under VarDecl
	// call_expr
	// init_list_expr
	// conditional_operator
	// array_subscript_expr
	// member_expr
}

pub struct VarDecl {
pub:
	lhs LHS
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

pub struct SwitchNode {
pub:
	controlling_expr string
pub mut:
	cases []CaseNode
}

pub struct CaseNode {
pub mut:
	case string
	// expressions
	break bool
}

pub struct AssignNode {
pub mut:
	lhs LHS // maybe should be some specific type
	rhs string
	op string
}

enum AccessKind {
	member
	subscript
	dereference
}

pub struct LHS {
pub:
	base string
	type string // eg. int
	lhs_kind NodeName
pub mut:
	kind []Access
}

pub struct Access {
	kind AccessKind
	value string
}

pub struct RHS { //temporary
pub mut:
	value string
	type NodeName
}
