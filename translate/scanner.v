module scanner

import io
import regex
import nodes
import datatypes
import os

const mp := {
	'default' : nodes.NodeName.default
	'FunctionDecl': nodes.NodeName.function_decl
	'CompoundStmt': nodes.NodeName.compound_stmt
	'DeclStmt': nodes.NodeName.decl_stmt
	'VarDecl': nodes.NodeName.var_decl
	'IntegerLiteral': nodes.NodeName.integer_literal
	'BinaryOperator': nodes.NodeName.binary_operator
	'UnexposedExpr': nodes.NodeName.unexposed_expr
	'DeclRefExpr': nodes.NodeName.decl_ref_expr
	'ReturnStmt': nodes.NodeName.return_stmt
	'StructDecl': nodes.NodeName.struct_decl

	'FloatingLiteral': nodes.NodeName.floating_literal
	'CharacterLiteral': nodes.NodeName.character_literal
	'StringLiteral': nodes.NodeName.string_literal

	'UnaryOperator': nodes.NodeName.unary_operator
	'ParenExpr': nodes.NodeName.paren_expr
	'CStyleCastExpr': nodes.NodeName.c_style_cast_expr
	'ForStmt': nodes.NodeName.for_stmt

	'IfStmt': nodes.NodeName.if_stmt
	'SwitchStmt': nodes.NodeName.switch_stmt
	'CaseStmt': nodes.NodeName.case_stmt
	'BreakStmt': nodes.NodeName.break_stmt
	'DefaultStmt' : nodes.NodeName.default_stmt
	'CompoundAssignOperator': nodes.NodeName.compound_assign_operator

	'EnumDecl': nodes.NodeName.enum_decl
	'EnumConstantDecl': nodes.NodeName.enum_constant_decl

	'ParmDecl': nodes.NodeName.parm_decl

	'FieldDecl': nodes.NodeName.field_decl
	'TypeRef': nodes.NodeName.type_ref
	'TypedefDecl' : nodes.NodeName.typedef_decl

	'WhileStmt' : nodes.NodeName.while_stmt
	'DoStmt' : nodes.NodeName.do_stmt

	'CallExpr' : nodes.NodeName.call_expr
	'InitListExpr' : nodes.NodeName.init_list_expr
	'ConditionalOperator' : nodes.NodeName.conditional_operator
	'ArraySubscriptExpr' : nodes.NodeName.array_subscript_expr
	'MemberRefExpr' : nodes.NodeName.member_ref_expr

	'ContinueStmt' : nodes.NodeName.continue_stmt
}

pub fn nested_stmt(child_count int, mut compound_stmt_stack datatypes.Stack[int]) !bool {
	if !compound_stmt_stack.is_empty() {
		mut top := compound_stmt_stack.pop()!
		top -= 1
		compound_stmt_stack.push(top)
	}

	compound_stmt_stack.push(child_count)

	for !compound_stmt_stack.is_empty() && compound_stmt_stack.peek()! == 0 {
		compound_stmt_stack.pop()!
	}

	return !compound_stmt_stack.is_empty()
}

pub fn skip_node(node nodes.Node, mut reader io.BufferedReader) ! {
	mut count := node.get_child_count()
	mut stack := datatypes.Stack[int]{}

	for nested_stmt(count, mut stack)! {
		print('skipping... ')
		next_node := get_next(mut reader)!
		count = next_node.get_child_count()
	}
}

pub fn get_next(mut reader io.BufferedReader) !nodes.Node {
	line := reader.read_line()!
	next_node := get_node_info(line)
	return next_node
}

fn get_node_info(line string) nodes.Node {
	txt := line.trim(' ') // remove later
	// println('translating line: ${txt}')

  	query := r'^([A-Za-z]+)((?:\s+[A-Za-z_]+=`[^`]*`)*\s+)$'
   	mut re := regex.regex_opt(query) or { panic(err) }

    re.match_string(txt)

    node_num := mp[re.get_group_by_id(txt, 0)]

 	mut node := nodes.Node{
  		type: node_num
  	}
   	get_attr(mut node, re.get_group_by_id(txt, 1))

	return node
}

fn get_attr(mut node nodes.Node, txt string) {
  	query := r'([A-Za-z_]+)=`([^`]*)`'

   	mut re := regex.regex_opt(query) or { panic(err) }
    matches := re.find_all_str(txt)
    for m in matches {
    	mut pair_re := regex.regex_opt(query) or { panic(err) }

    	pair_re.match_string(m)

     	key := pair_re.get_group_by_id(m, 0)
      	value := pair_re.get_group_by_id(m, 1)

       	node.attributes[key] = value
    }
}

pub fn read_from_file(node nodes.Node, file_name string, mut reader io.BufferedReader) !nodes.Expr {
	txt := node.attributes['offsets']
	println('reading from file: ${txt}')

	skip_node(node, mut reader)!

	println('expression end reached')

	query := r'^(\d+)-(\d+)$'
	mut re := regex.regex_opt(query) or { panic(err) }
	re.match_string(txt)

	start_offset := re.get_group_by_id(txt, 0).int()
	end_offset := re.get_group_by_id(txt, 1).int()

	expr := read_expr(file_name, start_offset, end_offset)!

	mut ans := nodes.Expr {
		expr: expr
	}

	return ans
}

fn read_expr(file_name string, start_offset int, end_offset int) !string {
	// file_name := '../examples/c_input/decl.c'

	mut file := os.open(file_name) or {
		eprintln('Failed to open file "${file_name}": ${err}')
		return error('unable to open file')
	}
	defer {
		file.close()
	}

	file.seek(start_offset, .start)!

	length := end_offset - start_offset
	mut buf := []u8{len: length}

	file.read(mut buf)!
	println('read expr: ${buf.bytestr()}')
	return buf.bytestr()
}
