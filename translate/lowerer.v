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

// scope for functions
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
	function_return_type ?string
	continue_in_loop bool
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

fn (mut ctx Context) start_context() {
	ctx.scope++
	ctx.start_index << ctx.symbols.len
}

fn (mut ctx Context) end_context() {
	idx := ctx.start_index.pop()
	ctx.symbols.delete_many(idx, ctx.symbols.len - idx)
	ctx.scope--
}

struct OberonIRNodeWithComment {
	node oberon_nodes.OberonIRNode
	comment ?string
}

fn assert_error(message string) {
	assert 1 == 0, '${message}'
}

// not used for now
// pub fn lower_nodes(c_nodes []nodes.IRNode, mut ctx Context) {
// 	for node in c_nodes {
// 		lowerer.lower(node, mut ctx)
// 	}
// }

// takes c_node, outputs Oberon node
pub fn lower(c_node nodes.IRNode, mut ctx Context) []oberon_nodes.OberonIRNode {
	// println('ctx is ${ctx}')
	mut lowered_nodes := []oberon_nodes.OberonIRNode{}

	match c_node {
		nodes.StructNode {
			record := lower_struct_node(c_node)
			lowered_nodes << record
			println('lowered struct: ${record}')
		}
		nodes.EnumNode {
			type, constant := lower_enum_node(c_node)
			println('lowered enum: ${constant}')
			lowered_nodes << type
			lowered_nodes << constant
		}
		nodes.TypedefNode {
			type := lower_typedef_node(c_node)
			lowered_nodes << type
		}
		nodes.FuncNode {
			ctx.start_context()
			ctx.function_return_type = c_node.return

			if c_node.name == 'main' {
				ctx.current_scope = Scope.main
			} else {
				ctx.current_scope = Scope.procedure
			}

			func_node := lower_func_node(c_node, mut ctx)
			println('lowered func node ${func_node}')
			lowered_nodes << func_node

			ctx.current_scope = Scope.global
			ctx.function_return_type = none
			ctx.end_context()
		}
		nodes.DeclNode {
			for var_decl in c_node.vars {
				lowered_nodes << lower(var_decl, mut ctx)
			}
		}
		nodes.VarDecl {
			lowered_nodes << lower_var_decl(c_node, mut ctx)
		}
		nodes.AssignNode {
			designator := to_designator(c_node.lhs, mut ctx)
			assignments := lower_assign_node(designator, c_node.lhs.type, c_node.rhs, c_node.operator, mut ctx)
			lowered_nodes << assignments
		}
		nodes.ForNode {
			ctx.start_context()
			lowered := lower_for_node(c_node, mut ctx)
			println('lowered for node is ${lowered}')
			ctx.end_context()
			lowered_nodes << lowered
		}
		nodes.CompoundNode {
			println('lowering cmpd node')
			for stmt in c_node.statements {
				lowered_nodes << lower(stmt, mut ctx)
			}
		}
		nodes.IfNode {
			ctx.start_context()
			if_node := lower_if_node(c_node, mut ctx)
			lowered_nodes << if_node
			ctx.end_context()
			println('lowered if node ${if_node}')
		}
		nodes.UnaryOp {
			// i should make sure this is called for standalone ++ or -- operations
			if c_node.type.contains('*') { // ugly
				type := c_node.type[..c_node.type.len-1].trim_right(' ')
				if type.contains('*') {
					assert_error('check this')
				}

				type_size_const := pointer_arithmetic_const(type)
				lowered_nodes << type_size_const
			}

			if c_node.operator.len == 2 {
				func_call := lower_increment(c_node, mut ctx)
				lowered_nodes << func_call
			}
		}
		nodes.SwitchNode {
			case_stmt := lower_switch_node(c_node, mut ctx)
			println('lowered switch node ${case_stmt}')

			lowered_nodes << case_stmt
		}
		nodes.BreakNode {
			if ctx.continue_in_loop {
				lowered_nodes << oberon_nodes.Assignment {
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
			}

			lowered_nodes << oberon_nodes.ExitStatement{}
		}
		nodes.FuncCall {
			lowered_nodes << func_call_to_function_call(c_node, '', mut ctx)
		}
		nodes.ReturnNode {
			lowered_nodes << lower_return_node(c_node, mut ctx)
		}
		nodes.ContinueNode {
			lowered_nodes << oberon_nodes.ExitStatement{}
		}
		nodes.WhileNode {
			ctx.start_context()
			lowered := lower_while_node(c_node, mut ctx)
			println('lowered while node is ${lowered}')
			ctx.end_context()
			lowered_nodes << lowered
		}
		else {
			println('unknown lowering')
		}
	}

	return lowered_nodes
}

fn lower_while_node(node nodes.WhileNode, mut ctx Context) []oberon_nodes.OberonIRNode {
	mut lowered_nodes := []oberon_nodes.OberonIRNode{}

	mut condition := lower_rhs(node.condition, 'boolean', mut ctx)
	if node.do_while {
		condition = logical_not(condition)
	}

	brk_cont := contains_break_or_continue(node)
	ctx.continue_in_loop = brk_cont.exists_continue

	if brk_cont.exists_continue && brk_cont.exists_break {
		lowered_nodes << break_given_continue_setup()
	}

	mut loop_body_stmts := []oberon_nodes.OberonIRNode{}
	loop_body_stmts << lower(node.body, mut ctx)

	loop_body := main_loop_body(mut loop_body_stmts, brk_cont, mut ctx)

	loop := oberon_nodes.WhileRepeatStatement {
		condition: condition
		body: oberon_nodes.CompoundStatement {
			statements: loop_body
		}
		repeat: node.do_while
	}

	return [loop]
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
					type: 'int'
				}
			} else if step.operator == '--' {
				return nodes.SimpleRHS {
					value: '-1' // this is shortcut
					type: 'int'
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
				brk_cont := contains_break_or_continue(stmt)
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

fn lower_for(node nodes.ForNode, details ForStmtDetails, brk_cont BreakContinue, mut ctx Context) []oberon_nodes.OberonIRNode {
	mut controlling_variable := nodes.IRNode{}
	match details.controlling_variable {
		nodes.AssignNode {
			controlling_variable = nodes.IRNode(details.controlling_variable)
		}
		nodes.VarDecl {
			controlling_variable = nodes.IRNode(details.controlling_variable)
		}
	}
	lowered_init := lower(controlling_variable, mut ctx)

	mut lowered_for := []oberon_nodes.OberonIRNode{}

	mut beginning := oberon_nodes.Assignment{}
	for stmt in lowered_init {
		match stmt {
			oberon_nodes.Assignment {
				beginning = stmt
			}
			oberon_nodes.VariableDecl {
				lowered_for << stmt
			}
			else {
				assert_error('Please refactor')
			}
		}
	}

	lowered_for << lower_for_init(node.init, mut ctx, details.controlling_variable)

	if brk_cont.exists_continue && brk_cont.exists_break {
		lowered_for << break_given_continue_setup()
	}

	mut loop_body_stmts := []oberon_nodes.OberonIRNode{}
	loop_body_stmts << lower(node.body, mut ctx)
	loop_body_stmts << lower_for_update(node.increment, mut ctx, details.step)

	loop_body := main_loop_body(mut loop_body_stmts, brk_cont, mut ctx)

	for_stmt := oberon_nodes.ForStatement {
		beg: beginning
		end: lower_rhs(details.bound, 'int', mut ctx)
		step: lower_rhs(details.step_size, 'int', mut ctx) as oberon_nodes.SimpleExpression
		body: oberon_nodes.CompoundStatement {
			statements: loop_body
		}
	}

	lowered_for << for_stmt

	return lowered_for
}

fn main_loop_body(mut loop_body_stmts []oberon_nodes.OberonIRNode, brk_cont BreakContinue, mut ctx Context) []oberon_nodes.OberonIRNode {
	mut loop_body := []oberon_nodes.OberonIRNode{}

	if brk_cont.exists_continue {
		loop_body_stmts << oberon_nodes.ExitStatement{}

		continue_loop := oberon_nodes.LoopStatement {
			body: oberon_nodes.CompoundStatement {
				statements: loop_body_stmts
			}
		}
		loop_body << continue_loop

		if brk_cont.exists_break {
			if_branch := oberon_nodes.IfStmtBranch {
				condition: oberon_nodes.SimpleExpression {
					value: 'break'
				}
				body: oberon_nodes.CompoundStatement {
					statements: [oberon_nodes.ExitStatement{}]
				}
			}
			loop_body << oberon_nodes.IfStatement {
				branches: [if_branch]
			}
		}

	} else {
		loop_body << loop_body_stmts
	}

	return loop_body
}

fn break_given_continue_setup() []oberon_nodes.OberonIRNode {
	mut setup := []oberon_nodes.OberonIRNode{}

	// maybe change this to add only if it doesnt already exist
	setup << oberon_nodes.VariableDecl {
		identdef: oberon_nodes.IdentDef {
			name: 'break'
		}
		type: oberon_nodes.BasicType.boolean
	}

	setup << oberon_nodes.Assignment {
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

	return setup
}

fn lower_for_update(increments []nodes.Increment, mut ctx Context, step ?nodes.Increment) []oberon_nodes.OberonIRNode {
	mut lowered_nodes := []oberon_nodes.OberonIRNode{}

	for upd in increments {
		if skip := step {
			if upd == skip {
				continue
			}
		}
		match upd {
			nodes.UnaryOp {
				if upd.operator.len == 2 {
					func_call := lower_increment(upd, mut ctx)
					lowered_nodes << func_call
				} else {
					assert_error('unhandled case for unary op in for stmt lowering')
				}
			}
			nodes.AssignNode {
				designator := to_designator(upd.lhs, mut ctx)
				lowered_assign_node := lower_assign_node(designator, upd.lhs.type, upd.rhs, upd.operator, mut ctx)
				lowered_nodes << lowered_assign_node
			}
		}
	}

	return lowered_nodes
}

fn lower_for_init(inits []nodes.Init, mut ctx Context, controlling_variable ?nodes.Init) []oberon_nodes.OberonIRNode {
	mut lowered_nodes := []oberon_nodes.OberonIRNode{}

	for init in inits {
		if skip := controlling_variable {
			if skip == init {
				continue
			}
		}
		match init {
			nodes.AssignNode {
				designator := to_designator(init.lhs, mut ctx)
				lowered_assign_node := lower_assign_node(designator, init.lhs.type, init.rhs, init.operator,  mut ctx)
				lowered_nodes << lowered_assign_node
			}
			nodes.VarDecl {
				lowered_nodes << lower_var_decl(init, mut ctx)
			}
		}
	}

	return lowered_nodes
}

fn side_effects_for_node(mut loop_body []oberon_nodes.OberonIRNode, mut exit_condition_side_effects []SideEffect, side_effects []SideEffect) {
	for side_effect in side_effects {
		if side_effect.position == 'pre' {
			loop_body << side_effect.expression
		} else {
			exit_condition_side_effects << side_effect
		}
	}
}

fn lower_for_node(node nodes.ForNode, mut ctx Context) []oberon_nodes.OberonIRNode {
	mut lowered_nodes := []oberon_nodes.OberonIRNode{}

	brk_cont := contains_break_or_continue(node.body)
	ctx.continue_in_loop = brk_cont.exists_continue

	if for_details := controlling_variable(node.init, node.condition, node.increment) {
		for_stmt := lower_for(node, for_details, brk_cont, mut ctx)
		lowered_nodes << for_stmt
		return lowered_nodes
	}

	lowered_nodes << lower_for_init(node.init, mut ctx)

	if brk_cont.exists_continue && brk_cont.exists_break {
		lowered_nodes << break_given_continue_setup()
	}

	mut loop_body := []oberon_nodes.OberonIRNode{}
	mut exit_condition_side_effects := []SideEffect{}
	mut expr := oberon_nodes.Expression{}
	match node.condition {
		nodes.BinaryOp {
			bin_expr, side_effects := binary_op_to_binary_expression(node.condition, 'boolean', mut ctx) // boolean is int in C, maybe i should have expected type as boolean here
			side_effects_for_node(mut loop_body, mut exit_condition_side_effects, side_effects)
			expr = bin_expr
		}
		nodes.UnaryOp {
			if node.condition.operator == '!' {
				if node.condition.variable is nodes.BinaryOp {
					bin_expr, side_effects := binary_op_to_binary_expression(node.condition.variable, 'boolean', mut ctx)
					side_effects_for_node(mut loop_body, mut exit_condition_side_effects, side_effects)
					expr = bin_expr
				} else {
					expr = lower_rhs(node.condition, 'boolean', mut ctx)
				}
			} else {
				assert_error('unhandled case for unary op in for stmt exit cond lowering')
			}
		}
	}
	exit_condition := to_exit_cond(expr, exit_condition_side_effects)
	loop_body << exit_condition

	for effect in exit_condition_side_effects {
		loop_body << effect.expression
	}

	mut loop_body_stmts := []oberon_nodes.OberonIRNode{}
	loop_body_stmts << lower(node.body, mut ctx)
	loop_body_stmts << lower_for_update(node.increment, mut ctx)

	loop_body << main_loop_body(mut loop_body_stmts, brk_cont, mut ctx)

	loop_stmt := oberon_nodes.LoopStatement {
		body: oberon_nodes.CompoundStatement {
			statements: loop_body
		}
	}
	lowered_nodes << loop_stmt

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
				assert_error('unknown UnaryExpression in logical_not')
			}
		}
		else {
			assert_error('unknown argument in logical_not')
		}
	}
	return ans
}

fn to_exit_cond(node oberon_nodes.Expression, side_effects []SideEffect) oberon_nodes.IfStatement {
	assert (node is oberon_nodes.BinaryExpression || node is oberon_nodes.UnaryExpression), 'illegal argument to to_exit_cond()'

	negation := logical_not(node)

	mut if_body := []oberon_nodes.OberonIRNode{}

	for effect in side_effects {
		if_body << effect.expression
	}

	if_body << oberon_nodes.ExitStatement{}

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

fn lower_switch_node(node nodes.SwitchNode, mut ctx Context) []oberon_nodes.OberonIRNode {
	mut lowered_nodes := []oberon_nodes.OberonIRNode{}

	controlling_expr_type := node.controlling_expr.type

	mut oberon_cases := []oberon_nodes.CaseStmtCase{}

	mut go_back := 0
	mut else_case_index := -1
	for c_case in node.cases {
		ob_case := lower_case_node(c_case, controlling_expr_type, mut ctx)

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

		lowered_nodes << lower_var_decl(var, mut ctx)

		designator := to_designator(lhs, mut ctx)
		lowered := lower_assign_node(designator, lhs.type, node.controlling_expr, '=', mut ctx)

		lowered_nodes << lowered

		controlling_expr = oberon_nodes.SimpleExpression {
			value: designator.symbol_name
			cast: oberon_nodes.CastType.none // no cast here unless we have a type that cannot be in an oberon case stmt
		}
	} else if node.controlling_expr is nodes.UnaryOp && node.controlling_expr.operator.len == 2 {
		inc := lower_increment(node.controlling_expr, mut ctx)

		controlling_expr = inc.params[0].argument
		if node.controlling_expr.position == 'post' {
			for mut case in oberon_cases {
				case.body.statements.prepend(inc)
			}
		} else {
			lowered_nodes << inc
		}
	} else {
		// no cast here unless we have a type that cannot be in an oberon case stmt
		controlling_expr = lower_rhs(node.controlling_expr, controlling_expr_type, mut ctx)
		println('contr expr is: ${controlling_expr}')
	}

	case_stmt.controlling_expr = controlling_expr
	case_stmt.cases = oberon_cases

	lowered_nodes << case_stmt
	return lowered_nodes
}

fn lower_case_node(node nodes.CaseNode, expected_type string, mut ctx Context) oberon_nodes.CaseStmtCase {
	return oberon_nodes.CaseStmtCase {
		case: lower_rhs(node.case, expected_type, mut ctx)
		body: oberon_nodes.CompoundStatement {
			statements: lower(node.body, mut ctx)
		}
	}
}

fn lower_increment(node nodes.UnaryOp, mut ctx Context) oberon_nodes.FunctionCall {
	assert (node.operator == '--' || node.operator == '++'), 'unary op error'
	mut name := 'INC'
	if node.operator == '--' {
		name = 'DEC'
	}

	// i need to cast to non-floating numeric: short, int, long, short
	expression := lower_rhs(node.variable, 'int', mut ctx)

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

	if node.type.contains('*') {
		const_name := node.type.trim('*').trim(' ')

		call_arguments << oberon_nodes.CallParameter {
			argument: oberon_nodes.SimpleExpression {
				value: '${const_name}Size'
			}
		}
	}

	return oberon_nodes.FunctionCall {
		name: oberon_nodes.Qualident {
			name: name
		}
		params: call_arguments
	}
}

fn lower_if_node(node nodes.IfNode, mut ctx Context) oberon_nodes.IfStatement {
	mut branches := []oberon_nodes.IfStmtBranch{}

	for branch in node.branches {
		branches << lower_if_branch(branch, mut ctx)
	}

	mut if_stmt := oberon_nodes.IfStatement {
		branches: branches
	}

	if else_body := node.else_body {
		cmpd_node := oberon_nodes.CompoundStatement {
			statements: lower(else_body, mut ctx)
		}
		if_stmt.else_body = cmpd_node
	}

	return if_stmt
}

fn lower_if_branch(if_branch nodes.IfBranch, mut ctx Context) oberon_nodes.IfStmtBranch {
	return oberon_nodes.IfStmtBranch {
		condition: lower_rhs(if_branch.condition, 'boolean', mut ctx) // if this is conditional, then i should put here only lhs, and the rest should come before the if stmt
		body: oberon_nodes.CompoundStatement {
			statements: lower(if_branch.body, mut ctx)
		}
	}
}

fn lower_var_decl(node nodes.VarDecl, mut ctx Context) []oberon_nodes.OberonIRNode {
	mut lowered_nodes := []oberon_nodes.OberonIRNode{}

	assert node.lhs.deref_level == 0, 'lhs deref_level is not 0 in var_decl'
	assert node.lhs.base is string, 'lhs base is not string in var_decl'
	base := node.lhs.base as string

	symb := ctx.add_symbol(base)

	mut scope := oberon_nodes.Scope.private
	if ctx.current_scope == Scope.global {
		scope = oberon_nodes.Scope.readwrite

		if node.lhs.type.contains('const') {
			scope = oberon_nodes.Scope.readonly
		}
	}

	type := to_oberon_type(node.lhs.type)

	var_decl := oberon_nodes.VariableDecl {
		identdef: oberon_nodes.IdentDef {
			name: symb.get_name()
			scope: scope
		}
		type : type
	}

	println('lowered lhs is: ${var_decl}')

	lowered_nodes << var_decl

	designator := to_designator(node.lhs, mut ctx)

	if rhs := node.value {
		assignments := lower_assign_node(designator, node.lhs.type, rhs, '=', mut ctx)
		lowered_nodes << assignments
	} else if ctx.function_return_type == none {
		default_value := get_next_value_from_type(type, '')

		mut rhs := nodes.RHS{}
		match type {
			oberon_nodes.ArrayType {
				index := node.lhs.type.index('[') or {panic('error')}
				zero_init := nodes.Initializer(nodes.RHS(nodes.SimpleRHS{value: default_value type: node.lhs.type[..index]}))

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
				assert_error('default init for type ${type} not supported')
			}
		}

		lowered_nodes << lower_assign_node(designator, node.lhs.type, rhs, '=', mut ctx)
	}

	return lowered_nodes
}

fn lower_typedef_node(node nodes.TypedefNode) oberon_nodes.TypeDecl {
	return oberon_nodes.TypeDecl {
		identdef: oberon_nodes.IdentDef {
			name: node.name
			scope: oberon_nodes.Scope.readwrite // I assume this is global typedef in C
		}
		type: to_oberon_type(node.type)
	}
}

fn lower_enum_node(node nodes.EnumNode) (oberon_nodes.TypeDecl, []oberon_nodes.ConstDecl) {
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
			val := get_next_value_from_type(type, cur_val)
			const_val_expr := oberon_nodes.SimpleExpression {
				value: val
			}
			cur_val = val // cur_val_expr = const_val_expr
			const_decl.const_expr = const_val_expr
		}

		decls << const_decl
	}

	return type_decl, decls
}

fn get_next_value_from_type(type oberon_nodes.Type, cur_val string /*oberon_nodes.Expression*/) string {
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
				assert_error('type="${type}", current_val="${cur_val}", next=...')
			}
		}
		oberon_nodes.PointerType, oberon_nodes.ProcedureType {
			ans = 'NIL'
		}
		else {
			assert_error('type="${type}", current_val="${cur_val}", next=...')
		}
	}
	return ans
}

// "[" i "]" { "[" i "]" } eg. [6][N][10]
fn extract_indices(s string) []string {
	mut res := []string{}

	for part in s.split('[')[1..] {
		res << part.all_before(']')
	}

	return res
}

fn is_callback(type string) bool {
	query := r'\(\*[^)]*\)\('
	mut re := regex.regex_opt(query) or { panic(err) }

	matches := re.find_all(type)
	return matches.len > 0
}

fn to_procedure_type(type string) oberon_nodes.ProcedureType {
	mut param_type_list := type.all_after(')').find_between('(', ')').split(',')

	for mut str in param_type_list {
		str = str.trim(' ')
	}

	if param_type_list[0] == '' {
		param_type_list.delete(0)
	}

	mut params := []oberon_nodes.VariableDecl{}
	mut name := 'var'
	for i, param in param_type_list {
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

	return_type := type.all_before('(').trim_right(' ')
	if return_type.len > 0 && return_type != 'void' {
		procedure_type.return_type = to_oberon_type(return_type)
	}

	return procedure_type
}

fn to_oberon_type(type string) oberon_nodes.Type {
	if basic := mp[type] {
		return basic
	}

	if is_callback(type) {
		return to_procedure_type(type)
	}

	if index := type.index('[') {
		base_type := to_oberon_type(type[..index])
		return oberon_nodes.ArrayType {
			length: extract_indices(type[index..])
			type: base_type
		}
	}

	if type.contains('struct') {
		mut temp := type[7..]
		if type.contains('*') {
			temp = temp[..temp.len - 2]
		} else {
			temp = '${temp}Desc'
		}
		return oberon_nodes.Qualident {
			name: temp
		}
	}

	if type.contains('enum') {
		return oberon_nodes.Qualident {
			name: type.all_after('enum ')
		}
	}

	if index := type.index('*') { // should I keep the pointer type ?
		mut name := 'ADDRESS'
		if type[..index - 1] == 'void' {
			name = 'PTR'
		}

		return oberon_nodes.Qualident {
			module_name: 'SYSTEM'
			name: name
		}
	}

	// pointer can happen here?
	// this could be unknown case
	return oberon_nodes.Qualident {
		name: type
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

fn lower_struct_node(node nodes.StructNode) []oberon_nodes.TypeDecl {
	// if we use heap allocated for all pointers
	mut defs := []oberon_nodes.TypeDecl{}

	// always adding this becasue strcuts are usually used with pointers
	desc_name := "${node.name}Desc"

	mut def := oberon_nodes.TypeDecl {
		identdef: oberon_nodes.IdentDef {
			name: "${node.name}"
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

	return defs
}

fn c_step_to_ob_step(node nodes.Access, mut ctx Context) oberon_nodes.MemSubsAccess {
	// get AccessKind from here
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
			expr = lower_rhs(rhs, 'int', mut ctx)
		}
		.base {
			assert node.expr is nodes.RHS, 'c_step_to_ob_step: base should be RHS'
			rhs := node.expr as nodes.RHS
			assert rhs is nodes.SimpleRHS, 'c_step_to_ob_step: base should be SimpleRHS'

			kind = oberon_nodes.AccessKind.base
			expr = lower_rhs(rhs, '', mut ctx)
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

fn lhs_base_memsubs_to_memsubs(node nodes.MemSubs, mut ctx Context) oberon_nodes.MemberSubscript {
	mut ob_steps := []oberon_nodes.MemSubsAccess{}

	for c_step in node.steps {
		ob_step := c_step_to_ob_step(c_step, mut ctx)
		ob_steps << ob_step
	}

	ans := oberon_nodes.MemberSubscript {
		steps: ob_steps
	}

	return ans
}

fn to_designator(node nodes.LHS, mut ctx Context) oberon_nodes.Designator {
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
			base = lhs_base_memsubs_to_memsubs(node.base, mut ctx)
		}
		nodes.BinaryOp {
			expr, side_effects := binary_op_to_binary_expression(node.base, node.type, mut ctx)
			if side_effects.len > 0 {
				assert_error('no side efffects in dereference')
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

fn pointer_arithmetic_const(type string) oberon_nodes.ConstDecl {
	if type.contains('*') {
		assert_error('check type given to pointer_arithmetic_const')
	}

	mut type_name := ''
	if basic := mp[type] {
		type_name = basic.write()
	} else {
		assert_error('pointer arithmetic on non basic type')
	}

	param := oberon_nodes.CallParameter {
		argument: oberon_nodes.SimpleExpression {
			value: type_name
		}
	}

	const_decl := oberon_nodes.ConstDecl {
		identdef: oberon_nodes.IdentDef {
			name: '${type}Size'
		}
		const_expr: oberon_nodes.FunctionCall {
			name: oberon_nodes.Qualident {
				name: 'SIZE'
			}
			params: [param]
		}
	}

	return const_decl
}

fn lower_dereference_assignment(designator oberon_nodes.Designator, expected_type string, rhs nodes.RHS, operator string, mut ctx Context) []oberon_nodes.OberonIRNode {
	println('assignment desig=${designator} ${operator} rhs=${rhs}')
	mut lowered_nodes := []oberon_nodes.OberonIRNode{}

	mut expected_rhs_type := expected_type
	for i in 0 .. designator.deref_level {
		expected_rhs_type = expected_rhs_type.replace_once('*','').trim_right(' ')
	}

	if index := expected_rhs_type.index('const') { // very ugly
		expected_rhs_type = expected_rhs_type[..index-1]
	}

	if expected_rhs_type == 'void' || expected_rhs_type != rhs.type {
		assert_error('cannot assign "${rhs.type}" to "${expected_rhs_type}"')
	}

	target_argument := match designator.base {
		oberon_nodes.MemberSubscript {
			oberon_nodes.Expression(designator.base)
		}
		oberon_nodes.BinaryExpression {
			type_size_const := pointer_arithmetic_const(expected_rhs_type)
			lowered_nodes << type_size_const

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
			binary_expression, side_effects := binary_op_to_binary_expression(rhs, expected_type, mut ctx)
			if side_effects.len > 0 {
				assert_error('unknown: side effects in pointer dereference')
			}
			expression = binary_expression
		}
		nodes.UnaryOp {
			if rhs.operator == '-' {
				expression = lower_rhs(rhs, expected_rhs_type, mut ctx)
			} else if rhs.operator == '*' {
				assert_error('unknown: *p = *q; now handled yet')
			} else {
				assert_error('unknown: unary op in pointer dereference')
			}
		}
		nodes.InitArrayNode, nodes.Conditional {
			assert_error('unknown: rhs in pointer dereference')
		}
		else {
			expression = lower_rhs(rhs, expected_rhs_type, mut ctx)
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

	lowered_nodes << ans

	return lowered_nodes
}

fn lower_assign_node(designator oberon_nodes.Designator, expected_type string, rhs nodes.RHS, operator string, mut ctx Context) []oberon_nodes.OberonIRNode {
	mut assignments := []oberon_nodes.OberonIRNode{}

	is_compound := compound_assignment_operators[operator] == 1
	is_bad_code := is_compound && (rhs is nodes.BinaryOp || rhs is nodes.Conditional)
	if is_bad_code {
		assert_error('unknown: please refactor this...')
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
			type: 'not sure'
		}
	}
	// if we have += or -= we can do INC, DEC. Do this later

	if designator.deref_level > 0 {
		assignments << lower_dereference_assignment(designator, expected_type, updated_rhs, operator, mut ctx)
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

		index := expected_type.index('[') or {panic('error')}
		mut dims := []int{}
		for idx in extract_indices(expected_type[index..]) {
			dims << idx.int()
		}

		if updated_rhs.values.len == 1 {
			type := to_oberon_type(expected_type)
			default_value := get_next_value_from_type(type, '')
			zero_init := nodes.Initializer(nodes.RHS(nodes.SimpleRHS{value: default_value type: expected_type[..index]}))

			if updated_rhs.values[0] == zero_init {
				missing_bases := collect_missing_bases(dims, 0, array_base, 0)
       			assignments << default_assignments_from_given_memsubs(missing_bases, expected_type[..index])
			}
		} else {
			assignments << lower_init_array_node(dims, 0, array_base, updated_rhs, expected_type[..index], mut ctx)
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
		binary_expression, side_effects := binary_op_to_binary_expression(updated_rhs, expected_type, mut ctx)

		assignments << oberon_nodes.Assignment {
			designator: designator
			expression: binary_expression
		}

		for side_effect in side_effects {
			if side_effect.position == 'pre' {
				assignments.prepend(side_effect.expression)
			} else {
				assignments << side_effect.expression
			}
		}
	} else if updated_rhs is nodes.Conditional {
		println('hello 3')
		stmts := lower_conditional(designator, updated_rhs, expected_type, mut ctx)
		assignments << stmts
	} else if updated_rhs is nodes.UnaryOp && updated_rhs.operator.len == 2 {
		println('hello 4')
		inc := lower_increment(updated_rhs, mut ctx)

		asssignment := oberon_nodes.Assignment {
			designator: designator
			expression: inc.params[0].argument
		}

		if updated_rhs.position == 'pre' {
			assignments << inc
			assignments << asssignment
		} else {
			assignments << asssignment
			assignments << inc
		}
	} else if updated_rhs is nodes.SimpleRHS && updated_rhs.value[0] == u8(`"`) && updated_rhs.value[updated_rhs.value.len-1] == u8(`"`) && expected_type == 'char *' {
		value := '${updated_rhs.value[1 .. updated_rhs.value.len - 1]}Literal' // fragile
		symb := ctx.find_symbol(value) or {
			sym := ctx.add_symbol(value)

			const_decl := oberon_nodes.ConstDecl {
				identdef: oberon_nodes.IdentDef {
					name: sym.get_name()
					scope: oberon_nodes.Scope.private
				}
				const_expr: lower_rhs(updated_rhs, '', mut ctx)
			}

			assignments << const_decl
			sym
		}

		simple_expr := nodes.SimpleRHS {
			value: symb.get_name()
		}

		assignments << oberon_nodes.Assignment {
			designator: designator
			expression: lower_address_of(simple_expr, expected_type, mut ctx)
		}
	} else {
		println('hello 5')
		expression := lower_rhs(updated_rhs, expected_type, mut ctx)

		assignments << oberon_nodes.Assignment {
			designator: designator
			expression: expression
		}
	}

	return assignments
}

fn default_assignments_from_given_memsubs(memsubs []oberon_nodes.MemberSubscript, expected_type string) []oberon_nodes.Assignment{
	mut assignments := []oberon_nodes.Assignment{}

	type := to_oberon_type(expected_type)
	assignment := oberon_nodes.Assignment {
        expression: oberon_nodes.SimpleExpression {
        	value: get_next_value_from_type(type, '')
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

fn lower_init_array_node(dimensions []int, depth int, base oberon_nodes.MemberSubscript, node nodes.InitArrayNode, expected_type string, mut ctx Context) []oberon_nodes.Assignment {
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
                 	expression: lower_rhs(value, expected_type, mut ctx)
             	}
         	}
          	nodes.InitArrayNode {
            	assignments << lower_init_array_node(dimensions, depth + 1, cur_base, value, expected_type, mut ctx)
           	}
		}
	}

	if dimensions[depth] - node.values.len > 0 {
		missing_bases := collect_missing_bases(dimensions, depth, base, node.values.len)
		assignments << default_assignments_from_given_memsubs(missing_bases, expected_type)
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
fn get_cast_type(type string, expected_type string) oberon_nodes.CastType {
	if type == expected_type || expected_type == '' {
		return oberon_nodes.CastType.none
	}

	if type == 'int' {
		if expected_type == 'char' {
			return oberon_nodes.CastType.int_to_char // char -> shortint; int -> longint
		} else if expected_type == 'int *' {
			// assert_error('cast from int to int* is not supported')
		}
	} else if type == 'char' {
		if expected_type == 'int' {
			return oberon_nodes.CastType.none // char -> shortint, no cast from shortint to longint
		}
	} else if type == 'double' {
		if expected_type == 'int' {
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

fn lower_rhs(var_decl_rhs nodes.RHS, expected_type string, mut ctx Context) oberon_nodes.Expression {
	mut ans := oberon_nodes.Expression{}
	println('lowering rhs: ${var_decl_rhs}')
	match var_decl_rhs {
		nodes.SimpleRHS {
			mut name := var_decl_rhs.value
			if symb := ctx.find_symbol(var_decl_rhs.value) {
				name = symb.get_name()
			}

			if expected_type.contains('*') && var_decl_rhs.type.contains('[') { // ugly
				ans = lower_address_of(var_decl_rhs, expected_type, mut ctx)
				return ans
			} else if var_decl_rhs.type == 'void *' {
				ans = lower_address_of(var_decl_rhs, expected_type, mut ctx)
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
			temp, side_effects := binary_op_to_binary_expression(var_decl_rhs, expected_type, mut ctx)
			ans = temp
			if side_effects.len > 0 {
				assert_error('side effects in rhs not handled')
			}
		}
		nodes.FuncCall {
			ans = func_call_to_function_call(var_decl_rhs, expected_type, mut ctx)
		}
		nodes.MemSubs {
			mut memsubs := lhs_base_memsubs_to_memsubs(var_decl_rhs, mut ctx)
			memsubs.cast = get_cast_type(var_decl_rhs.type, expected_type)
			ans = memsubs
		}
		nodes.UnaryOp {
			println('lowering unary op')
			if var_decl_rhs.operator.len == 2 {
				ans = lower_increment(var_decl_rhs, mut ctx)
			} else if var_decl_rhs.operator == '-' {
				ans = oberon_nodes.UnaryExpression {
					expression: lower_rhs(var_decl_rhs.variable, expected_type, mut ctx)
					type: oberon_nodes.UnaryOperator.arithmetic_negation
				}
			} else if var_decl_rhs.operator == '!' {
				ans = oberon_nodes.UnaryExpression {
					expression: lower_rhs(var_decl_rhs.variable, expected_type, mut ctx)
					type: oberon_nodes.UnaryOperator.logical_not
				}
			} else if var_decl_rhs.operator == '&' {
				ans = lower_address_of(var_decl_rhs, expected_type, mut ctx)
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

fn lower_address_of(node nodes.RHS, expected_type string, mut ctx Context) oberon_nodes.FunctionCall {
	// i need to cast to non-floating numeric: short, int, long, short
	mut expression := oberon_nodes.Expression{}
	match node {
		nodes.UnaryOp {
			assert node.operator == '&', 'unary op should be address of'
			expression = lower_rhs(node.variable, expected_type[..expected_type.len - 1].trim(' '), mut ctx)
		}
		nodes.SimpleRHS {
			if node.type == 'void *' && expected_type.contains('*') {
				assert_error('cast from void * not supported yet')
			}
			expression = lower_rhs(node, expected_type[..expected_type.len - 1].trim(' '), mut ctx)
		} else {
			assert_error('not supported lower_address_of for ${node}')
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

	if expected_type == 'void *' && node.type.contains('*') { // ugly
		assert_error('cast to void * not supported yet')
	}

	return func
}

fn lower_conditional(designator oberon_nodes.Designator, conditional nodes.Conditional, expected_type string, mut ctx Context) []oberon_nodes.OberonIRNode {
	mut lowered_nodes := []oberon_nodes.OberonIRNode{}

	assert (conditional.condition is nodes.BinaryOp || conditional.condition is nodes.SimpleRHS), 'condition in conditional stmt is not supproted'

	condition := lower_rhs(conditional.condition, expected_type, mut ctx) // this coud be changed later

	if_branch := oberon_nodes.IfStmtBranch {
		condition: condition
		body: oberon_nodes.CompoundStatement {
			statements: lower_assign_node(designator, expected_type, conditional.result_true, '=', mut ctx)
		}
	}

	else_branch := oberon_nodes.CompoundStatement {
		statements: lower_assign_node(designator, expected_type, conditional.result_false, '=', mut ctx)
	}

	if_stmt := oberon_nodes.IfStatement {
		branches: [if_branch]
		else_body: else_branch
	}
	lowered_nodes << if_stmt

	return lowered_nodes
}

fn func_call_to_function_call(node nodes.FuncCall, expected_type string, mut ctx Context) oberon_nodes.FunctionCall {
	mut function_call := oberon_nodes.FunctionCall {
		name: oberon_nodes.Qualident {
			name: node.name
		}
		cast: get_cast_type(node.type, expected_type)
	}

	mut params := []oberon_nodes.CallParameter{}
	for param in node.params {
		expr := lower_rhs(param.argument, param.expected_type, mut ctx)
		prm := oberon_nodes.CallParameter {
			argument: expr
		}
		params << prm
	}

	function_call.params = params
	return function_call
}

struct SideEffect {
	expression oberon_nodes.OberonIRNode
	position string
}

// total = total * j++
fn binary_op_to_binary_expression(node nodes.BinaryOp, expected_type string, mut ctx Context) (oberon_nodes.BinaryExpression, []SideEffect) {
	mut bin_expr := oberon_nodes.BinaryExpression{}
	mut side_effects := []SideEffect{}
	if op := node.operator {
		bin_expr.operator = op

		if left := node.left {
			l, se := binary_op_to_binary_expression(left, expected_type, mut ctx)
			side_effects << se
			bin_expr.left = &l
		}

		if right := node.right {
			r, se := binary_op_to_binary_expression(right, expected_type, mut ctx)
			side_effects << se
			bin_expr.right = &r
		}
	} else {
		val := node.value or { panic('error in binaryOp to binaryExpression') }

		expr := lower_rhs(val, expected_type, mut ctx)

		bin_expr.type = to_oberon_type(node.type)

		if val is nodes.UnaryOp && val.operator.len == 2 {
			func_call := expr as oberon_nodes.FunctionCall

			side_effects << SideEffect {
				expression: func_call
				position: val.position
			}

			bin_expr.value = func_call.params[0].argument
		} else {
			bin_expr.value = expr
		}
	}

	return bin_expr, side_effects
}

fn lower_func_node(func_node nodes.FuncNode, mut ctx Context) oberon_nodes.ProcedureDeclaration {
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
		param_name := param.name.snake_to_camel()
		ctx.add_symbol(param_name)
		formal_param := oberon_nodes.FormalParameter {
			name: param_name
			type: to_oberon_type(param.type)
		}
		formal_params << formal_param
	}

	mut procedure := oberon_nodes.ProcedureDeclaration {
		name: oberon_nodes.IdentDef {
			name: name
		}
		formal_params: formal_params
		body: oberon_nodes.CompoundStatement {
			statements: lower(func_node.body, mut ctx)
		}
	}

	mut return_type := to_oberon_type(func_node.return)

	if return_type is oberon_nodes.Qualident && return_type.name == 'void' {
		return procedure
	}

	if return_type is oberon_nodes.BasicType {
		type := return_type as oberon_nodes.BasicType
		type_qual := oberon_nodes.Qualident {
			name: type.write()
		}
		procedure.return = type_qual
	} else {
		assert_error('probably need to define type "${return_type}" in TYPE section')
	}

	return procedure
}

fn lower_return_node(node nodes.ReturnNode, mut ctx Context) oberon_nodes.ReturnStatement {
	ret_type := ctx.function_return_type or {panic('return type of function not specified')}
	return oberon_nodes.ReturnStatement {
		expression: lower_rhs(node.value, ret_type, mut ctx)
	}
}
