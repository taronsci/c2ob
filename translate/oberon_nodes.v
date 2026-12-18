module oberon_nodes

pub enum BasicType {
	boolean // 1
	char // 1
	shortint // 1
	integer // 2
	longint // 4
	hugeint // 8
	real // 4
	longreal // 8
	set // 4
}

pub fn (t BasicType) write() string {
	return t.str().to_upper()
}

pub struct ArrayType {
pub:
	length []string
	type Type
}

pub struct RecordType {
pub:
	fields []VariableDecl
}

pub struct PointerType {
pub:
	type Type
}

pub struct ProcedureType {
pub mut:
	params []VariableDecl
	return_type ?Type
}

// qualident = [ident "."] ident.
pub struct Qualident { //make this string later
pub:
	module_name ?string
	name string // Don't know about this
}

pub enum Scope {
	private
	readonly // -
	readwrite // public *
}

// identdef = ident ["*"].
pub struct IdentDef {
pub mut:
	name string
	scope Scope = Scope.private
}

// ConstantDeclaration = identdef "=" ConstExpr
pub struct ConstDecl {
pub:
	identdef IdentDef
pub mut:
	const_expr Expression // maybe
}

// this is for TYPE section
pub struct TypeDecl {
pub:
	identdef IdentDef
	type Type
}

pub type Type = Qualident | BasicType | ArrayType | RecordType | PointerType | ProcedureType

// should i use C-types or translated oberon types
pub enum CastType {
	none
	// char_to_int // this means shortint to longint
	int_to_char // this means longint to shortint
	to_void_ptr
	double_to_int

	numeric_to_boolean
	pointer_to_boolean
}

// nodes.LHS becomes this for DeclStmt
// this is for VAR section
pub struct VariableDecl {
pub mut:
	identdef IdentDef
	type Type // if type is defined in TYPE section then the return can be qualident
}

// corresponds to nodes.SimpleRHS
pub struct SimpleExpression {
pub mut:
	value string // for now
	cast CastType
}

// corresponds to nodes.BinaryOp
pub struct BinaryExpression {
pub mut:
	operator ?string
   	left ?&BinaryExpression
    right ?&BinaryExpression
    value ?Expression
    type Type
   	cast CastType // idk
}

// corresponds to nodes.FuncCall
pub struct FunctionCall {
pub:
	name Qualident
	cast CastType = CastType.none
pub mut:
	params []CallParameter
}

// if cast type is included in Expression then above i can have just list of Expression instead of CallParameter
pub struct CallParameter {
pub mut:
	argument Expression
	cast CastType
}

// corresponds to nodes.LHSBase. string is qualident
pub type DesignatorBase = Qualident | MemberSubscript | BinaryExpression // is binary op good here? is for pointer arithmetic

// corresponds to nodes.LHS
pub struct Designator {
pub:
	base DesignatorBase
	symbol_name string // this is needed for qualident. not sure if this is needed for MemSubs, need to check C code (probably not)
pub mut:
	deref_level u8 // need to think about pointer stuff, but I probably don't need this
}

pub enum UnaryOperator {
	arithmetic_negation // -
	logical_not // !
}

// corresponds to nodes.UnaryOp
pub struct UnaryExpression { // how to do & -> System adr...
pub:
	expression Expression
	type UnaryOperator // cast can be inferred from type? maybe in some cases
	cast CastType // idk
}

// from here
pub struct MemberSubscript {
pub mut:
	steps []MemSubsAccess
	cast CastType
}

pub type AccessExpr = Expression | string // | MemSubs // maybe memsubs is not needed here

pub struct MemSubsAccess {
pub mut:
    kind AccessKind
    expr AccessExpr
}

pub enum AccessKind {
    member
    subscript
    base
    // parenthesis // maybe not needed?

    // need to add support for this: t(CenterNode).subnode
}
// to here


// nodes.AssignNode can be Assignment or eg. i+=5(INC || i := i + 5), i*=9(i := i * 9)

// corresponds to nodes.AssignNode
pub struct Assignment {
pub:
	designator Designator // LHS
	expression Expression // RHS
}

// same as RHS
pub type Expression = SimpleExpression | BinaryExpression | FunctionCall | MemberSubscript | UnaryExpression

pub struct IfStatement {
pub mut:
	branches []IfStmtBranch
	else_body ?CompoundStatement
}

pub struct IfStmtBranch {
pub mut:
	condition Expression
	body CompoundStatement
}

pub struct CompoundStatement {
pub mut:
	statements []FullOberonNode
}

pub type OberonIRNode = CompoundStatement | VariableDecl | IfStatement | Assignment | FunctionCall | TypeDecl | BinaryExpression | ConstDecl | CaseStatement | LoopStatement | ExitStatement | ForStatement | ProcedureDeclaration | ReturnStatement | WhileRepeatStatement | New | CommentedFunction | Comment // DeclNode | UnaryOp

pub struct CommentedFunction {
pub:
	contents ProcedureDeclaration
}

pub struct Comment {
pub:
	contents []FullOberonNode // CompoundStatement
}

pub struct FullOberonNode {
pub:
	oberon_node OberonIRNode
pub mut:
	comment ?string
}

pub fn to_full_oberon_node(node OberonIRNode, comment ?string) FullOberonNode {
	mut ans := FullOberonNode {
		oberon_node: node
	}
	if cmt := comment {
		if cmt.len > 0 {
			ans.comment = cmt
		}
	}
	return ans
}

pub struct CaseStatement {
pub mut:
	controlling_expr Expression
	cases []CaseStmtCase
	else CompoundStatement
}

pub struct CaseStmtCase {
pub:
	case Expression
pub mut:
	body CompoundStatement
}

pub struct ForStatement {
pub mut:
	beg Assignment
	end Expression
	step SimpleExpression // const expression
	body CompoundStatement
}

pub struct LoopStatement {
pub mut:
	body CompoundStatement
}

pub struct WhileRepeatStatement {
pub mut:
	condition Expression
	body CompoundStatement
	repeat bool
}

pub struct ExitStatement{}

pub struct ProcedureDeclaration {
pub:
	name IdentDef
	formal_params []FormalParameter
	body CompoundStatement
pub mut:
	return ?Qualident // should be basic type, but can also be a pointer to array or record; type should be declared so ident. Is qualident in paper
}

pub struct FormalParameter {
pub:
	var bool = false
	name string
	type Type
}

pub struct ReturnStatement {
pub:
	expression Expression
}

pub struct New {
pub:
	designator Designator
	size Expression
}
