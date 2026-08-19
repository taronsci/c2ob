module nodes

pub struct Node {
pub:
	type NodeName
pub mut:
	attributes map[string]string
}

pub fn (node Node) get_child_count() int {
	return node.attributes['children'].int()
}

// if i print param count in ast, I wont need this
pub fn (node Node) get_func_arg_count() !int {
	if node.type != NodeName.function_decl {
		return error('node is not a function decl')
	}

	args := node.attributes['args']
	mut count := 0
	for ch in args.bytes() {
		if ch == `,` {
			count++
		}
	}
	return count + 1
}

pub enum NodeName {
	default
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
	enum_constant_decl

	field_decl
	type_ref
	typedef_decl

	while_stmt
	do_stmt

	parm_decl
	// 2 + children under VarDecl
	// call_expr
	init_list_expr
	// conditional_operator
	array_subscript_expr
	member_ref_expr
}

pub struct VarDecl {
pub:
	lhs LHS
pub mut:
	value ?string
	literal_type ?string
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
	lhs LHS
	rhs string
	op string
}

pub enum AccessKind {
	member
	subscript
	dereference
}

pub struct LHS {
pub:
	base string
	type string // eg. int
	// lhs_kind NodeName
pub mut:
	kind []Access
}

pub struct Access {
pub:
	kind AccessKind
	value string
}

pub struct RHS { //temporary
pub mut:
	value string
	type NodeName
}

pub struct FuncNode {
pub:
	name string
	return string
pub mut:
	params []ParamNode
}

pub struct ParamNode {
pub:
	name string
	type string
}

pub struct EnumNode {
pub:
	name string
	type string
	consts []EnumConstNode
}

pub struct EnumConstNode {
pub:
	name string
pub mut:
	value ?string
	// type ?NodeName
}

pub struct StructNode {
pub:
	name string
pub mut:
	fields []StructField
}

pub struct StructField {
pub:
	name string
	type string
}

pub struct TypedefNode {
pub:
	name string
	type string
}
