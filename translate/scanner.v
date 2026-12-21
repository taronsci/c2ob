module scanner

import io
import regex
import nodes
import datatypes
import os
import log

const mp = {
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
	'UnaryExpr' : nodes.NodeName.unary_expr
	'NullStmt' : nodes.NodeName.null_stmt
}

pub struct Source {
pub:
	file_path string
pub mut:
	reader io.BufferedReader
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

pub fn skip_node(node nodes.Node, mut source Source) ! {
	mut count := node.get_child_count()
	mut stack := datatypes.Stack[int]{}

	log.info('${node.line}:${node.column} skipping...')
	log.debug('skiped node = ${node}')

	for nested_stmt(count, mut stack)! {
		next_node := get_next(mut source)!
		log.info('${next_node.line}:${next_node.column} skipping...')
		log.debug('skiped node = ${next_node}')
		count = next_node.get_child_count()
	}
}

pub fn get_next(mut source Source) !nodes.Node {
	line := source.reader.read_line()!
	next_node := get_node_info(line)
	return next_node
}

fn get_node_info(line string) nodes.Node {
	txt := line.trim(' ') // remove later
	// println('translating line: ${txt}')

  	query := r'^([A-Za-z]+)((?:\s+[A-Za-z_]+=`[^`]*`)*\s*)$'
   	mut re := regex.regex_opt(query) or { panic(err) }

    re.match_string(txt)

    node_num := mp[re.get_group_by_id(txt, 0)]

 	mut node := nodes.Node{
  		type: node_num
  	}
   	add_attributes(mut node, re.get_group_by_id(txt, 1))

	return node
}

fn add_attributes(mut node nodes.Node, txt string) {
  	query := r'([A-Za-z_]+)=`([^`]*)`'

   	mut re := regex.regex_opt(query) or { panic(err) }
    matches := re.find_all_str(txt)
    for m in matches {
    	mut pair_re := regex.regex_opt(query) or { panic(err) }

    	pair_re.match_string(m)

     	key := pair_re.get_group_by_id(m, 0)
      	value := pair_re.get_group_by_id(m, 1)

       	add_attribute(mut node, key, value)
    }
}

fn add_attribute(mut node nodes.Node, key string, value string) {
	if key == 'children' {
		node.children = value.int()
	} else if key == 'line' {
		node.line = value.int()
	} else if key == 'column' {
		node.column = value.int()
	} else if key == 'offsets' {
		node.offsets = value
	} else {
 		node.attributes[key] = value
	}
}

pub fn read_from_file(node nodes.Node, source Source) !nodes.Expr {
	txt := node.offsets

	log.info('${node.line}:${node.column} reading from file')

	query := r'^(\d+)-(\d+)$'
	mut re := regex.regex_opt(query)!
	re.match_string(txt)

	start_offset := re.get_group_by_id(txt, 0).int()
	end_offset := re.get_group_by_id(txt, 1).int()

	expr := read_expr(start_offset, end_offset, source)!
	log.info('read "${expr}"')

	mut ans := nodes.Expr {
		expr: expr
	}

	return ans
}

fn read_expr(start_offset int, end_offset int, source Source) !string {
	mut file := os.open(source.file_path) or {
		panic('Failed to open file "${source.file_path}"')
	}
	defer {
		file.close()
	}

	file.seek(start_offset, .start)!

	length := end_offset - start_offset
	mut buf := []u8{len: length}

	file.read(mut buf)!

	return buf.bytestr()
}
