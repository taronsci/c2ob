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

// same as RHS
pub type Expression = SimpleExpression | BinaryExpression | FunctionCall
