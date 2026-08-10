module nodes

pub struct Node {
pub mut:
	attributes map[string]string
}

pub struct VarDecl {
pub:
	name string
	type string

pub mut:
	value ?string
	literal_type ?int
}
