module nodes

pub struct Node {
pub:
	type NodeName
pub mut:
	attributes map[string]string
	children int

	line int
	column int
	offsets string
}

pub fn (node Node) get_child_count() int {
	return node.children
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
	unary_expr
	null_stmt
}

pub struct VarDecl {
pub mut:
	lhs LHS
	value ?RHS
}

pub struct DeclNode {
pub mut:
	vars []VarDecl
}

pub struct UnaryOp {
pub:
	operator string
	position string // only matters for ++ and --
	variable RHS
	type Type
}

// operator != none  → left + right exist
// operator == none  → value exists
pub struct BinaryOp {
pub:
	operator ?string
   	left ?&BinaryOp
    right ?&BinaryOp
    value ?RHS
    type Type
}

pub struct SwitchNode {
pub:
	controlling_expr RHS
pub mut:
	cases []CaseNode
}

pub struct CaseNode {
pub:
	case RHS
pub mut:
	body CompoundNode
	break bool
}

pub struct AssignNode {
pub mut:
	lhs LHS
	rhs RHS
	operator string
}

pub type LHSBase = string | BinaryOp | MemSubs

pub struct LHS {
pub:
	base LHSBase
pub mut:
	type Type // if base is MemSubs, type will be empty
	deref_level u8
}

pub struct MemSubs {
pub mut:
	steps []Access // first is base
	type Type // duplicated for LHS, but needed for RHS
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
	type Type
}

pub fn (rhs RHS) is_string() bool {
	mut ans := false
	if rhs is SimpleRHS {
		ans = rhs.value[0] == u8(`"`) && rhs.value[rhs.value.len-1] == u8(`"`)
	}
	return ans
}

pub struct FuncNode {
pub:
	name string
	return Type
	variadic bool
pub mut:
	params []ParamNode
	body CompoundNode
}

pub struct ParamNode {
pub:
	name string
	type Type
}

pub struct EnumNode {
pub:
	name string
	type Type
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
	type Type
}

pub struct TypedefNode {
pub:
	name string
	type Type
}

pub struct Conditional {
pub:
	condition RHS
	result_true RHS
	result_false RHS
	type Type
}

pub type RHS = SimpleRHS | BinaryOp | MemSubs | Conditional | FuncCall | UnaryOp | InitArrayNode

pub struct FuncCall {
pub:
	name string
	type Type // this is return type
pub mut:
	params []CallParam
}

pub struct CallParam {
pub mut:
	argument RHS
	expected_type Type
	// conversion type that happened? Real node hidden under Unexposed expr
}

pub struct InitArrayNode {
pub mut:
	values []Initializer
	type Type
}

pub type Initializer = RHS | InitArrayNode

pub struct ReturnNode {
pub:
	value RHS
}

pub type Init = AssignNode | VarDecl
pub type Condition = BinaryOp | UnaryOp
pub type Increment = UnaryOp | AssignNode

pub struct ForNode {
pub:
	init []Init					// []AssignNode (1+ assigns in `,` binary op) or []VarDecl (more than 1 decl)
	condition Condition			// BinaryOp (can be more than 1, but gives warning)
	increment []Increment		// UnaryOp(++,--), BinaryOp(+=, *=) or can be binary op `,` with unary or binary updates
	body CompoundNode
} // should probably make condition RHS and restrict in lowering if i want.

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
	statements []FullCNode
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

pub struct FullCNode {
pub:
	c_node IRNode
	line int
	column int
}

pub struct Expr {
pub:
	expr string
}

pub enum Category {
	primitive
	struct
	enum
	union
}

pub struct Qualifiers {
pub mut:
	const bool
	volatile bool
	reserved bool
}

pub struct ArrayLayer {
pub mut:
	dimension ?u8
	dim ?SimpleRHS
}

pub struct PointerLayer {}

pub struct FunctionLayer {
pub mut:
	param_count ?u8
	variadic bool
	param_types []Type
}

pub type LayerType = ArrayLayer | PointerLayer | FunctionLayer

pub struct Layer {
pub:
	qualifiers Qualifiers
pub mut:
	layer_type LayerType
}

pub struct Type {
pub:
	qualifiers Qualifiers
	category Category
	base_name string
pub mut:
	layers []Layer
}

pub fn (type Type) strip_layer() Type {
	if type.layers.len == 0 {
		return Type {
			...type
		}
	}

	mut layers := type.layers.clone()
	layers.delete(0)

	return Type {
		...type
		layers: layers
	}
}

pub fn (type Type) strip_array_layers() Type {
	if type.layers.len == 0 {
		return Type {
			...type
		}
	}

	mut layers := type.layers.clone()

	for l in type.layers {
		if l.layer_type is ArrayLayer {
			layers.delete(0)
		}
	}

	return Type {
		...type
		layers: layers
	}
}

pub fn (type Type) is_callback() bool {
	if type.layers.len < 2 {
		return false
	}

	return type.layers[0].layer_type is nodes.PointerLayer && type.layers[1].layer_type is nodes.FunctionLayer
}

pub fn (type Type) is_pointer() bool {
	if type.layers.len < 1 {
		return false
	}

	return type.layers[0].layer_type is nodes.PointerLayer
}

pub fn (type Type) is_array() bool {
	if type.layers.len < 1 {
		return false
	}

	return type.layers[0].layer_type is nodes.ArrayLayer
}

pub fn (type Type) is_void_pointer() bool {
	return type.layers.len == 1 && type.is_pointer() && type.base_name == 'void'
}

pub fn (type Type) is_char_pointer() bool {
	return type.layers.len == 1 && type.category == Category.primitive && type.is_pointer() && type.base_name == 'char'
}

pub fn (type Type) is_int() bool {
	return type.layers.len == 0 && type.category == Category.primitive && type.base_name == 'int'
}

pub fn (type Type) is_int_pointer() bool {
	return type.layers.len == 1 && type.category == Category.primitive && type.is_pointer() && type.base_name == 'int'
}

pub fn (type Type) is_char() bool {
	return type.layers.len == 0 && type.category == Category.primitive && type.base_name == 'char'
}

pub fn (type Type) is_double() bool {
	return type.layers.len == 0 && type.category == Category.primitive && type.base_name == 'double'
}

pub fn (type Type) is_struct_pointer() bool {
	return type.category == Category.struct && type.is_pointer()
}

pub fn (type Type) is_primitive_pointer() bool {
	return type.category == Category.primitive && type.is_pointer()
}

pub fn (type Type) is_integer() bool {
	return type.layers.len == 0 && type.category == Category.primitive && type.base_name in ['int', 'char', 'short', 'long']
}
