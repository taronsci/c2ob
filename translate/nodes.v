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
	c_style_cast_expr
	string_literal

	unary_operator
	paren_expr
	for_stmt

	if_stmt
	switch_stmt
	default_stmt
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

	call_expr
	init_list_expr
	conditional_operator
	array_subscript_expr
	member_ref_expr
}

pub struct VarDecl {
pub:
	lhs LHS
pub mut:
	value ?RHS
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
	controlling_expr RHS //was string
pub mut:
	cases []CaseNode
}

pub struct CaseNode {
pub mut:
	case SimpleRHS
	expressions []string
	break bool
}

pub struct AssignNode {
pub mut:
	lhs LHS
	rhs RHS
	op string
}

pub struct LHS {
pub:
	base string
	type string
}

pub struct SimpleRHS {
pub mut:
	value string
	type string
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

pub struct Conditional {
pub:
	condition Cond
	result_true RHS
	result_false RHS
}

pub type Cond = BinaryOp | SimpleRHS
pub type RHS = SimpleRHS | Conditional | FuncCall | UnaryOp | InitArrayNode

pub struct FuncCall {
pub:
	name string
	return_type string
pub mut:
	params []CallParam
}

pub struct CallParam {
pub mut:
	argument RHS
	expected_type string
	// conversion type that happened? Real node hidden under Unexposed expr
}

pub struct InitArrayNode {
pub mut:
	values []Initializer
}

pub type Initializer = RHS | InitArrayNode

pub struct ReturnNode {
pub:
	value RHS
pub mut:
	expected_type string
}

pub type Init = AssignNode | VarDecl
pub type Increment = UnaryOp | AssignNode

pub struct ForNode {
pub:
	init []Init					// []AssignNode (1+ assigns in `,` binary op) or []VarDecl (more than 1 decl)
	condition BinaryOp			// BinaryOp (can be more than 1, but gives warning)
	increment []Increment		// UnaryOp(++,--), BinaryOp(+=, *=) or can be binary op `,` with unary or binary updates
}
