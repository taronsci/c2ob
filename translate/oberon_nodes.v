module oberon_nodes

pub enum BasicType {
	boolean
	char
	shortint
	integer
	longint
	real
	longreal
	set
}

pub fn (t BasicType) write() string {
	return t.str().to_upper()
}

pub struct ArrayType {
	length []string
	type Type
}

pub struct RecordType {
	fields []VarDecl
}

pub struct PointerType {
	type Type
}

pub struct ProcedureType {
	params []VarDecl
	return_type Type
}

// qualident = [ident "."] ident.
pub struct Qualident {
pub:
	module_name ?string
	name string // Don't know about this
}

pub enum Scope {
	private
	readonly // -
	readwrite // *
}

// identdef = ident ["*"].
pub struct IdentDef {
pub mut:
	name string
	scope Scope = Scope.private
}

// ConstantDeclaration = identdef "=" ConstExpr
pub struct ConstDecl {
	identdef IdentDef
	const_expr string // should probably be changed later
}

// this is for TYPE section
pub struct TypeDecl {
	identdef IdentDef
	type Type
}

pub type Type = Qualident | BasicType | ArrayType | RecordType | PointerType | ProcedureType

// should i use C-types or translated oberon types
pub enum CastType {
	none
	char_to_int
	int_to_char
}

// nodes.LHS becomes this for DeclStmt
// this is for VAR section
pub struct VarDecl {
pub mut:
	identdef IdentDef
	type Type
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
}

// corresponds to nodes.FuncCall
pub struct FunctionCall {
pub:
	name string
	cast CastType
pub mut:
	params []CallParameter
}

// if cast type is included in Expression then above i can have just list of Expression instead of CallParameter
pub struct CallParameter {
pub mut:
	argument Expression
	// cast CastType
}

// corresponds to nodes.LHSBase. string is qualident
pub type DesignatorBase = Qualident | MemSubs // no Binary Op, was for pointer arithmetic

// corresponds to nodes.LHS
pub struct Designator {
pub:
	base DesignatorBase
	symbol_name string // this is needed for qualident. not sure if this is needed for MemSubs, need to check C code
pub mut:
	deref_level u8 // need to think about pointer stuff, but I probably don't need this
}

// from here
pub struct MemSubs {
pub mut:
	steps []Access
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
pub type Expression = SimpleExpression | BinaryExpression | FunctionCall
