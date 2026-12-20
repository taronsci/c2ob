module generator

import oberon_nodes
import log
import strings

pub struct Context {
pub mut:
	generated_code []Code
	globals Code
	index_of_main int = -1
}

struct Code {
pub mut:
	var_section []string
	type_section []string
	const_section []string
	body string
	is_main bool
}

pub fn generate_code_buffer(module_name string, context Context) string {
	mut builder := strings.new_builder(256)

	// start of module
	builder.write_string('MODULE ${module_name};\n')

	// global VAR, TYPE, CONST
	mut line := generate_pre_section(context.globals)
	builder.write_string(line)

	// VAR, TYPE, CONST of main method
	if context.index_of_main >= 0 {
		line = generate_pre_section(context.generated_code[context.index_of_main])
		line = '${line}\n'
		builder.write_string(line)
	}

	// non main method code
	for i, code in context.generated_code {
		if i != context.index_of_main {
			if code.body.len > 0 {
				builder.write_string('${code.body}\n\n')
			} else {
				println('not sure if this can happen')
			}
		}
	}

	// main method code
	if context.index_of_main >= 0 {
		builder.write_string('${context.generated_code[context.index_of_main].body}\n')
	}

	// end of module
	builder.write_string('END ${module_name}.\n')

	return builder.str()
}

pub fn generate_code(full_node oberon_nodes.FullOberonNode, mut context Context) {
	mut code := Code{}

	_ := generate(full_node, mut code)

	if code.body.len == 0 {
		context.globals.var_section << code.var_section
		context.globals.type_section << code.type_section
		context.globals.const_section << code.const_section
	} else {
		context.generated_code << code
		if code.is_main {
			context.index_of_main = context.generated_code.len - 1
		}
	}
}

fn generate(full_node oberon_nodes.FullOberonNode, mut code Code) string {
	mut line := ''
	node := full_node.oberon_node
	match node {
		oberon_nodes.Assignment {
			line = generate_assignment(node)
		}
		oberon_nodes.ProcedureDeclaration {
			if node.name.name == 'main' {
				code.is_main = true
			}
			line = generate_procedure(node, mut code)
			code.body = line
		}
		oberon_nodes.ConstDecl {
			line = generate_const_section(node)
			code.const_section << line
		}
		oberon_nodes.VariableDecl {
			line = generate_var_section(node)
			code.var_section << line
		}
		oberon_nodes.New {
			line = generate_new(node)
		}
		oberon_nodes.TypeDecl {
			line = generate_type_section(node)
			code.type_section << line
		}
		oberon_nodes.IfStatement {
			line = generate_if_statement(node, mut code)
		}
		oberon_nodes.FunctionCall {
			line = '${generate_function_call(node)};\n'
		}
		oberon_nodes.CaseStatement {
			line = generate_case_statement(node, mut code)
		}
		oberon_nodes.LoopStatement {
			line = generate_loop_statement(node, mut code)
		}
		oberon_nodes.ForStatement {
			line = generate_for_statement(node, mut code)
		}
		oberon_nodes.WhileRepeatStatement {
			line = generate_while_repeat_statement(node, mut code)
		}
		oberon_nodes.ExitStatement {
			line = 'EXIT\n'
		}
		oberon_nodes.ReturnStatement {
			if !code.is_main {
				line = 'RETURN ${generate_expression(node.expression)};\n'
			}
		}
		oberon_nodes.CommentedFunction {
			line = generate_procedure(node.contents, mut code)
			line = '(*\n${line}*)\n'

			if comment := full_node.comment {
				line = '(* ${comment} *) ${line}'
			}
			code.body = line
			return line
		}
		oberon_nodes.Comment {
			for content in node.contents {
				c := generate(content, mut code)
				line = '${line}${c}'
			}

			line = '(*\n${line}*)\n'
			code.body = line
		}
		else {
			println('generator: unknown type ${node}')
		}
	}
	if comment := full_node.comment {
		line = '${line[..line.len-1]} (* ${comment} *)\n'
	}

	return line
}

fn generate_new(node oberon_nodes.New) string {
	mut code := 'NEW(${generate_designator(node.designator)}'
	if !(node.size is oberon_nodes.SimpleExpression && node.size.value == '0') {
		code = '${code}, ${generate_expression(node.size)}'
	}
	code = '${code});\n'
	return code
}

fn generate_while_repeat_statement(node oberon_nodes.WhileRepeatStatement, mut code Code) string {
	mut line := generate_expression(node.condition)

	body := '\t${generate_compound(node.body, mut code)}'

	if node.repeat {
		line = 'REPEAT\n${body}UNTIL ${line};\n\n'
	} else {
		line = 'WHILE ${line} DO\n${body}END;\n\n'
	}

	return line
}

fn generate_formal_parameter(node oberon_nodes.FormalParameter) string {
	mut code := ''
	if node.var {
		code = 'VAR '
	}
	code = '${code}${node.name} : ${generate_type(node.type)}'
	return code
}

fn generate_compound(node oberon_nodes.CompoundStatement, mut code Code) string {
	mut line := ''
	for stmt in node.statements {
		match stmt.oberon_node {
			oberon_nodes.TypeDecl, oberon_nodes.VariableDecl, oberon_nodes.ConstDecl {
				generate(stmt, mut code)
			}
			else {
				line = '${line}\t${generate(stmt, mut code)}'
			}
		}
	}
	return line
}

fn generate_procedure(node oberon_nodes.ProcedureDeclaration, mut code Code) string {
	mut line := 'BEGIN\n${generate_compound(node.body, mut code)}'

	if !code.is_main {
		mut params := '('
		for param in node.formal_params {
			if params != '(' {
				params = '${params}; '
			}
			params = '${params}${generate_formal_parameter(param)}'
		}
		params = '${params})'

		proc_name := generate_ident_def(node.name)

		mut signature := 'PROCEDURE ${proc_name}${params}'
		if ret := node.return {
			signature = '${signature} : ${generate_qualident(ret)}'
		}
		signature = '${signature};\n${generate_pre_section(code)}'

		line = '${signature}${line}END ${proc_name};'
	}

	return line
}

pub fn generate_pre_section(code Code) string {
	mut line := ''
	if code.type_section.len > 0 {
		line = '${line}TYPE\n\t${code.type_section.join('\n\t')}\n'
	}
	if code.const_section.len > 0 {
		line = '${line}CONST\n\t${code.const_section.join('\n\t')}\n'
	}
	if code.var_section.len > 0 {
		line = '${line}VAR\n\t${code.var_section.join('\n\t')}\n'
	}
	return line
}

fn generate_for_statement(node oberon_nodes.ForStatement, mut code Code) string {
	mut step := ''
	if node.step.value != '1' {
		step = ' BY ${node.step.value}'
		if node.step.cast != oberon_nodes.CastType.none {
			step = '${step} with cast ${node.step.cast}'
		}
	}

	mut init := generate_assignment(node.beg)
	mut line := 'FOR ${init[..init.len-2]} TO ${generate_expression(node.end)}${step} DO\n'
	line = '${line}\t${generate_compound(node.body, mut code)}END;\n'

	return line
}


fn generate_loop_statement(node oberon_nodes.LoopStatement, mut code Code) string {
	line := 'LOOP\n\t${generate_compound(node.body, mut code)}END;\n'
	return line
}

fn generate_case_statement(node oberon_nodes.CaseStatement, mut code Code) string {
	mut line := 'CASE ${generate_expression(node.controlling_expr)} OF\n'

	for case in node.cases {
		if !line.ends_with('OF\n') {
			line = '${line}|'
		}
		line = '${line}\t${generate_expression(case.case)}:\n'
		line = '${line}\t${generate_compound(case.body, mut code)}'
	}

	line = '${line}ELSE\n${generate_compound(node.else, mut code)}END;\n'

	return line
}

fn generate_function_call(node oberon_nodes.FunctionCall) string {
	mut line := '${generate_qualident(node.name)}'
	if node.cast != oberon_nodes.CastType.none {
		line = '${line} with cast ${node.cast}'
	}

	line = '${line}('

	for param in node.params {
		if !line.ends_with('(') {
			line = '${line}, '
		}
		mut arg := generate_expression(param.argument)
		if param.cast != oberon_nodes.CastType.none {
			arg = '${arg} with cast ${param.cast}'
		}
		line = '${line}${arg}'
	}

	line = '${line})'

	return line
}

fn generate_if_statement(if_stmt oberon_nodes.IfStatement, mut code Code) string {
	mut line := 'IF'
	for branch in if_stmt.branches {
		if line.len > 3 {
			line = '${line}ELSIF'
		}
		line = '${line} ${generate_expression(branch.condition)} THEN\n'
		for statement in branch.body.statements {
			line = '${line}\t${generate(statement, mut code)}'
		}
	}

	if else_body := if_stmt.else_body {
		line = '${line}ELSE\n'
		for statement in else_body.statements {
			line = '${line}\t${generate(statement, mut code)}'
		}
	}
	line = '${line}END;\n'

	return line
}

fn generate_assignment(node oberon_nodes.Assignment) string {
	return "${generate_designator(node.designator)} := ${generate_expression(node.expression)};\n"
}

fn generate_designator(node oberon_nodes.Designator) string {
	mut desig := ''
	if node.base is oberon_nodes.MemberSubscript {
		desig = generate_memsubs(node.base)
	} else {
		desig = node.symbol_name
	}

	if node.deref_level == 1 {
		desig = '${desig}^'
	} else if node.deref_level > 1 {
		log.warn('unknown: dereferenced lhs not supported in generator yet')
	}
	return desig
}

fn generate_memsubs(node oberon_nodes.MemberSubscript) string {
	mut str := ''
	for step in node.steps {
		str = '${str}${generate_access(step)}'
	}
	if node.cast != oberon_nodes.CastType.none {
		str = '${str} (* with cast ${node.cast} *)'
	}
	return str
}

fn generate_access(node oberon_nodes.MemSubsAccess) string {
	mut str := ''
	match node.kind {
		.member {
			temp := node.expr as string
			str = '.${temp}'
		}
		.base {
			expr := node.expr as oberon_nodes.Expression
			str = generate_expression(expr)
		}
		.subscript {
			expr := node.expr as oberon_nodes.Expression
			str = '[${generate_expression(expr)}]'
		}
	}
	return str
}

fn generate_expression(node oberon_nodes.Expression) string {
	mut str := ''
	match node {
		oberon_nodes.SimpleExpression {
			str = node.value
		}
		oberon_nodes.UnaryExpression {
			str = generate_expression(node.expression)
			if node.expression is oberon_nodes.BinaryExpression {
				str = '(${str})'
			}
			match node.type {
				.arithmetic_negation {
					str = '-${str}'
				}
				.logical_not { // errors here. Maybe better to do this in lowerer
					if node.cast == oberon_nodes.CastType.none {
						str = '~${str}'
					} else if node.cast == oberon_nodes.CastType.numeric_to_boolean {
						str = '${str} = 0'
					} else if node.cast == oberon_nodes.CastType.pointer_to_boolean {
						str = '${str} = NIL'
					}

					return str
				}
			}
		}
		oberon_nodes.BinaryExpression {
			str = generate_binary_expression(node, 0)
		}
		oberon_nodes.MemberSubscript {
			str = generate_memsubs(node)
		}
		oberon_nodes.FunctionCall {
			str = generate_function_call(node)
		}
	}

	if node.cast == oberon_nodes.CastType.none { // errors here. Maybe better to do this in lowerer

	} else if node.cast == oberon_nodes.CastType.numeric_to_boolean {
		if node is oberon_nodes.BinaryExpression {
			str = '(${str})'
		}
		str = '${str} # 0'
	} else if node.cast == oberon_nodes.CastType.pointer_to_boolean {
		str = '${str} # NIL'
	} else {
		str = '${str} (* AAA with cast ${node.cast} *)'
	}

	return str
}

fn precedence(op string) int {
    match op {
    	'+', '-' {
    		return 1
    	}
        '*', '/', 'DIV', '%' {
        	return 2
        }
        // '<<', '>>' {
        //     return 3
        // }
        '<', '>', '<=', '>=' {
            return 4
        }
        '=', '#' {
            return 5
        }
        // '&' { // bitwise
        //     return 6
        // }
        // '^' {
        // 	return 7
        // }
        // '|' {
        //     return 8
        // }
        '&' {
            return 9
        }
        'OR' {
            return 10
        }
        // '=' , '+=', '-=', '*=', '/=', '%=', '&=', '|=', '^=', '<<=', '>>=' {
        //         return 11
        // }
        // '?:' {
        //     return 12
        // }
        else {
        	return 0
        }
    }
}

fn generate_binary_expression(node oberon_nodes.BinaryExpression, parent_prec int) string {
	if op := node.operator {
		l := node.left or {panic('error in bin expr')}
		r := node.right or {panic('error in bin expr')}

		prec := precedence(op)

		left := generate_binary_expression(l, prec)
        right := generate_binary_expression(r, prec + 1)

        mut expr := '${left} ${op} ${right}'

        if prec < parent_prec {
            expr = '(${expr})'
        }

        return expr
	}

	val := node.value or {panic('error in bin expr')}
	mut leaf := generate_expression(val)
	if val is oberon_nodes.BinaryExpression {
		leaf = '(${leaf})'
	}
	return leaf
}

fn generate_const_section(decl oberon_nodes.ConstDecl) string {
	return '${generate_ident_def(decl.identdef)} = ${generate_expression(decl.const_expr)};'
}

fn generate_var_section(var oberon_nodes.VariableDecl) string {
	return '${generate_ident_def(var.identdef)}: ${generate_type(var.type)};'
}

fn generate_type_section(decl oberon_nodes.TypeDecl) string {
	return '${generate_ident_def(decl.identdef)} = ${generate_type(decl.type)};'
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
	mut code := 'OF ${generate_type(array.type)}'

	size := '${array.length.join(', ')}'
	if size.len > 0 {
		code = '${size} ${code}'
	} else {
		code = '${code}'
	}

	return 'ARRAY ${code}'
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
