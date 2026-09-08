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

	if count == 0 {
		if args.len > 2 {
			return 1
		}
		return 0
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

	continue_stmt
}

pub struct VarDecl {
pub:
	lhs LHS
pub mut:
	value ?RHS
}

pub struct DeclNode {
pub mut:
	vars []VarDecl
}

pub struct UnaryOp {
pub:
	operation string
	position string // only matters for ++ and --
	variable RHS
}

// operator != none  → left + right exist
// operator == none  → value exists
pub struct BinaryOp {
pub:
	operator ?string
   	left ?&BinaryOp
    right ?&BinaryOp
    value ?RHS
    //type info about value?
}

pub struct SwitchNode {
pub:
	controlling_expr RHS
pub mut:
	cases []CaseNode
}

pub struct CaseNode {
pub:
	case SimpleRHS
pub mut:
	body CompoundNode
	break bool
}

pub struct AssignNode {
pub mut:
	lhs LHS
	rhs RHS
	op string
}

pub type LHSBase = string | BinaryOp | MemSubs

pub struct LHS {
pub:
	base LHSBase
	type string // if base is MemSubs, type will be empty
pub mut:
	deref_level u8
}

// pub struct Deref {
// 	base RHSSi
// 	deref_level u8
// }

pub struct MemSubs {
pub mut:
	steps []Access // first is base
}

pub type AccessExpr = RHS | string | MemSubs

/*
	match kind
		case subscript: expr is the part inside brackets,
		case member: expr is string
		case base: expr is SimpleRHS
		case parenthesis: expr is MemSubs
*/
pub struct Access {
pub mut:
    kind AccessKind
    expr AccessExpr
}

pub enum AccessKind {
    member
    subscript
    base
    parenthesis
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
	body CompoundNode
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
pub type RHS = BinaryOp | MemSubs | SimpleRHS | Conditional | FuncCall | UnaryOp | InitArrayNode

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
}

pub type Init = AssignNode | VarDecl
pub type Increment = UnaryOp | AssignNode

pub struct ForNode {
pub:
	init []Init					// []AssignNode (1+ assigns in `,` binary op) or []VarDecl (more than 1 decl)
	condition BinaryOp			// BinaryOp (can be more than 1, but gives warning)
	increment []Increment		// UnaryOp(++,--), BinaryOp(+=, *=) or can be binary op `,` with unary or binary updates
	body CompoundNode
}

pub struct IfNode {
pub mut:
	branches []IfBranch
	else_body ?CompoundNode
}

pub struct IfBranch {
pub mut:
	condition RHS
	body CompoundNode
}

pub struct CompoundNode {
pub mut:
	statements []IRNode
}

pub struct WhileNode {
pub:
	condition RHS
	body CompoundNode
	do_while bool
}

pub struct BreakNode{}
pub struct ContinueNode{}

pub type IRNode = CompoundNode | DeclNode | ForNode | IfNode | WhileNode | SwitchNode | UnaryOp | AssignNode | FuncCall | FuncNode | EnumNode | StructNode | TypedefNode | BinaryOp | ReturnNode | BreakNode | ContinueNode | VarDecl | Expr

pub struct Expr {
pub:
	expr string
}
