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
	fields []VarDecl
}

pub struct PointerType {
pub:
	type Type
}

pub struct ProcedureType {
pub mut:
	params []VarDecl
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
	char_to_int // this means shortint to longint
	int_to_char // this means longint to shortint
	to_void_ptr
	double_to_int
}

// nodes.LHS becomes this for DeclStmt
// this is for VAR section
pub struct VarDecl {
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
pub type DesignatorBase = Qualident | MemSubs | BinaryExpression // is binary op good here? is for pointer arithmetic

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
	// cast?
}

// from here
pub struct MemSubs {
pub mut:
	steps []Access
	cast CastType
}

pub type AccessExpr = Expression | string // | MemSubs // maybe memsubs is not needed here

pub struct Access {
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
pub type Expression = SimpleExpression | BinaryExpression | FunctionCall | MemSubs | UnaryExpression

pub struct IfStatement {
pub mut:
	branches []IfBranch
	else_body ?CompoundNode
}

pub struct IfBranch {
pub mut:
	condition Expression
	body CompoundNode
}

pub struct CompoundNode {
pub mut:
	statements []OberonIRNode
}

pub type OberonIRNode = CompoundNode | VarDecl | IfStatement | Assignment | FunctionCall | TypeDecl /* structNode */ | BinaryExpression | ConstDecl | CaseStatement | LoopStatement | ExitStatement | ForStatement | ProcedureDeclaration | ReturnStatement //| DeclNode | WhileNode | UnaryOp

pub struct CaseStatement {
pub mut:
	controlling_expr Expression
	cases []CaseNode
	else CompoundNode
}

pub struct CaseNode {
pub:
	case Expression
pub mut:
	body CompoundNode
}

pub struct ForStatement {
pub mut:
	beg Assignment
	end Expression
	step SimpleExpression // const expression
	body CompoundNode
}

pub struct LoopStatement {
pub mut:
	body CompoundNode
}

pub struct WhileRepeatStatement {
pub mut:
	condition Expression
	body CompoundNode
	while bool
}

pub struct ExitStatement{}

pub struct ProcedureDeclaration {
pub:
	name IdentDef
	formal_params []FormalParameter
	body CompoundNode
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
