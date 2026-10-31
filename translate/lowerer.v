module lowerer

import nodes
import oberon_nodes
import os
import regex

const mp = {
	'char': oberon_nodes.BasicType.shortint // maybe should be numeric: platform dependent whether it is signed or not
	'unsigned char': oberon_nodes.BasicType.char // this should be ok
	'short': oberon_nodes.BasicType.integer
	'int': oberon_nodes.BasicType.longint
	'const int': oberon_nodes.BasicType.longint
	'long': oberon_nodes.BasicType.hugeint
	'float': oberon_nodes.BasicType.real
	'double':  oberon_nodes.BasicType.longreal
}

const boolean_type = nodes.Type{base_name:'boolean'}
const empty_type = nodes.Type{}

pub struct NotImplementedError {
    Error
pub:
    declaration string
}

pub fn (e NotImplementedError) msg() string {
    return 'Lowering not implmented yet: ${e.declaration}'
}

pub struct RefactorError {
    Error
pub:
    declaration string
}

pub fn (e RefactorError) msg() string {
    return 'Please refactor code: ${e.declaration}'
}

struct Symbol {
	name string
	postfix int
	scope Scope
}

fn (symb Symbol) get_name() string {
	if symb.postfix == 0 {
		return symb.name
	}
	return '${symb.name}${symb.postfix}'
}

pub struct Context {
mut:
	symbols []Symbol
	scope int = -1
	start_index []int

	current_scope Scope = Scope.global
	function_return_type ?nodes.Type
	continue_in_loop bool

	line int
	column int
}

enum Scope {
	global
	procedure
	main
}

fn (mut ctx Context) add_symbol(name string) Symbol {
	mut postfix := 0
	if s := ctx.find_symbol(name) {
		can_shadow := s.scope == Scope.global && ctx.current_scope == Scope.procedure

		if !can_shadow {
			postfix = s.postfix + 1
		}
	}

	symb := Symbol {
		name : name
		postfix : postfix
		scope: ctx.current_scope
	}

	ctx.symbols << symb
	return symb
}

fn (ctx Context) find_symbol(name string) ?Symbol {
	symbs := ctx.symbols
	for i := symbs.len - 1; i >= 0; i-- {
		if symbs[i].name == name {
			return symbs[i]
		}
	}
	return none
}

fn (mut ctx Context) remove_symbol(symbol Symbol) ! {
	for i := ctx.symbols.len - 1; i >= 0; i-- {
		if ctx.symbols[i] == symbol {
			ctx.symbols.delete(i)
			return
		}
	}
	return error('symbol not found')
}

fn (mut ctx Context) start_context() {
	ctx.scope++
	ctx.start_index << ctx.symbols.len
}

fn (mut ctx Context) end_context() {
	idx := ctx.start_index.pop()
	ctx.symbols.delete_many(idx, ctx.symbols.len - idx)
	ctx.scope--
}

pub fn lower_full_node(full_c_node nodes.FullCNode, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	ctx.line = full_c_node.line
	ctx.column = full_c_node.column

	ans := lower(full_c_node.c_node, mut ctx)!
	println('lowered: ${ans}')
	return ans
}

pub fn lower(c_node nodes.IRNode, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	match c_node {
		nodes.StructNode {
			record := lower_struct_node(c_node)
			lowered_nodes << record
		}
		nodes.EnumNode {
			type_and_constant := lower_enum_node(c_node)!
			lowered_nodes << type_and_constant
		}
		nodes.TypedefNode {
			type := lower_typedef_node(c_node)
			lowered_nodes << type
		}
		nodes.FuncNode {
			ctx.start_context()
			println('lowering func node ${c_node}')
			ctx.function_return_type = c_node.return

			if c_node.name == 'main' {
				ctx.current_scope = Scope.main
			} else {
				ctx.current_scope = Scope.procedure
			}

			lowered_nodes << lower_func_node(c_node, mut ctx)!

			ctx.current_scope = Scope.global
			ctx.function_return_type = none
			ctx.end_context()
		}
		nodes.DeclNode {
			for var_decl in c_node.vars {
				lowered_nodes << lower(var_decl, mut ctx)!
			}
		}
		nodes.VarDecl {
			lowered_nodes << lower_var_decl(c_node, mut ctx)!
		}
		nodes.AssignNode {
			designator := to_designator(c_node.lhs, mut ctx)!
			assignments := lower_assign_node(designator, c_node.lhs.type, c_node.rhs, c_node.operator, mut ctx)!
			lowered_nodes << assignments
		}
		nodes.ForNode {
			ctx.start_context()
			lowered := lower_for_node(c_node, mut ctx)!
			ctx.end_context()
			lowered_nodes << lowered
		}
		nodes.CompoundNode {
			for stmt in c_node.statements {
				lowered_nodes << lower_full_node(stmt, mut ctx)!
			}
		}
		nodes.IfNode {
			ctx.start_context()
			if_node := lower_if_node(c_node, mut ctx)!
			lowered_nodes << if_node
			ctx.end_context()
		}
		nodes.UnaryOp {
			// i should make sure this is called for standalone ++ or -- operations
			if c_node.type.is_pointer() {
				stripped_type := c_node.type.strip_layer()
				if stripped_type.is_pointer() {
					return error('double pointer arithmetic not allowed yet')
				}

				type_size_const := pointer_arithmetic_const(c_node.type, mut ctx)! // should be ok to pass non-stripped type here
				lowered_nodes << type_size_const
			}

			if c_node.operator.len == 2 {
				func_call := lower_increment(c_node, mut ctx)!
				lowered_nodes << func_call
			}
		}
		nodes.SwitchNode {
			case_stmt := lower_switch_node(c_node, mut ctx)!
			lowered_nodes << case_stmt
		}
		nodes.BreakNode {
			if ctx.continue_in_loop {
				assignment := oberon_nodes.Assignment {
					designator: oberon_nodes.Designator {
						base: oberon_nodes.Qualident {
							name: 'break'
						}
						symbol_name: 'break'
					}
					expression: oberon_nodes.SimpleExpression {
						value: 'TRUE'
					}
				}
				lowered_nodes << oberon_nodes.to_full_oberon_node(assignment)
			}

			lowered_nodes << oberon_nodes.to_full_oberon_node(oberon_nodes.ExitStatement{},'break')
		}
		nodes.FuncCall {
			lowered_nodes << func_call_to_function_call(c_node, empty_type, mut ctx)!
		}
		nodes.ReturnNode {
			lowered_nodes << lower_return_node(c_node, mut ctx)!
		}
		nodes.ContinueNode {
			lowered_nodes << oberon_nodes.to_full_oberon_node(oberon_nodes.ExitStatement{},'contniue')
		}
		nodes.WhileNode {
			ctx.start_context()
			lowered := lower_while_node(c_node, mut ctx)!
			ctx.end_context()
			lowered_nodes << lowered
		}
		else {
			println('unknown lowering')
		}
	}

	return lowered_nodes
}

fn lower_while_node(node nodes.WhileNode, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	mut condition := lower_rhs(node.condition, boolean_type, mut ctx)!
	if node.do_while {
		condition = logical_not(condition)
	}

	brk_cont := contains_break_or_continue(node)
	ctx.continue_in_loop = brk_cont.exists_continue

	if brk_cont.exists_continue && brk_cont.exists_break {
		lowered_nodes << break_given_continue_setup()
	}

	mut loop_body_stmts := []oberon_nodes.FullOberonNode{}
	for n in node.body.statements {
		loop_body_stmts << lower_full_node(n, mut ctx)!
	}

	loop_body := main_loop_body(mut loop_body_stmts, brk_cont, mut ctx)

	loop := oberon_nodes.WhileRepeatStatement {
		condition: condition
		body: oberon_nodes.CompoundStatement {
			statements: loop_body
		}
		repeat: node.do_while
	}

	lowered_nodes << oberon_nodes.to_full_oberon_node(loop)

	return lowered_nodes
}

const for_comp = ['<', '<=', '>', '>=']
const for_assign_ops = ['+=', '-=']
const for_unary_ops = ['++', '--']

fn controlling_variable(inits []nodes.Init, condition nodes.Condition, increment []nodes.Increment) ?ForStmtDetails {
	mut binary_condition := nodes.BinaryOp{}
	mut negation := false
	match condition {
		nodes.UnaryOp {
			if condition.operator != '!' || condition.variable !is nodes.BinaryOp {
				return none
			}
			binary_condition = condition.variable as nodes.BinaryOp
			negation = true
		}
		nodes.BinaryOp {
			binary_condition = condition
		}
	}

	condition_operator := binary_condition.operator or {panic('Binary op in for condition is not binary :)')}
	if condition_operator !in for_comp {
		return none
	}

	mut bound := nodes.RHS{}
	mut condition_array := []nodes.SimpleRHS{cap:2}

	mut condition_left := nodes.RHS{}

	if left := binary_condition.left {
		if left_val := left.value {
			condition_left = left_val
			if left_val is nodes.SimpleRHS {
				if !left_val.value.is_int() {
					condition_array << left_val
				} else {
					bound = left_val
				}
			} else if left_val is nodes.UnaryOp {
				return none
			} else {
				bound = left_val
			}
		}
	}

	if right := binary_condition.right {
		if right_val := right.value {
			if right_val is nodes.SimpleRHS {
				if !right_val.value.is_int() {
					condition_array << right_val
				} else {
					bound = right_val
				}
			} else if right_val is nodes.UnaryOp {
				return none
			} else {
				bound = right_val
			}
		}
	}

	mut increment_array := []nodes.Increment{}
	mut increment_array_values := []string{}
	for upd in increment {
		match upd {
			nodes.UnaryOp {
				if upd.variable is nodes.SimpleRHS && upd.operator in for_unary_ops {
					increment_array << upd
					increment_array_values << upd.variable.value
				}
			}
			nodes.AssignNode {
				if upd.lhs.base is string && upd.operator in for_assign_ops {
					increment_array << upd
					increment_array_values << upd.lhs.base
				}
			}
		}
	}

	mut condition_array_values := []string{cap:2}
	for cond in condition_array {
		condition_array_values << cond.value
	}

	mut controlling_variable_init_candidates := []nodes.Init{}
	for init in inits {
		lhs_base := init.lhs.base
		if lhs_base is string && lhs_base in condition_array_values && lhs_base in increment_array_values {
			controlling_variable_init_candidates << init
		}
	}

	if controlling_variable_init_candidates.len <= 0 {
		return none
	}

	mut controlling_variable_init := nodes.Init{}
	mut not_set := true
	for i, candidate in controlling_variable_init_candidates {
		mut rhs := nodes.RHS{}
		match candidate {
			nodes.VarDecl {
				if val := candidate.value {
					rhs = val
				}
			}
			nodes.AssignNode {
				rhs = candidate.rhs
			}
		}

		if rhs is nodes.SimpleRHS {
			controlling_variable_init = controlling_variable_init_candidates[i]
			not_set = false
		}
	}
	if not_set {
		return none
	}

	controlling_variable_value := controlling_variable_init.lhs.base as string

	if condition_array.len == 2 {
		if condition_array[0].value != controlling_variable_value {
			bound = condition_array[0]
		} else {
			bound = condition_array[1]
		}
	}

	mut step := nodes.Increment{}
	for i := 0; i < increment_array_values.len; i++ {
		if increment_array_values[i] == controlling_variable_value {
			step = increment_array[i]
		}
	}

	step_size := get_constant_step(step) or {return none}

	if !correct_increment_direction(condition_operator, condition_left, bound, negation, step) {
		return none
	}

	return ForStmtDetails {
		controlling_variable: controlling_variable_init
		bound: bound
		step_size: step_size
		step: step
	}
}

struct ForStmtDetails {
	controlling_variable nodes.Init
	bound nodes.RHS
	step_size nodes.SimpleRHS
	step nodes.Increment
}

fn get_constant_step(step nodes.Increment) ?nodes.SimpleRHS {
	match step {
		nodes.UnaryOp {
			if step.operator == '++' {
				return nodes.SimpleRHS {
					value: '1'
					type: nodes.Type{base_name:'int'}
				}
			} else if step.operator == '--' {
				return nodes.SimpleRHS {
					value: '-1' // this is shortcut
					type: nodes.Type{base_name:'int'}
				}
			}
		}
		nodes.AssignNode {
			if step.rhs is nodes.SimpleRHS {
				val := step.rhs.value
				if val.is_int() || is_char_literal(step.rhs.value) {
					return step.rhs
				}
			} // todo: check here for const declarations
		}
	}
	return none
}

fn correct_increment_direction(cond_operator string, condition_left nodes.RHS, bound nodes.RHS, negation bool, step nodes.Increment) bool {
	positive_increment := step.operator == '++' || step.operator == '+='
	bound_is_left := condition_left == bound
	is_bigger_operator := cond_operator == '>' || cond_operator == '>='
	return (is_bigger_operator == (bound_is_left == positive_increment)) != negation
}

struct BreakContinue {
mut:
	exists_break bool = false
	exists_continue bool = false
}

fn contains_break_or_continue(node nodes.IRNode) BreakContinue {
	mut ans := BreakContinue{}

	match node {
		nodes.BreakNode {
			ans.exists_break = true
		}
		nodes.ContinueNode {
			ans.exists_continue = true
		}
		nodes.IfNode {
			for branch in node.branches {
				brk_cont := contains_break_or_continue(branch.body)
				ans.exists_break ||= brk_cont.exists_break
				ans.exists_continue ||= brk_cont.exists_continue
			}

			if else_body := node.else_body {
				brk_cont := contains_break_or_continue(else_body)
				ans.exists_break ||= brk_cont.exists_break
				ans.exists_continue ||= brk_cont.exists_continue
			}
		}
		nodes.ForNode, nodes.WhileNode {
			brk_cont := contains_break_or_continue(node.body)
			ans.exists_break ||= brk_cont.exists_break
			ans.exists_continue ||= brk_cont.exists_continue
		}
		nodes.CompoundNode {
			for stmt in node.statements {
				brk_cont := contains_break_or_continue(stmt.c_node)
				ans.exists_break ||= brk_cont.exists_break
				ans.exists_continue ||= brk_cont.exists_continue

				if ans.exists_break && ans.exists_continue {
					return ans
				}
			}
		}
		else {}
	}

	return ans
}

fn lower_for(node nodes.ForNode, details ForStmtDetails, brk_cont BreakContinue, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut controlling_variable := nodes.IRNode{}
	match details.controlling_variable {
		nodes.AssignNode {
			controlling_variable = nodes.IRNode(details.controlling_variable)
		}
		nodes.VarDecl {
			controlling_variable = nodes.IRNode(details.controlling_variable)
		}
	}
	lowered_init := lower(controlling_variable, mut ctx)!

	mut lowered_for := []oberon_nodes.FullOberonNode{}

	mut beginning := oberon_nodes.Assignment{}
	for stmt in lowered_init {
		match stmt.oberon_node {
			oberon_nodes.Assignment {
				beginning = stmt.oberon_node
			}
			oberon_nodes.VariableDecl {
				lowered_for << oberon_nodes.to_full_oberon_node(stmt.oberon_node)
			}
			else {
				panic('error in controlling variable lowering')
			}
		}
	}

	lowered_for << lower_for_init(node.init, mut ctx, details.controlling_variable)!

	if brk_cont.exists_continue && brk_cont.exists_break {
		lowered_for << break_given_continue_setup()
	}

	mut loop_body_stmts := []oberon_nodes.FullOberonNode{}
	for n in node.body.statements {
		loop_body_stmts << lower_full_node(n, mut ctx)!
	}

	loop_body_stmts << lower_for_update(node.increment, mut ctx, details.step)!

	loop_body := main_loop_body(mut loop_body_stmts, brk_cont, mut ctx)

	for_stmt := oberon_nodes.ForStatement {
		beg: beginning
		end: lower_rhs(details.bound, details.controlling_variable.lhs.type, mut ctx)!
		step: lower_rhs(details.step_size, details.controlling_variable.lhs.type, mut ctx)! as oberon_nodes.SimpleExpression
		body: oberon_nodes.CompoundStatement {
			statements: loop_body
		}
	}

	lowered_for << oberon_nodes.to_full_oberon_node(for_stmt)

	return lowered_for
}

fn main_loop_body(mut loop_body_stmts []oberon_nodes.FullOberonNode, brk_cont BreakContinue, mut ctx Context) []oberon_nodes.FullOberonNode {
	mut loop_body := []oberon_nodes.FullOberonNode{}

	if brk_cont.exists_continue {
		loop_body_stmts << oberon_nodes.to_full_oberon_node(oberon_nodes.ExitStatement{})

		continue_loop := oberon_nodes.LoopStatement {
			body: oberon_nodes.CompoundStatement {
				statements: loop_body_stmts
			}
		}
		loop_body << oberon_nodes.to_full_oberon_node(continue_loop)

		if brk_cont.exists_break {
			if_branch := oberon_nodes.IfStmtBranch {
				condition: oberon_nodes.SimpleExpression {
					value: 'break'
				}
				body: oberon_nodes.CompoundStatement {
					statements: [oberon_nodes.to_full_oberon_node(oberon_nodes.ExitStatement{})]
				}
			}
			if_stmt := oberon_nodes.IfStatement {
				branches: [if_branch]
			}
			loop_body << oberon_nodes.to_full_oberon_node(if_stmt)
		}

	} else {
		loop_body << loop_body_stmts
	}

	return loop_body
}

fn break_given_continue_setup() []oberon_nodes.FullOberonNode {
	mut setup := []oberon_nodes.FullOberonNode{}

	// maybe change this to add only if it doesnt already exist
	var_decl := oberon_nodes.VariableDecl {
		identdef: oberon_nodes.IdentDef {
			name: 'break'
		}
		type: oberon_nodes.BasicType.boolean
	}
	setup << oberon_nodes.to_full_oberon_node(var_decl)

	assignment := oberon_nodes.Assignment {
		designator: oberon_nodes.Designator {
			base: oberon_nodes.Qualident {
				name: 'break'
			}
			symbol_name: 'break'
		}
		expression: oberon_nodes.SimpleExpression {
			value: 'FALSE'
		}
	}
	setup << oberon_nodes.to_full_oberon_node(assignment)

	return setup
}

fn lower_for_update_no_step(increments []nodes.Increment, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	return lower_for_update(increments, mut ctx, nodes.Increment{})!
}

fn lower_for_update(increments []nodes.Increment, mut ctx Context, step nodes.Increment) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	for upd in increments {
		if step != nodes.Increment{} {
			if upd == step {
				continue
			}
		}
		match upd {
			nodes.UnaryOp {
				if upd.operator.len == 2 {
					func_call := lower_increment(upd, mut ctx)!
					lowered_nodes << func_call
				} else {
					panic('unknown case for unary op in for stmt lowering')
				}
			}
			nodes.AssignNode {
				designator := to_designator(upd.lhs, mut ctx)!
				lowered_assign_node := lower_assign_node(designator, upd.lhs.type, upd.rhs, upd.operator, mut ctx)!
				lowered_nodes << lowered_assign_node
			}
		}
	}

	return lowered_nodes
}

fn lower_for_init_no_controlling_var(inits []nodes.Init, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	return lower_for_init(inits, mut ctx, nodes.Init{})!
}

fn lower_for_init(inits []nodes.Init, mut ctx Context, controlling_variable nodes.Init) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	for init in inits {
		if controlling_variable != nodes.Init{} {
			if controlling_variable == init {
				continue
			}
		}
		match init {
			nodes.AssignNode {
				designator := to_designator(init.lhs, mut ctx)!
				lowered_assign_node := lower_assign_node(designator, init.lhs.type, init.rhs, init.operator,  mut ctx)!
				lowered_nodes << lowered_assign_node
			}
			nodes.VarDecl {
				lowered_nodes << lower_var_decl(init, mut ctx)!
			}
		}
	}

	return lowered_nodes
}

fn side_effects_for_node(mut loop_body []oberon_nodes.FullOberonNode, mut exit_condition_side_effects []SideEffect, side_effects []SideEffect) {
	for side_effect in side_effects {
		if side_effect.position == 'pre' {
			loop_body << side_effect.expression
		} else {
			exit_condition_side_effects << side_effect
		}
	}
}

fn lower_for_node(node nodes.ForNode, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	brk_cont := contains_break_or_continue(node.body)
	ctx.continue_in_loop = brk_cont.exists_continue

	if for_details := controlling_variable(node.init, node.condition, node.increment) {
		for_stmt := lower_for(node, for_details, brk_cont, mut ctx)!
		lowered_nodes << for_stmt
		return lowered_nodes
	}

	lowered_nodes << lower_for_init_no_controlling_var(node.init, mut ctx)!

	if brk_cont.exists_continue && brk_cont.exists_break {
		lowered_nodes << break_given_continue_setup()
	}

	mut loop_body := []oberon_nodes.FullOberonNode{}
	mut exit_condition_side_effects := []SideEffect{}
	mut expr := oberon_nodes.Expression{}
	match node.condition {
		nodes.BinaryOp {
			bin_expr, side_effects := binary_op_to_binary_expression(node.condition, boolean_type, mut ctx)! // boolean is int in C, maybe i should have expected type as boolean here
			side_effects_for_node(mut loop_body, mut exit_condition_side_effects, side_effects)
			expr = bin_expr
		}
		nodes.UnaryOp {
			if node.condition.operator == '!' {
				if node.condition.variable is nodes.BinaryOp {
					bin_expr, side_effects := binary_op_to_binary_expression(node.condition.variable, boolean_type, mut ctx)!
					side_effects_for_node(mut loop_body, mut exit_condition_side_effects, side_effects)
					expr = bin_expr
				} else {
					expr = lower_rhs(node.condition, boolean_type, mut ctx)!
				}
			} else {
				return NotImplementedError {
					declaration :'unhandled case for unary op in for stmt exit cond lowering'
				}
			}
		}
	}
	exit_condition := to_exit_cond(expr, exit_condition_side_effects)
	loop_body << oberon_nodes.to_full_oberon_node(exit_condition)

	for effect in exit_condition_side_effects {
		loop_body << effect.expression
	}

	mut loop_body_stmts := []oberon_nodes.FullOberonNode{}
	for n in node.body.statements {
		loop_body_stmts << lower_full_node(n, mut ctx)!
	}

	loop_body_stmts << lower_for_update_no_step(node.increment, mut ctx)!

	loop_body << main_loop_body(mut loop_body_stmts, brk_cont, mut ctx)

	loop_stmt := oberon_nodes.LoopStatement {
		body: oberon_nodes.CompoundStatement {
			statements: loop_body
		}
	}
	lowered_nodes << oberon_nodes.to_full_oberon_node(loop_stmt)

	return lowered_nodes
}

// would be nice to have better negation
fn logical_not(node oberon_nodes.Expression) oberon_nodes.Expression {
	mut ans := oberon_nodes.Expression{}

	match node {
		oberon_nodes.BinaryExpression {
			ans = oberon_nodes.UnaryExpression {
				expression: node
				type: oberon_nodes.UnaryOperator.logical_not
			}
		}
		oberon_nodes.UnaryExpression {
			if node.type == oberon_nodes.UnaryOperator.logical_not {
				ans = node.expression
			} else {
				panic('unknown UnaryExpression in logical_not')
			}
		}
		else {
			panic('unknown argument in logical_not')
		}
	}
	return ans
}

fn to_exit_cond(node oberon_nodes.Expression, side_effects []SideEffect) oberon_nodes.IfStatement {
	assert (node is oberon_nodes.BinaryExpression || node is oberon_nodes.UnaryExpression), 'illegal argument to to_exit_cond()'

	negation := logical_not(node)

	mut if_body := []oberon_nodes.FullOberonNode{}

	for effect in side_effects {
		if_body << effect.expression
	}

	if_body << oberon_nodes.to_full_oberon_node(oberon_nodes.ExitStatement{})

	if_branch := oberon_nodes.IfStmtBranch {
		condition: negation
		body: oberon_nodes.CompoundStatement {
			statements: if_body
		}
	}

	return oberon_nodes.IfStatement {
		branches: [if_branch]
	}
}

fn lower_switch_node(node nodes.SwitchNode, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	controlling_expr_type := node.controlling_expr.type

	mut oberon_cases := []oberon_nodes.CaseStmtCase{}

	mut go_back := 0
	mut else_case_index := -1
	for c_case in node.cases {
		ob_case := lower_case_node(c_case, controlling_expr_type, mut ctx)!

		if ob_case.case is oberon_nodes.SimpleExpression {
			if ob_case.case.value == '' {
				else_case_index = oberon_cases.len
			}
		}

		if go_back > 0 {
			len := oberon_cases.len
			for i := go_back; i > 0; i-- {
				oberon_cases[len - i].body.statements << ob_case.body.statements
			}
		}

		if c_case.break {
			go_back = 0
		} else {
			go_back++
		}

		oberon_cases << ob_case
	}

	mut case_stmt := oberon_nodes.CaseStatement {}

	if else_case_index != -1 {
		case_stmt.else = oberon_cases[else_case_index].body
		oberon_cases.delete(else_case_index)
	}

	mut controlling_expr := oberon_nodes.Expression{}
	if node.controlling_expr is nodes.Conditional {
		lhs := nodes.LHS {
			base: 'temp'
			type: controlling_expr_type
			deref_level: 0
		}
		var := nodes.VarDecl {
			lhs : lhs
		}

		lowered_nodes << lower_var_decl(var, mut ctx)!

		designator := to_designator(lhs, mut ctx)!
		lowered := lower_assign_node(designator, lhs.type, node.controlling_expr, '=', mut ctx)!

		lowered_nodes << lowered

		controlling_expr = oberon_nodes.SimpleExpression {
			value: designator.symbol_name
			cast: oberon_nodes.CastType.none // no cast here unless we have a type that cannot be in an oberon case stmt
		}
	} else if node.controlling_expr is nodes.UnaryOp && node.controlling_expr.operator.len == 2 {
		inc := lower_increment(node.controlling_expr, mut ctx)!
		call := inc.oberon_node as oberon_nodes.FunctionCall

		controlling_expr = call.params[0].argument
		if node.controlling_expr.position == 'post' {
			for mut case in oberon_cases {
				case.body.statements.prepend(inc)
			}
		} else {
			lowered_nodes << inc
		}
	} else {
		// no cast here unless we have a type that cannot be in an oberon case stmt
		controlling_expr = lower_rhs(node.controlling_expr, controlling_expr_type, mut ctx)!
	}

	case_stmt.controlling_expr = controlling_expr
	case_stmt.cases = oberon_cases

	lowered_nodes << oberon_nodes.to_full_oberon_node(case_stmt)
	return lowered_nodes
}

fn lower_case_node(node nodes.CaseNode, expected_type nodes.Type, mut ctx Context) !oberon_nodes.CaseStmtCase {
	mut case_body_stmts := []oberon_nodes.FullOberonNode{}
	for n in node.body.statements {
		case_body_stmts << lower_full_node(n, mut ctx)!
	}

	return oberon_nodes.CaseStmtCase {
		case: lower_rhs(node.case, expected_type, mut ctx)!
		body: oberon_nodes.CompoundStatement {
			statements: case_body_stmts
		}
	}
}

fn lower_increment(node nodes.UnaryOp, mut ctx Context) !oberon_nodes.FullOberonNode {
	assert (node.operator == '--' || node.operator == '++'), 'unary op error'
	mut name := 'INC'
	if node.operator == '--' {
		name = 'DEC'
	}

	// i need to cast to non-floating numeric: short, int, long, short
	expression := lower_rhs(node.variable, nodes.Type{base_name:'int'}, mut ctx)!

	assert expression is oberon_nodes.SimpleExpression, 'unary op expr for ++ -- is not simple'
	simple_expression := expression as oberon_nodes.SimpleExpression

	mut call_arguments := []oberon_nodes.CallParameter{}

	call_param := oberon_nodes.CallParameter {
		argument: oberon_nodes.SimpleExpression {
			value: simple_expression.value
		}
		cast: simple_expression.cast
	}

	call_arguments << call_param

	if node.type.is_pointer() {
		const_name := node.type.base_name

		call_arguments << oberon_nodes.CallParameter {
			argument: oberon_nodes.SimpleExpression {
				value: '${const_name}Size'
			}
		}
	}

	func_call := oberon_nodes.FunctionCall {
		name: oberon_nodes.Qualident {
			name: name
		}
		params: call_arguments
	}

	return oberon_nodes.to_full_oberon_node(func_call)
}

fn lower_if_node(node nodes.IfNode, mut ctx Context) !oberon_nodes.FullOberonNode {
	mut branches := []oberon_nodes.IfStmtBranch{}

	for branch in node.branches {
		branches << lower_if_branch(branch, mut ctx)!
	}

	mut if_stmt := oberon_nodes.IfStatement {
		branches: branches
	}

	if else_body := node.else_body {
		mut else_body_stmts := []oberon_nodes.FullOberonNode{}
		for n in else_body.statements {
			else_body_stmts << lower_full_node(n, mut ctx)!
		}

		cmpd_node := oberon_nodes.CompoundStatement {
			statements: else_body_stmts
		}
		if_stmt.else_body = cmpd_node
	}

	return oberon_nodes.to_full_oberon_node(if_stmt)
}

fn lower_if_branch(if_branch nodes.IfBranch, mut ctx Context) !oberon_nodes.IfStmtBranch {
	mut if_body_stmts := []oberon_nodes.FullOberonNode{}
	for n in if_branch.body.statements {
		if_body_stmts << lower_full_node(n, mut ctx)!
	}

	return oberon_nodes.IfStmtBranch {
		condition: lower_rhs(if_branch.condition, boolean_type, mut ctx)! // if this is conditional, then i should put here only lhs, and the rest should come before the if stmt
		body: oberon_nodes.CompoundStatement {
			statements: if_body_stmts
		}
	}
}

fn lower_var_decl(node nodes.VarDecl, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	assert node.lhs.deref_level == 0, 'lhs deref_level is not 0 in var_decl'
	assert node.lhs.base is string, 'lhs base is not string in var_decl'
	base := node.lhs.base as string

	symb := ctx.add_symbol(base)

	mut scope := oberon_nodes.Scope.private
	if ctx.current_scope == Scope.global {
		scope = oberon_nodes.Scope.readwrite

		if node.lhs.type.qualifiers.const {
			scope = oberon_nodes.Scope.readonly
		}
	}
	//
	mut processed := false
	if rhs := node.value {
		if node.lhs.type.is_char_pointer() && rhs.is_string() {
			const_decl := oberon_nodes.ConstDecl {
				identdef: oberon_nodes.IdentDef {
					name: symb.get_name()
				}
				const_expr: lower_rhs(rhs, empty_type, mut ctx)!
			}
			lowered_nodes << oberon_nodes.to_full_oberon_node(const_decl)
			processed = true
		} else if node.lhs.type.is_pointer() && rhs is nodes.FuncCall && rhs.name == 'malloc' {
			name := '${node.lhs.type.base_name}Arr'
			base_type := node.lhs.type.strip_layer()

			type := oberon_nodes.TypeDecl {
				identdef: oberon_nodes.IdentDef {
					name: name
				}
				type: oberon_nodes.ArrayType {
					type: to_oberon_type(base_type)
				}
			}
			lowered_nodes << oberon_nodes.to_full_oberon_node(type)

			// i should add this to... somewhere in context, so later when there is pointer arithmetic to access an element I can replace with no SYSTEM
			var_decl := oberon_nodes.VariableDecl {
				identdef: oberon_nodes.IdentDef {
					name: symb.get_name()
					scope: scope
				}
				type : oberon_nodes.PointerType {
					type: oberon_nodes.Qualident {
						name: name
					}
				}
			}
			lowered_nodes << oberon_nodes.to_full_oberon_node(var_decl)

			designator := to_designator(node.lhs, mut ctx)!

			assert rhs.params.len == 1
			size := get_malloc_allocation_size(base_type, rhs.params[0], mut ctx)! // maybe give full VarDecl node

			allocation := heap_init(designator, size)
			lowered_nodes << oberon_nodes.to_full_oberon_node(allocation)

			processed = true
		} else if rhs is nodes.UnaryOp && rhs.operator == '*' && node.lhs.type.category == nodes.Category.primitive && !node.lhs.type.is_pointer() {
			tmp_var_name := 'temp' // little bit of repetition
			lowered_nodes << rhs_dereference_setup(rhs.variable, tmp_var_name, mut ctx)!
			sym := ctx.find_symbol(tmp_var_name) or {panic('')}

			expression := nodes.SimpleRHS {
				value: sym.get_name()
			}

			designator := to_designator(node.lhs, mut ctx)!
			assignments := lower_assign_node(designator, node.lhs.type, expression, '=', mut ctx)!
			lowered_nodes << assignments

			ctx.remove_symbol(symb)!
			processed = true
		}
	}

	if processed {
		return lowered_nodes
	}
	//
	type := to_oberon_type(node.lhs.type)

	var_decl := oberon_nodes.VariableDecl {
		identdef: oberon_nodes.IdentDef {
			name: symb.get_name()
			scope: scope
		}
		type : type
	}

	lowered_nodes << oberon_nodes.to_full_oberon_node(var_decl)

	designator := to_designator(node.lhs, mut ctx)!

	if node.lhs.type.is_struct_pointer() {
		new := heap_init(designator, oberon_nodes.SimpleExpression{value: '1'})
		lowered_nodes << oberon_nodes.to_full_oberon_node(new, 'was on stack')
	}

	if rhs := node.value {
		assignments := lower_assign_node(designator, node.lhs.type, rhs, '=', mut ctx)!
		lowered_nodes << assignments
	} else if ctx.function_return_type == none {
		default_value := get_next_value_from_type(type, '')!

		mut rhs := nodes.RHS{}
		match type {
			oberon_nodes.ArrayType {
				zero_init := nodes.Initializer(nodes.RHS(nodes.SimpleRHS{value: default_value type: node.lhs.type.strip_array_layers()}))

				rhs = nodes.InitArrayNode {
					values: [zero_init]
					type: node.lhs.type
				}
			}
			oberon_nodes.BasicType, oberon_nodes.PointerType, oberon_nodes.ProcedureType, oberon_nodes.Qualident  {
				rhs = nodes.SimpleRHS {
					value: default_value
					type: node.lhs.type
				}
			}
			else {
				return NotImplementedError {
					declaration : 'default init for type ${type} not supported'
				}
			}
		}

		lowered_nodes << lower_assign_node(designator, node.lhs.type, rhs, '=', mut ctx)!
	}

	return lowered_nodes
}

fn get_malloc_allocation_size(type nodes.Type, malloc_arg nodes.CallParam, mut ctx Context) !oberon_nodes.Expression {
	mut size := oberon_nodes.Expression{}
	match malloc_arg.argument {
		nodes.BinaryOp {
			op := malloc_arg.argument.operator or {panic('')}
			if op != '*' {
				return RefactorError {
					declaration: 'Not accepted malloc argument operator. Expected \'*\'. line=${ctx.line}, col=${ctx.column}'
				}
			}

			right := malloc_arg.argument.right or {panic('')}
			right_val := right.value or {panic('')}

			left := malloc_arg.argument.left or {panic('')}
			left_val := left.value or {panic('')}

			mut process := nodes.UnaryOp{}
			mut is_left := false

			if right_val is nodes.UnaryOp {
				process = right_val
			} else if left_val is nodes.UnaryOp {
				process = left_val
				is_left = true
			} else {
				return RefactorError {
					declaration: 'Unexpected malloc argument. line=${ctx.line}, col=${ctx.column}'
				}
			}

			if process.operator != 'sizeof' {
				return RefactorError {
					declaration: 'Expected sizeof or positive number in malloc argument. line=${ctx.line}'
				}
			}

			if process.variable.type == empty_type {
				return NotImplementedError {
					declaration: 'sizeof is implemented only for basic types. line=${ctx.line}'
				}
			}

			if process.variable.type != type {
				return RefactorError {
					declaration: 'sizeof argument type should matches the lhs type. line=${ctx.line}'
				}
			}

			if is_left {
				size = lower_rhs(right_val, nodes.Type{base_name:'int'}, mut ctx)!
			} else {
				size = lower_rhs(left_val, nodes.Type{base_name:'int'}, mut ctx)!
			}
		}
		nodes.SimpleRHS {
			int_type := nodes.Type{base_name:'int'}
			size_in_bytes := lower_rhs(malloc_arg.argument, int_type, mut ctx)!

			mut left := oberon_nodes.BinaryExpression {
				value: size_in_bytes
			}

			lhs_type := to_oberon_type(type)
			if lhs_type !is oberon_nodes.BasicType {
				println('not implemented yet')
			}
			basic_type := lhs_type as oberon_nodes.BasicType

			param := oberon_nodes.CallParameter {
				argument: oberon_nodes.SimpleExpression {
					value: basic_type.write()
				}
			}

			mut right := oberon_nodes.BinaryExpression {
				value: oberon_nodes.FunctionCall {
					name: oberon_nodes.Qualident {
						name: 'SIZE'
					}
					params: [param]
				}
			}

			size = oberon_nodes.BinaryExpression {
				operator: 'DIV'
				left: &left
				right: &right
				type: to_oberon_type(int_type)
			}
		}
		else {
			return RefactorError {
				declaration: 'refactor malloc argument to be binary op or simplerhs'
			}
		}
	}

	return size
}

fn heap_init(designator oberon_nodes.Designator, size oberon_nodes.Expression) oberon_nodes.OberonIRNode {
	return oberon_nodes.New {
		designator: designator
		size: size
	}
}

fn lower_typedef_node(node nodes.TypedefNode) oberon_nodes.FullOberonNode {
	type_decl := oberon_nodes.TypeDecl {
		identdef: oberon_nodes.IdentDef {
			name: node.name
			scope: oberon_nodes.Scope.readwrite // I assume this is global typedef in C
		}
		type: to_oberon_type(node.type)
	}

	return oberon_nodes.to_full_oberon_node(type_decl)
}

fn lower_enum_node(node nodes.EnumNode) ![]oberon_nodes.FullOberonNode /*(oberon_nodes.TypeDecl, []oberon_nodes.ConstDecl)*/ {
	mut lowered_enum := []oberon_nodes.FullOberonNode{}

	type := to_oberon_type(node.type)

	type_decl := oberon_nodes.TypeDecl {
		identdef: oberon_nodes.IdentDef {
			name: node.name
		}
		type: type
	}

	mut decls := []oberon_nodes.ConstDecl{}
	mut cur_val := ''
	// mut cur_val_expr := oberon_nodes.Expression{}

	for constant in node.consts {
		mut const_decl := oberon_nodes.ConstDecl {
			identdef: oberon_nodes.IdentDef {
				name: constant.name
			}
		}

		if mut const_val := constant.value {
			if const_val.starts_with('0X') {
				const_val = const_val.int().str()
			} else if is_char_literal(const_val) {
				const_val = int(const_val[1]).str()
			}

			const_val_expr := oberon_nodes.SimpleExpression {
				value: const_val
			}
			cur_val = const_val // cur_val_expr = const_val_expr
			const_decl.const_expr = const_val_expr
		} else {
			val := get_next_value_from_type(type, cur_val)!
			const_val_expr := oberon_nodes.SimpleExpression {
				value: val
			}
			cur_val = val // cur_val_expr = const_val_expr
			const_decl.const_expr = const_val_expr
		}

		decls << const_decl
	}

	lowered_enum << oberon_nodes.to_full_oberon_node(type_decl)
	for decl in decls {
		lowered_enum << oberon_nodes.to_full_oberon_node(decl)
	}

	return lowered_enum
}

fn get_next_value_from_type(type oberon_nodes.Type, cur_val string /*oberon_nodes.Expression*/) !string {
	if cur_val == '' {
		if type is oberon_nodes.PointerType || type is oberon_nodes.ProcedureType {
			return 'NIL'
		}
		return '0'
	}

	mut ans := ''
	match type {
		oberon_nodes.BasicType {
			if cur_val.is_int() || cur_val.starts_with('0X') {
				val := cur_val.int() + 1
				ans = val.str()
			} else if is_char_literal(cur_val) {
				val := int(cur_val[1]) + 1
				ans = val.str()
			} else {
				return NotImplementedError {
					declaration : 'type="${type}", current_val="${cur_val}", next=...'
				}
			}
		}
		oberon_nodes.PointerType, oberon_nodes.ProcedureType {
			ans = 'NIL'
		}
		else {
			return NotImplementedError {
				declaration : 'type="${type}", current_val="${cur_val}", next=...'
			}
		}
	}
	return ans
}

// "[" i "]" { "[" i "]" } eg. [6][N][10]
fn extract_indices(type nodes.Type) []string {
	mut res := []string{}

	for layer in type.layers {
		if layer.layer_type is nodes.ArrayLayer {
			if const_size := layer.layer_type.dimension {
				res << const_size.str()
			} else if var_size := layer.layer_type.dim {
				res << var_size.value
			}
		}
	}

	return res
}

fn to_procedure_type(type nodes.Type) oberon_nodes.ProcedureType {
	func_layer := type.layers[1].layer_type as nodes.FunctionLayer

	mut params := []oberon_nodes.VariableDecl{}
	mut name := 'var'
	for i, param in func_layer.param_types {
		params << oberon_nodes.VariableDecl {
			identdef: oberon_nodes.IdentDef {
				name: '${name}${i}'
			}
			type: to_oberon_type(param)
		}
	}

	mut procedure_type := oberon_nodes.ProcedureType {
		params: params
	}

	return_type := nodes.Type {
		...type
		layers: type.layers[2..]
	}
	if return_type.base_name != 'void' {
		procedure_type.return_type = to_oberon_type(return_type)
	}

	return procedure_type
}

fn to_oberon_type(type nodes.Type) oberon_nodes.Type {
	if type.is_callback() {
		return to_procedure_type(type)
	}

	if type.is_array() {
		stripped := type.strip_array_layers()
		base_type := to_oberon_type(stripped)
		return oberon_nodes.ArrayType {
			length: extract_indices(type)
			type: base_type
		}
	}

	if type.category == nodes.Category.struct {
		mut temp := type.base_name
		if !type.is_pointer() {
			temp = '${temp}Desc'
		}
		return oberon_nodes.Qualident {
			name: temp
		}
	}

	if type.category == nodes.Category.enum {
		return oberon_nodes.Qualident {
			name: type.base_name
		}
	}

	if type.is_pointer() { // should I keep the pointer type ?
		mut name := 'ADDRESS'
		if type.base_name == 'void' {
			name = 'PTR'
		}

		return oberon_nodes.Qualident {
			module_name: 'SYSTEM'
			name: name
		}
	}

	if type.category == nodes.Category.primitive { // ignoring qualifiers for now
		if basic := mp[type.base_name] {
			return basic
		}
	}

	// pointer can happen here?
	// this could be unknown case
	return oberon_nodes.Qualident {
		name: type.base_name
	}
}

fn c_field_to_ob_var_decl(node nodes.StructField) oberon_nodes.VariableDecl {
	ans := oberon_nodes.VariableDecl {
		identdef: oberon_nodes.IdentDef {
			name: node.name
		}
		type: to_oberon_type(node.type)
	}

	return ans
}

fn lower_struct_node(node nodes.StructNode) []oberon_nodes.FullOberonNode {
	mut lowered_struct := []oberon_nodes.FullOberonNode{}

	// if we use heap allocated for all pointers
	mut defs := []oberon_nodes.TypeDecl{}

	// always adding this becasue strcuts are usually used with pointers
	desc_name := '${node.name}Desc'

	mut def := oberon_nodes.TypeDecl {
		identdef: oberon_nodes.IdentDef {
			name: '${node.name}'
		}
		type: oberon_nodes.PointerType {
			type: oberon_nodes.Qualident {
				name: desc_name
			}
		}
	}
	defs << def

	mut fields := []oberon_nodes.VariableDecl{}
	for field in node.fields {
		fields << c_field_to_ob_var_decl(field)
	}

	def = oberon_nodes.TypeDecl {
		identdef: oberon_nodes.IdentDef {
			name: desc_name
		}
		type: oberon_nodes.RecordType {
			fields: fields
		}
	}

	defs << def

	for d in defs {
		lowered_struct << oberon_nodes.to_full_oberon_node(d)
	}

	return lowered_struct
}

fn c_step_to_ob_step(node nodes.Access, mut ctx Context) !oberon_nodes.MemSubsAccess {
	mut kind := oberon_nodes.AccessKind.base
 	mut expr := oberon_nodes.AccessExpr{}
	match node.kind {
		.member {
			assert node.expr is string, 'c_step_to_ob_step: member should be string'
			expr = node.expr as string

			kind = oberon_nodes.AccessKind.member
		}
		.subscript {
			assert node.expr is nodes.RHS, 'c_step_to_ob_step: subscript should be RHS'
			rhs := node.expr as nodes.RHS

			kind = oberon_nodes.AccessKind.subscript
			expr = lower_rhs(rhs, nodes.Type{base_name: 'int'}, mut ctx)!
		}
		.base {
			assert node.expr is nodes.RHS, 'c_step_to_ob_step: base should be RHS'
			rhs := node.expr as nodes.RHS
			assert rhs is nodes.SimpleRHS, 'c_step_to_ob_step: base should be SimpleRHS'

			kind = oberon_nodes.AccessKind.base
			expr = lower_rhs(rhs, empty_type, mut ctx)!
		}
		.parenthesis {
			assert node.expr is nodes.MemSubs, 'c_step_to_ob_step: parenthesis should be MemSubs'
			// need to think about this
			println('unknown: c_step_to_ob_step parenthesis is not implemented')
		}
	}

	ans := oberon_nodes.MemSubsAccess {
		kind: kind
		expr: expr
	}

	return ans
}

fn lhs_base_memsubs_to_memsubs(node nodes.MemSubs, mut ctx Context) !oberon_nodes.MemberSubscript {
	mut ob_steps := []oberon_nodes.MemSubsAccess{}

	for c_step in node.steps {
		ob_step := c_step_to_ob_step(c_step, mut ctx)!
		ob_steps << ob_step
	}

	ans := oberon_nodes.MemberSubscript {
		steps: ob_steps
	}

	return ans
}

fn to_designator(node nodes.LHS, mut ctx Context) !oberon_nodes.Designator {
	if node.deref_level != 0 {
		println('To Designator ${node}')
	}

	mut base := oberon_nodes.DesignatorBase{}
	mut symbol := Symbol{}
	match node.base {
		string {
			symbol = ctx.find_symbol(node.base) or { panic('assignment with non-declared var') }
			println('symbol is ${symbol}')
			base = oberon_nodes.Qualident {
				name: node.base
			}
		}
		nodes.MemSubs {
			// symbol here?
			base = lhs_base_memsubs_to_memsubs(node.base, mut ctx)!
		}
		nodes.BinaryOp {
			expr, side_effects := binary_op_to_binary_expression(node.base, node.type, mut ctx)!
			if side_effects.len > 0 {
				return NotImplementedError {
					declaration : 'side effects in dereference'
				}
			}
			base = expr
		}
	}

	ans := oberon_nodes.Designator {
		base: base
		symbol_name: symbol.get_name()
		deref_level: node.deref_level
	}

	return ans
}

// to transform to INC or binaryOp
const compound_assignment_operators = {
	// arithmetic ops
	'+=': u8(1)
	'-=': 1
	'*=': 1
	'/=': 1
	'%=': 1

	// bitwise ops
	'&=': 1
	'|=': 1
	'^=': 1
	'<<=': 1
	'>>=': 1
}

fn adjust_pointer_arithmetic(binary_expression oberon_nodes.BinaryExpression, const_size_name string) oberon_nodes.Expression {
	mut expr := binary_expression

	op := expr.operator or {panic('pointer arithmetic without operator?')}
	assert (op == '+' || op == '-'), 'pointer arithmetic with operator="${op}"?'

	mut adjust_candidate := expr.right or {panic('no right child')}
	mut adjust_right := true
	if adjust_candidate.type is oberon_nodes.Qualident && adjust_candidate.type.name == 'ADDRESS' {
		adjust_right = false
		adjust_candidate = expr.left or {panic('no left child')}
	}

	type_size := oberon_nodes.BinaryExpression {
		value: oberon_nodes.SimpleExpression {
			value: const_size_name
		}
	}

	adjusted_side := oberon_nodes.BinaryExpression {
		operator: '*'
		left: adjust_candidate
		right: &type_size
	}

	if adjust_right {
		expr.right = &adjusted_side
	} else {
		expr.left = &adjusted_side
	}

	return expr
}

fn pointer_arithmetic_const(type nodes.Type, mut ctx Context) !oberon_nodes.FullOberonNode {
	mut type_name := ''
	if type.category == nodes.Category.primitive {
		basic_type := mp[type.base_name]
		type_name = basic_type.write()
	} else {
		return NotImplementedError {
			declaration : 'pointer arithmetic on non primitive type not supported'
		}
	}

	param := oberon_nodes.CallParameter {
		argument: oberon_nodes.SimpleExpression {
			value: type_name
		}
	}

	const_decl := oberon_nodes.ConstDecl {
		identdef: oberon_nodes.IdentDef {
			name: '${type.base_name}Size'
		}
		const_expr: oberon_nodes.FunctionCall {
			name: oberon_nodes.Qualident {
				name: 'SIZE'
			}
			params: [param]
		}
	}

	return oberon_nodes.to_full_oberon_node(const_decl, 'pointer arithmetic constant: line=${ctx.line}')
}

fn lower_dereference_assignment(designator oberon_nodes.Designator, expected_type nodes.Type, rhs nodes.RHS, operator string, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	println('assignment desig=${designator} ${operator} rhs=${rhs}')
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	mut expected_rhs_type := expected_type // expected_lhs_type ???
	for i in 0 .. designator.deref_level {
		assert (expected_rhs_type.layers.len > 0 && expected_rhs_type.layers[0].layer_type is nodes.PointerLayer)
		expected_rhs_type = expected_rhs_type.strip_layer()
	}

	if expected_rhs_type.base_name == 'void' || expected_rhs_type != rhs.type {
		return NotImplementedError {
			declaration : 'cannot assign "${rhs.type}" to "${expected_rhs_type}"'
		}
	}

	target_argument := match designator.base {
		oberon_nodes.MemberSubscript {
			oberon_nodes.Expression(designator.base)
		}
		oberon_nodes.BinaryExpression {
			type_size_node := pointer_arithmetic_const(expected_rhs_type, mut ctx)!
			lowered_nodes << type_size_node

			type_size_const := type_size_node.oberon_node as oberon_nodes.ConstDecl
			adjusted_target := adjust_pointer_arithmetic(designator.base, type_size_const.identdef.name)
			adjusted_target
		}
		oberon_nodes.Qualident {
			assert designator.base.module_name == none, 'lower_dereference_assignment deref target has module name'

			oberon_nodes.SimpleExpression {
				value: designator.base.name
			}
		}
	}

	target := oberon_nodes.CallParameter {
		argument: target_argument
	}

	mut expression := oberon_nodes.Expression{}
	match rhs {
		nodes.BinaryOp {
			binary_expression, side_effects := binary_op_to_binary_expression(rhs, expected_type, mut ctx)!
			if side_effects.len > 0 {
				return NotImplementedError {
					declaration : 'unknown: side effects in pointer dereference'
				}
			}
			expression = binary_expression
		}
		nodes.UnaryOp {
			if rhs.operator == '-' {
				expression = lower_rhs(rhs, expected_rhs_type, mut ctx)!
			} else if rhs.operator == '*' {
				tmp_var_name := 'temp'
				lowered_nodes << rhs_dereference_setup(rhs.variable, tmp_var_name, mut ctx)!

				symb := ctx.find_symbol(tmp_var_name) or {panic('')}

				expression = oberon_nodes.SimpleExpression {
					value: symb.get_name()
				}

				ctx.remove_symbol(symb)! // how to reuse previously declared temp var?
			} else {
				return NotImplementedError {
					declaration : 'unary op in pointer dereference'
				}
			}
		}
		nodes.InitArrayNode, nodes.Conditional {
			panic('unknown: rhs in pointer dereference')
		}
		else {
			expression = lower_rhs(rhs, expected_rhs_type, mut ctx)!
		}
	}

	value := oberon_nodes.CallParameter {
		argument: expression
	}

	ans := oberon_nodes.FunctionCall {
		name: oberon_nodes.Qualident {
			module_name: 'SYSTEM'
			name: 'PUT'
		}
		params: [target, value]
	}

	lowered_nodes << oberon_nodes.to_full_oberon_node(ans)

	return lowered_nodes
}

fn rhs_dereference_setup(rhs nodes.RHS, temp_var_name string, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut setup := []oberon_nodes.FullOberonNode{}

	deref_expr := lower_rhs(rhs, empty_type, mut ctx)!

	mut node := deref_expr
	if deref_expr is oberon_nodes.BinaryExpression { // little bit of code repetition :)
		type_size_node := pointer_arithmetic_const(rhs.type, mut ctx)!
		setup << type_size_node

		type_size_const := type_size_node.oberon_node as oberon_nodes.ConstDecl
		adjusted_target := adjust_pointer_arithmetic(deref_expr, type_size_const.identdef.name)
		node = adjusted_target
	}

	from := oberon_nodes.CallParameter {
		argument: node
	}

	rhs_base_type := rhs.type.strip_layer()
	var := nodes.VarDecl {
		lhs : nodes.LHS {
			base: temp_var_name
			type: rhs_base_type
			deref_level: 0
		}
	}
	setup << lower_var_decl(var, mut ctx)!

	symb := ctx.find_symbol(temp_var_name) or {panic('')}
	to := oberon_nodes.CallParameter {
		argument: oberon_nodes.SimpleExpression {
			value: symb.get_name()
		}
	}

	ans := oberon_nodes.FunctionCall {
		name: oberon_nodes.Qualident {
			module_name: 'SYSTEM'
			name: 'GET'
		}
		params: [from, to]
	}
	setup << oberon_nodes.to_full_oberon_node(ans)

	return setup
}

fn lower_assign_node(designator oberon_nodes.Designator, expected_type nodes.Type, rhs nodes.RHS, operator string, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut assignments := []oberon_nodes.FullOberonNode{}

	is_compound := compound_assignment_operators[operator] == 1
	is_bad_code := is_compound && (rhs is nodes.BinaryOp || rhs is nodes.Conditional)
	if is_bad_code {
		return RefactorError {
			declaration : 'please refactor this'
		}
	}

	mut updated_rhs := rhs
	if is_compound {
		left := nodes.BinaryOp {
			value: nodes.SimpleRHS {
				value: designator.symbol_name
				type: expected_type
			}
		}

		mut right := nodes.BinaryOp{}
		if rhs is nodes.BinaryOp {
			right = rhs
		} else {
			right = nodes.BinaryOp {
				value: rhs
				type: rhs.type
			}
		}

		updated_rhs = nodes.BinaryOp {
			operator: operator[..operator.len-1]
			left: &left
			right: &right
			type: rhs.type
		}
	}
	// if we have += or -= we can do INC, DEC. Do this later

	if designator.deref_level > 0 {
		assignments << lower_dereference_assignment(designator, expected_type, updated_rhs, operator, mut ctx)!
	} else if updated_rhs is nodes.InitArrayNode { // eg. arr = {1, 2, 3, 4};
		assert operator == '=', 'init array node operator is not ='

		base_access := oberon_nodes.MemSubsAccess {
			kind: oberon_nodes.AccessKind.base
			expr: oberon_nodes.Expression(oberon_nodes.SimpleExpression {
				value: designator.symbol_name
			})
		}

		array_base := oberon_nodes.MemberSubscript {
			steps: [base_access]
			// type: expected_type
		}

		assert expected_type.is_array()
		mut dims := []int{}
		for idx in extract_indices(expected_type) {
			dims << idx.int()
		}
		array_base_type := expected_type.strip_array_layers()

		if updated_rhs.values.len == 1 {
			type := to_oberon_type(expected_type)
			default_value := get_next_value_from_type(type, '')!
			zero_init := nodes.Initializer(nodes.RHS(nodes.SimpleRHS{value: default_value type: array_base_type}))

			if updated_rhs.values[0] == zero_init {
				missing_bases := collect_missing_bases(dims, 0, array_base, 0)
       			default_assignments := default_assignments_from_given_memsubs(missing_bases, array_base_type)!
          		for def_assign in default_assignments {
            		assignments << oberon_nodes.to_full_oberon_node(def_assign)
            	}
			}
		} else {
			init_assignments := lower_init_array_node(dims, 0, array_base, updated_rhs, array_base_type, mut ctx)!
			for init_assign in init_assignments {
            	assignments << oberon_nodes.to_full_oberon_node(init_assign)
            }
		}

	} else if updated_rhs is nodes.BinaryOp {
		println('hello 2')
		// eg. a = t = 6; 			 // need 1+ Assignments lower_assign_node()
		if str := updated_rhs.operator {
			if str == '=' {
				println('hello theere')
			}
		}
		// eg. (j++ == 5) ??? for switch condition

		// eg. a = t + 6; total = total * j++
		binary_expression, side_effects := binary_op_to_binary_expression(updated_rhs, expected_type, mut ctx)!

		assignment := oberon_nodes.Assignment {
			designator: designator
			expression: binary_expression
		}
		assignments << oberon_nodes.to_full_oberon_node(assignment)

		for side_effect in side_effects {
			expr := side_effect.expression
			if side_effect.position == 'pre' {
				assignments.prepend(expr)
			} else {
				assignments << expr
			}
		}
	} else if updated_rhs is nodes.Conditional {
		println('hello 3')
		stmts := lower_conditional(designator, updated_rhs, expected_type, mut ctx)!
		assignments << stmts
	} else if updated_rhs is nodes.UnaryOp && updated_rhs.operator.len == 2 {
		println('hello 4')
		inc := lower_increment(updated_rhs, mut ctx)!
		call := inc.oberon_node as oberon_nodes.FunctionCall

		assignment := oberon_nodes.Assignment {
			designator: designator
			expression: call.params[0].argument
		}

		if updated_rhs.position == 'pre' {
			assignments << inc
			assignments << oberon_nodes.to_full_oberon_node(assignment)
		} else {
			assignments << oberon_nodes.to_full_oberon_node(assignment)
			assignments << inc
		}
	} else if updated_rhs is nodes.UnaryOp && updated_rhs.operator == '&' && updated_rhs.type.category == nodes.Category.struct && expected_type.is_struct_pointer() {
		assert designator.deref_level == 0
		desig := oberon_nodes.Designator {
			...designator
			deref_level: 1
		}

		assignment := oberon_nodes.Assignment {
			designator: desig
			expression: lower_rhs(updated_rhs.variable, expected_type.strip_layer(), mut ctx)!
		}
		assignments << oberon_nodes.to_full_oberon_node(assignment)
	} else if expected_type.is_char_pointer() && updated_rhs.is_string() { // this is for assigning a string to an already defined to char *
		string_rhs := updated_rhs as nodes.SimpleRHS
		value := '${string_rhs.value[1 .. string_rhs.value.len - 1]}Literal' // fragile
		symb := ctx.find_symbol(value) or {
			sym := ctx.add_symbol(value)

			const_decl := oberon_nodes.ConstDecl {
				identdef: oberon_nodes.IdentDef {
					name: sym.get_name()
					scope: oberon_nodes.Scope.private
				}
				const_expr: lower_rhs(updated_rhs, empty_type, mut ctx)!
			}

			assignments << oberon_nodes.to_full_oberon_node(const_decl)
			sym
		}

		simple_expr := nodes.SimpleRHS {
			value: symb.get_name()
		}

		assignment := oberon_nodes.Assignment {
			designator: designator
			expression: lower_address_of(simple_expr, expected_type, mut ctx)!
		}
		assignments << oberon_nodes.to_full_oberon_node(assignment)
	} else {
		println('hello 5')
		expression := lower_rhs(updated_rhs, expected_type, mut ctx)!

		assignment := oberon_nodes.Assignment {
			designator: designator
			expression: expression
		}
		assignments << oberon_nodes.to_full_oberon_node(assignment)
	}

	return assignments
}

fn default_assignments_from_given_memsubs(memsubs []oberon_nodes.MemberSubscript, expected_type nodes.Type) ![]oberon_nodes.Assignment {
	mut assignments := []oberon_nodes.Assignment{}

	type := to_oberon_type(expected_type)
	assignment := oberon_nodes.Assignment {
        expression: oberon_nodes.SimpleExpression {
        	value: get_next_value_from_type(type, '')!
        }
    }

    for base in memsubs {
     	assignments << oberon_nodes.Assignment {
      		...assignment
       		designator: oberon_nodes.Designator {
          		base: base
          	}
      	}
    }

    return assignments
}

fn lower_init_array_node(dimensions []int, depth int, base oberon_nodes.MemberSubscript, node nodes.InitArrayNode, expected_type nodes.Type, mut ctx Context) ![]oberon_nodes.Assignment {
	mut assignments := []oberon_nodes.Assignment{}

	for i, value in node.values {
		mut cur_base := base // shallow copy of steps array
        access := oberon_nodes.MemSubsAccess {
        	kind: oberon_nodes.AccessKind.subscript
         	expr: oberon_nodes.Expression(oberon_nodes.SimpleExpression {
				value: i.str()
			})
        }
        cur_base.steps << access

		match value {
        	nodes.RHS {
           		assignments << oberon_nodes.Assignment {
             		designator: oberon_nodes.Designator {
               			base: cur_base
               		}
                 	expression: lower_rhs(value, expected_type, mut ctx)!
             	}
         	}
          	nodes.InitArrayNode {
            	assignments << lower_init_array_node(dimensions, depth + 1, cur_base, value, expected_type, mut ctx)!
           	}
		}
	}

	if dimensions[depth] - node.values.len > 0 {
		missing_bases := collect_missing_bases(dimensions, depth, base, node.values.len)
		assignments << default_assignments_from_given_memsubs(missing_bases, expected_type)!
	}

	return assignments
}

fn collect_missing_bases(dimensions []int, depth int, base oberon_nodes.MemberSubscript, start int) []oberon_nodes.MemberSubscript {
    if depth == dimensions.len {
        return [base]
    }

    mut result := []oberon_nodes.MemberSubscript{}

    for i in start..dimensions[depth] {
        mut cur_base := oberon_nodes.MemberSubscript {
        	...base
         	steps: base.steps.clone()
        }

        cur_base.steps << oberon_nodes.MemSubsAccess {
            kind: oberon_nodes.AccessKind.subscript
            expr: oberon_nodes.Expression(oberon_nodes.SimpleExpression {
				value: i.str()
			})
        }

        result << collect_missing_bases(dimensions, depth + 1, cur_base, 0)
    }

    return result
}

// give warning if not good cast
fn get_cast_type(type nodes.Type, expected_type nodes.Type) oberon_nodes.CastType {
	if type == expected_type || expected_type == empty_type {
		return oberon_nodes.CastType.none
	}
	if type.is_int() {
		if expected_type.is_char() {
			return oberon_nodes.CastType.int_to_char // char -> shortint; int -> longint
		} else if expected_type.is_int_pointer() {
			// panic('cast from int to int* is not supported')
		}
	} else if type.is_char() {
		if expected_type.is_int() {
			return oberon_nodes.CastType.none // char -> shortint, no cast from shortint to longint
		}
	} else if type.is_double() {
		if expected_type.is_int() {
			return oberon_nodes.CastType.double_to_int
		}
	}

	println('unknown cast from "${type}" to "${expected_type}"')
	return oberon_nodes.CastType.none
}

fn is_char_literal(value string) bool {
	if value.len == 3 {
		bytes := value.bytes()
		return bytes[0] == 39 && bytes[1] >= 32 && bytes[1] <= 126 && bytes[2] == 39
	}
	return false
}

fn lower_rhs(var_decl_rhs nodes.RHS, expected_type nodes.Type, mut ctx Context) !oberon_nodes.Expression {
	mut ans := oberon_nodes.Expression{}
	match var_decl_rhs {
		nodes.SimpleRHS {
			mut name := var_decl_rhs.value
			if symb := ctx.find_symbol(var_decl_rhs.value) {
				name = symb.get_name()
			}

			if expected_type.is_pointer() && var_decl_rhs.type.is_array() {
				ans = lower_address_of(var_decl_rhs, expected_type, mut ctx)!
				return ans
			} else if var_decl_rhs.type.is_void_pointer() {
				ans = lower_address_of(var_decl_rhs, expected_type, mut ctx)!
				return ans
			}

			mut cast := oberon_nodes.CastType.none
			if is_char_literal(name) {
				cast = oberon_nodes.CastType.char_to_int // numeric value
			} else {
				cast = get_cast_type(var_decl_rhs.type, expected_type)
			}

			ans = oberon_nodes.SimpleExpression {
				value: name
				cast: cast
			}
		}
		nodes.BinaryOp {
			temp, side_effects := binary_op_to_binary_expression(var_decl_rhs, expected_type, mut ctx)!
			ans = temp
			if side_effects.len > 0 {
				return NotImplementedError {
					declaration : 'side effects in rhs not handled'
				}
			}
		}
		nodes.FuncCall {
			ans = func_call_to_function_call(var_decl_rhs, expected_type, mut ctx)!.oberon_node as oberon_nodes.FunctionCall
		}
		nodes.MemSubs {
			mut memsubs := lhs_base_memsubs_to_memsubs(var_decl_rhs, mut ctx)!
			memsubs.cast = get_cast_type(var_decl_rhs.type, expected_type)
			ans = memsubs
		}
		nodes.UnaryOp {
			if var_decl_rhs.operator.len == 2 {
				ans = lower_increment(var_decl_rhs, mut ctx)!.oberon_node as oberon_nodes.FunctionCall
			} else if var_decl_rhs.operator == '-' {
				ans = oberon_nodes.UnaryExpression {
					expression: lower_rhs(var_decl_rhs.variable, expected_type, mut ctx)!
					type: oberon_nodes.UnaryOperator.arithmetic_negation
				}
			} else if var_decl_rhs.operator == '!' {
				ans = oberon_nodes.UnaryExpression {
					expression: lower_rhs(var_decl_rhs.variable, expected_type, mut ctx)!
					type: oberon_nodes.UnaryOperator.logical_not
				}
			} else if var_decl_rhs.operator == '&' {
				ans = lower_address_of(var_decl_rhs, expected_type, mut ctx)!
			} else {
				println('unknown unaryOp rhs lowering type ${var_decl_rhs}')
			}
		}
		else {
			println('unknown rhs lowering type ${var_decl_rhs}')
		}
	}

	return ans
}

fn lower_address_of(node nodes.RHS, expected_type nodes.Type, mut ctx Context) !oberon_nodes.FunctionCall {
	// i need to cast to non-floating numeric: short, int, long, short
	mut expression := oberon_nodes.Expression{}
	stripped_type := expected_type.strip_layer()
	match node {
		nodes.UnaryOp {
			assert node.operator == '&', 'unary op should be address of'
			expression = lower_rhs(node.variable, stripped_type, mut ctx)!
		}
		nodes.SimpleRHS {
			if node.type.is_void_pointer() && expected_type.is_pointer() {
				return NotImplementedError {
					declaration : 'cast from void * not supported yet'
				}
			}
			expression = lower_rhs(node, stripped_type, mut ctx)!
		} else {
			return NotImplementedError {
				declaration : 'not supported lower_address_of for ${node}'
			}
		}
	}

	call_param := oberon_nodes.CallParameter {
		argument: expression
	}

	func := oberon_nodes.FunctionCall {
		name: oberon_nodes.Qualident {
			module_name: "SYSTEM"
			name: "ADR"
		}
		params: [call_param]
	}

	if expected_type.is_void_pointer() && node.type.is_pointer() {
		return NotImplementedError {declaration : 'cast to void * not supported yet'}
	}

	return func
}

fn lower_conditional(designator oberon_nodes.Designator, conditional nodes.Conditional, expected_type nodes.Type, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	assert (conditional.condition is nodes.BinaryOp || conditional.condition is nodes.SimpleRHS), 'condition in conditional stmt is not supproted'

	condition := lower_rhs(conditional.condition, expected_type, mut ctx)! // this coud be changed later

	if_branch := oberon_nodes.IfStmtBranch {
		condition: condition
		body: oberon_nodes.CompoundStatement {
			statements: lower_assign_node(designator, expected_type, conditional.result_true, '=', mut ctx)!
		}
	}

	else_branch := oberon_nodes.CompoundStatement {
		statements: lower_assign_node(designator, expected_type, conditional.result_false, '=', mut ctx)!
	}

	if_stmt := oberon_nodes.IfStatement {
		branches: [if_branch]
		else_body: else_branch
	}
	lowered_nodes << oberon_nodes.to_full_oberon_node(if_stmt)

	return lowered_nodes
}

fn func_call_to_function_call(node nodes.FuncCall, expected_type nodes.Type, mut ctx Context) !oberon_nodes.FullOberonNode {
	mut function_call := oberon_nodes.FunctionCall {
		name: oberon_nodes.Qualident {
			name: node.name
		}
		cast: get_cast_type(node.type, expected_type)
	}

	mut params := []oberon_nodes.CallParameter{}
	for param in node.params {
		expr := lower_rhs(param.argument, param.expected_type, mut ctx)!
		prm := oberon_nodes.CallParameter {
			argument: expr
		}
		params << prm
	}

	function_call.params = params
	return oberon_nodes.to_full_oberon_node(function_call)
}

struct SideEffect {
	expression oberon_nodes.FullOberonNode
	position string
}

// total = total * j++
fn binary_op_to_binary_expression(node nodes.BinaryOp, expected_type nodes.Type, mut ctx Context) !(oberon_nodes.BinaryExpression, []SideEffect) {
	mut bin_expr := oberon_nodes.BinaryExpression{}
	mut side_effects := []SideEffect{}
	if op := node.operator {
		bin_expr.operator = op

		if left := node.left {
			l, se := binary_op_to_binary_expression(left, expected_type, mut ctx)!
			side_effects << se
			bin_expr.left = &l
		}

		if right := node.right {
			r, se := binary_op_to_binary_expression(right, expected_type, mut ctx)!
			side_effects << se
			bin_expr.right = &r
		}
	} else {
		val := node.value or { panic('error in binaryOp to binaryExpression') }

		expr := lower_rhs(val, expected_type, mut ctx)!

		bin_expr.type = to_oberon_type(node.type)

		if val is nodes.UnaryOp && val.operator.len == 2 {
			func_call := expr as oberon_nodes.FunctionCall

			side_effects << SideEffect {
				expression: oberon_nodes.to_full_oberon_node(func_call)
				position: val.position
			}

			bin_expr.value = func_call.params[0].argument
		} else if val is nodes.UnaryOp && val.operator == '*' {
			tmp_var_name := 'temp' // a bit of repetition :)

			deref_setup := rhs_dereference_setup(val.variable, tmp_var_name, mut ctx)!
			for n in deref_setup {
				side_effects << SideEffect {
					expression: n
					position: 'pre'
				}
			}

			symb := ctx.find_symbol(tmp_var_name) or {panic('')}

			expression := oberon_nodes.SimpleExpression {
				value: symb.get_name()
			}

			bin_expr.value = expression
			ctx.remove_symbol(symb)!
		} else {
			bin_expr.value = expr
		}
	}

	return bin_expr, side_effects
}

fn lower_func_node(func_node nodes.FuncNode, mut ctx Context) !oberon_nodes.FullOberonNode {
	println('lowering func node ${func_node}')

	mut name := func_node.name
	if name.contains('_') {
		name = name.snake_to_camel().uncapitalize()
	}
	if smb := ctx.find_symbol(name) {
		name = '${name}Func'
	}

	mut formal_params := []oberon_nodes.FormalParameter{}
	for param in func_node.params {
		param_name := param.name.snake_to_camel().uncapitalize()
		ctx.add_symbol(param_name)
		formal_param := oberon_nodes.FormalParameter {
			name: param_name
			type: to_oberon_type(param.type)
		}
		formal_params << formal_param
	}

	mut proc_body_statements := []oberon_nodes.FullOberonNode{}
	for n in func_node.body.statements {
		proc_body_statements << lower_full_node(n, mut ctx)!
	}

	mut procedure := oberon_nodes.ProcedureDeclaration {
		name: oberon_nodes.IdentDef {
			name: name
		}
		formal_params: formal_params
		body: oberon_nodes.CompoundStatement {
			statements: proc_body_statements
		}
	}

	mut return_type := to_oberon_type(func_node.return)

	if return_type is oberon_nodes.Qualident && return_type.name == 'void' {
		return oberon_nodes.to_full_oberon_node(procedure, 'C name: "${func_node.name}"')
	}

	if return_type is oberon_nodes.BasicType {
		type := return_type as oberon_nodes.BasicType
		type_qual := oberon_nodes.Qualident {
			name: type.write()
		}
		procedure.return = type_qual
	} else {
		println('probably need to define type "${return_type}" in TYPE section')
	}

	return oberon_nodes.to_full_oberon_node(procedure, 'C name: "${func_node.name}"')
}

fn lower_return_node(node nodes.ReturnNode, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered := []oberon_nodes.FullOberonNode{}
	ret_type := ctx.function_return_type or {panic('return type of function not specified')}

	mut return_stmt := oberon_nodes.ReturnStatement{}

	if node.value is nodes.Conditional {
		temp_var_name := 'ret'
		var := nodes.VarDecl {
			lhs : nodes.LHS {
				base: temp_var_name
				type: ret_type
				deref_level: 0
			}
		}
		lowered << lower_var_decl(var, mut ctx)!

		designator := to_designator(var.lhs, mut ctx)!

		lowered << lower_conditional(designator, node.value, ret_type, mut ctx)!

		ret_val := designator.base as oberon_nodes.Qualident
		return_stmt = oberon_nodes.ReturnStatement {
			expression: oberon_nodes.SimpleExpression {
				value: ret_val.name
			}
		}
	} else {
		return_stmt = oberon_nodes.ReturnStatement {
			expression: lower_rhs(node.value, ret_type, mut ctx)!
		}
	}

	lowered << oberon_nodes.to_full_oberon_node(return_stmt)

	return lowered
}
