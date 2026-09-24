module generator

import nodes
import oberon_nodes

pub fn generate_const_section(consts []oberon_nodes.ConstDecl) string {
	if consts.len == 0 {
		return ''
	}

	mut out := 'CONST\n'

	for decl in consts {
		out += '\t${generate_ident_def(decl.identdef)} = ${decl.const_expr};\n'
	}

	return out
}

pub fn generate_var_section(vars []oberon_nodes.VarDecl) string {
	if vars.len == 0 {
		return ''
	}

	mut out := 'VAR\n'

	for v in vars {
		out += '\t${generate_ident_def(v.identdef)}: ${generate_type(v.type)};\n'
	}

	return out
}

pub fn generate_type_section(types []oberon_nodes.TypeDecl) string {
	if types.len == 0 {
		return ''
	}

	mut out := 'TYPE\n'

	for decl in types {
		out += '\t${generate_ident_def(decl.identdef)} = ${generate_type(decl.type)};\n'
	}

	return out
}

fn generate_ident_def(ident oberon_nodes.IdentDef) string {
	mut ans := '${ident.name}'
	match ident.scope {
		.readwrite {
			ans = '${ans}*'
		}
		.readonly {
			ans = '${ans}-'
		}
		.private{}
	}

	return ans
}

fn generate_type(typ oberon_nodes.Type) string {
	return match typ {
		oberon_nodes.BasicType {
			typ.write()
		}
		oberon_nodes.Qualident {
			generate_qualident(typ)
		}
		oberon_nodes.ArrayType {
			generate_array_type(typ)
		}
		oberon_nodes.RecordType {
			generate_record_type(typ)
		}
		oberon_nodes.PointerType {
			'POINTER TO ${generate_type(typ.type)}'
		}
		oberon_nodes.ProcedureType {
			generate_procedure_type(typ)
		}
	}
}

fn generate_qualident(qual oberon_nodes.Qualident) string {
	if module_name := qual.module_name {
		return '${module_name}.${qual.name}'
	}

	return qual.name
}

fn generate_array_type(array oberon_nodes.ArrayType) string {
	return 'ARRAY ${array.length.join(', ')} OF ${generate_type(array.type)}'
}

fn generate_record_type(record oberon_nodes.RecordType) string {
	mut out := 'RECORD\n'

	for field in record.fields {
		out += '\t${generate_ident_def(field.identdef)}: ${generate_type(field.type)};\n'
	}

	out += 'END'

	return out
}

fn generate_procedure_type(proc oberon_nodes.ProcedureType) string {
	mut out := 'PROCEDURE('

	for i, param in proc.params {
		if i > 0 {
			out += '; '
		}

		out += '${generate_ident_def(param.identdef)}: ${generate_type(param.type)}'
	}

	out += ')'

	if return_type := proc.return_type {
		out += ': ${generate_type(return_type)}'
	}

	return out
}
