module lowerer

import nodes
import oberon_nodes
import os
import regex
import datatypes
import analyzer
import log

const mp = {
	'char': oberon_nodes.BasicType.shortint // platform dependent whether it is signed or not
	'unsigned char': oberon_nodes.BasicType.char
	'short': oberon_nodes.BasicType.integer
	'int': oberon_nodes.BasicType.longint
	'long': oberon_nodes.BasicType.hugeint
	'float': oberon_nodes.BasicType.real
	'double':  oberon_nodes.BasicType.longreal
}

const operator_map = {
	'==': '='
	'||': 'OR'
	'&&': '&'
	'!=': '#'
	'%': 'MOD'
}

const int_type = nodes.Type{base_name:'int'}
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
mut:
	pointer_data ?&PointerData
	is_arr bool = false
}

fn (mut symb Symbol) add_type(type nodes.Type) {
	if type.is_array() {
		symb.is_arr = true
	}
}

fn (mut symb Symbol) get_pointer_data() ?&PointerData {
	if ans := symb.pointer_data {
		return ans
	} else {
		return none
	}
}

fn (mut symb Symbol) get_or_create_pointer_data() &PointerData {
	if ans := symb.pointer_data {
		return ans
	} else {
		pointer_data := &PointerData{}
		symb.pointer_data = pointer_data
		return pointer_data
	}
}

struct PointerData {
mut:
	target datatypes.Set[int]
	offset Offset
}

struct Offset {
mut:
	literal_offset int = 0
	dynamic_offsets []oberon_nodes.Expression
}

fn (offset Offset) get_literal_offset() int {
	return offset.literal_offset
}

fn (offset Offset) get_dynamic_offset() []oberon_nodes.Expression {
	return offset.dynamic_offsets
}

fn simple_to_binary_expression(expressions []oberon_nodes.Expression) oberon_nodes.BinaryExpression {
	if expressions.len == 1 {
		return oberon_nodes.BinaryExpression {
			value: expressions[0]
		}
	}

	mid := expressions.len / 2

	left := expressions[..mid]
	right := expressions[mid..]

	mut left_child := simple_to_binary_expression(left)
	mut right_child := simple_to_binary_expression(right)

	mut operator := '+'
	if r := right_child.value {
		if r is oberon_nodes.UnaryExpression && r.type == oberon_nodes.UnaryOperator.arithmetic_negation {
			right_child.value = arithmetic_not(r)
			operator = '-'
		}
	}

	return oberon_nodes.BinaryExpression {
		operator: operator
		left: &left_child
		right: &right_child
	}
}

fn (pointer_data PointerData) get_offset() oberon_nodes.Expression {
	num_offsets := oberon_nodes.SimpleExpression {
		value: pointer_data.offset.get_literal_offset().str()
	}

	dynamic_offsets := pointer_data.offset.get_dynamic_offset()
	if dynamic_offsets.len == 0 {
		return num_offsets
	} else if dynamic_offsets.len == 1 && pointer_data.offset.get_literal_offset() == 0 {
		return dynamic_offsets[0]
	}

	mut binary_expr := oberon_nodes.BinaryExpression{}

	mut aggregated_binary_expr := simple_to_binary_expression(pointer_data.offset.dynamic_offsets)
	if pointer_data.offset.literal_offset != 0 {
		mut left := oberon_nodes.BinaryExpression {
			value: num_offsets
		}

		binary_expr = oberon_nodes.BinaryExpression {
			operator: '+'
			left: &left
			right: &aggregated_binary_expr
		}
	} else {
		binary_expr = aggregated_binary_expr
	}

	return binary_expr
}

fn (mut pointer_data PointerData) arithmetic_num(num int) {
	pointer_data.offset.literal_offset += num
}

fn (mut pointer_data PointerData) arithmetic(expr oberon_nodes.Expression) {
	if expr is oberon_nodes.SimpleExpression {
		if expr.value.is_int() {
			pointer_data.offset.literal_offset += expr.value.int()
			return
		} else if is_char_literal(expr.value) {
			pointer_data.offset.literal_offset += int(expr.value[1])
			return
		}
	}

	pointer_data.offset.dynamic_offsets << expr
}

fn (symb Symbol) get_name() string {
	if symb.postfix == 0 {
		return symb.name
	}
	return '${symb.name}${symb.postfix}'
}

enum StopReason {
	correct
	not_implemented
}

pub struct Context {
mut:
	symbols []&Symbol
	// scope int = -1
	start_index []int

	current_scope Scope = Scope.global
	function_return_type ?nodes.Type
	function_return_expressions []nodes.RHS
	continue_in_loop bool
	in_if_stmt bool

	line int
	column int

	points_to PointsTo

	// functions_in_file []string
	stop_reason StopReason
	stop_message ?string
}

fn (mut ctx Context) set_stop_reason(reason StopReason, message string) {
	ctx.stop_reason = reason
	ctx.stop_message = message
	log.warn('${ctx.line}:${ctx.column} ${message}')
}

fn (ctx Context) variable_scope(lhs_type nodes.Type) oberon_nodes.Scope {
	mut scope := oberon_nodes.Scope.private
	if ctx.current_scope == Scope.global {
		scope = oberon_nodes.Scope.readwrite

		if lhs_type.qualifiers.const {
			scope = oberon_nodes.Scope.readonly
		}
	}

	return scope
}

struct PointsTo {
mut:
	object_map map[int]Object
	id_counter int
}

fn (mut context Context) clear_points_to() {
	context.points_to.object_map.clear()
	context.points_to.id_counter = 0
}

fn (mut context Context) set_pointee(mut pointer_data PointerData, pointee &Object) ! {
	if context.in_if_stmt {
		// pointer_data.target.clear()
		return NotImplementedError{
			declaration: '${context.line}:${context.column} operation set_pointee inside IfStmt not supported yet'
		}
	}
	pointer_data.target.clear()
	pointer_data.offset.literal_offset = 0
	pointer_data.offset.dynamic_offsets.clear()

	if pointee is Symbol {
		if p := pointee.pointer_data {
			if p.target.size() != 1 {
				return NotImplementedError {
					declaration: 'not supported points-to'
				}
			}
			idx := p.target.pick()!
			obj := context.points_to.object_map[idx]

			pointer_data.offset.literal_offset = p.offset.literal_offset
			pointer_data.offset.dynamic_offsets = p.offset.dynamic_offsets

			if !(obj is NonPrimitiveObject && obj.kind == ObjectKind.heap) { // aliasing pointer to heap
				pointer_data.target = p.target
				return
			}
		}
	}

	pointer_data.target.add(context.points_to.id_counter)
	context.points_to.object_map[context.points_to.id_counter] = pointee
	context.points_to.id_counter++
}

enum ObjectKind {
	stack
	heap
}

type Object = Symbol | NonPrimitiveObject

struct NonPrimitiveObject {
	kind ObjectKind
mut:
	value ?oberon_nodes.MemberSubscript // for struct or array field pointers
	size ?oberon_nodes.Expression // i think expression, maybe not needed. Might remove later :)
	// alive bool = true // maybe this is not needed also.
}

enum Scope {
	global
	procedure
	main
}

fn (mut ctx Context) add_symbol(name string) &Symbol {
	mut postfix := 0
	if s := ctx.find_symbol(name) {
		can_shadow := s.scope == Scope.global && ctx.current_scope == Scope.procedure

		if !can_shadow {
			postfix = s.postfix + 1
		}
	}

	symb := &Symbol {
		name : name
		postfix : postfix
		scope: ctx.current_scope
	}

	ctx.symbols << symb
	return symb
}

fn (ctx Context) find_symbol(name string) ?&Symbol {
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
	// ctx.scope++
	ctx.start_index << ctx.symbols.len
}

fn (mut ctx Context) end_context() {
	idx := ctx.start_index.pop()
	ctx.symbols.delete_many(idx, ctx.symbols.len - idx)
	// ctx.scope--
}

pub fn lower_full_node(full_c_node nodes.FullCNode, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	ctx.line = full_c_node.line
	ctx.column = full_c_node.column

	ans := lower(full_c_node.c_node, mut ctx)!
	// println('lowered: ${ans}')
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
			location := '${ctx.line}:${ctx.column}'

			// ctx.functions_in_file << c_node.name
			if c_node.body.statements.len == 0 {
				println('function decl for ${c_node.name}')
				return lowered_nodes
			}
			c_node_copy := nodes.FuncNode {
				...c_node
			}

			ctx.start_context()
			ctx.function_return_type = c_node.return

			if c_node.name == 'main' {
				ctx.current_scope = Scope.main
			} else {
				ctx.current_scope = Scope.procedure
			}

			lowered_nodes << lower_func_node(c_node, mut ctx)! or {
				if err is NotImplementedError {
					log.info('${location} normal lowering of function ${c_node.name} failed')
					ctx.set_stop_reason(StopReason.not_implemented, err.declaration)
					oberon_nodes.FullOberonNode{}
				} else {
					return err
				}
			}

			ctx.current_scope = Scope.global
			ctx.function_return_type = none
			ctx.function_return_expressions.clear()
			ctx.clear_points_to()
			ctx.end_context()

			param_usage := analyzer.analyze_function(c_node_copy)
			if param_usage.len > 0 {
				ctx.start_context()
				ctx.function_return_type = c_node_copy.return

				if c_node_copy.name == 'main' {
					ctx.current_scope = Scope.main
				} else {
					ctx.current_scope = Scope.procedure
				}

				success, nodes := lower_func_node_var(c_node_copy, param_usage, mut ctx)!
				if success {
					log.info('${location} Generating version of function "${c_node_copy.name}" with VAR params.')
					lowered_nodes << nodes
				}

				ctx.current_scope = Scope.global
				ctx.function_return_type = none
				ctx.function_return_expressions.clear()
				ctx.clear_points_to()
				ctx.end_context()
			}
		}
		nodes.DeclNode {
			for var_decl in c_node.vars {
				lowered_nodes << lower_var_decl(var_decl, mut ctx)!
			}
		}
		nodes.VarDecl {
			lowered_nodes << lower_var_decl(c_node, mut ctx)!
		}
		nodes.AssignNode {
			mut updated_lhs := c_node.lhs
			designator := to_designator(mut updated_lhs, mut ctx)!
			assignments := lower_assign_node(updated_lhs, designator, c_node.rhs, c_node.operator, mut ctx)!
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
			// ctx.in_if_stmt = true

			if_node := lower_if_node(c_node, mut ctx)!
			lowered_nodes << if_node

			// ctx.in_if_stmt = false
			ctx.end_context()
		}
		nodes.UnaryOp {
			lowered_nodes << lower_unary_op(c_node, mut ctx)!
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
			if c_node.name != 'free' {
				lowered_nodes << func_call_to_function_call(c_node, empty_type, mut ctx)!
			}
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

	if ctx.stop_reason != StopReason.correct {
		comment := oberon_nodes.Comment {
			contents: lowered_nodes
		}
		message := 'reason: ${ctx.stop_reason}'

		ctx.stop_reason = StopReason.correct
		return [oberon_nodes.to_full_oberon_node(comment, message)]
	}

	return lowered_nodes
}

fn lower_unary_op(c_node nodes.UnaryOp, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	mut is_increment := c_node.operator.len == 2
	is_dereference_increment := c_node.operator == '*' && c_node.variable is nodes.UnaryOp && c_node.variable.operator.len == 2

	if !is_increment && !is_dereference_increment {
		return RefactorError {
			declaration: 'This operation is not supported: line=${ctx.line}'
		}
	}

	mut unary_op := c_node
	if is_dereference_increment && c_node.variable.type.is_pointer() { // eg. *test++; *++test; the dereference does nothing here, it is just pointer ++
		unary_op = c_node.variable as nodes.UnaryOp
		is_increment = true
	}

	mut points_to := false
	if is_increment && unary_op.type.is_pointer() {
		stripped_type := unary_op.type.strip_layer()
		if stripped_type.is_pointer() {
			ctx.set_stop_reason(StopReason.not_implemented, 'double pointer arithmetic not allowed yet')
		}

		if unary_op.variable is nodes.SimpleRHS {
			mut symb := ctx.find_symbol(unary_op.variable.value) or {panic('symbol should exist')}
			if mut pd := symb.pointer_data {
				if pd.target.size() == 1 {
					mut num := 1
					if unary_op.operator[0] == `-` {
						num = -1
					}
					pd.arithmetic_num(num)
					points_to = true
				}
			}
		} else {
			type_size_const := pointer_arithmetic_const(unary_op.type, mut ctx)! // should be ok to pass non-stripped type here
			lowered_nodes << type_size_const
		}
	}

	if is_increment && unary_op.variable is nodes.UnaryOp && unary_op.variable.operator == '*' {
		ctx.set_stop_reason(StopReason.not_implemented, 'eg. ++*test; where test is a pointer with memsubs')
	}

	if !points_to {
		func_call := lower_increment(unary_op, mut ctx)!
		lowered_nodes << func_call
	}

	return lowered_nodes
}

fn lower_while_node(node nodes.WhileNode, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	mut expected_type := int_type
	mut cast_type := oberon_nodes.CastType.numeric_to_boolean
	if node.condition.type.is_pointer() || (node.condition is nodes.UnaryOp && node.condition.variable.type.is_pointer() && node.condition.operator == '!') {
		expected_type.layers << nodes.Layer{layer_type: nodes.PointerLayer{}}
		cast_type = oberon_nodes.CastType.pointer_to_boolean
	}

	if node.condition is nodes.BinaryOp {
		if op := node.condition.operator {
			if op in for_comp || op in ['==', '||', '&&', '%'] {
				cast_type = oberon_nodes.CastType.none
			}
		}
	} else if node.condition is nodes.UnaryOp && node.condition.variable is nodes.BinaryOp {
		if op := node.condition.variable.operator {
			if op in for_comp || op in ['==', '||', '&&', '%'] {
				cast_type = oberon_nodes.CastType.none
			}
		}
	}

	mut condition := lower_rhs(node.condition, expected_type, mut ctx)!
	condition.cast = cast_type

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
		} else {
			bound = left // not sure if this is right, works for now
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
		} else {
			bound = right // not sure if this is right, works for now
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
	println('2. Inits=${inits}, bound is ${bound}')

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
	// bound operator: to fix bound bug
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
					type: int_type
				}
			} else if step.operator == '--' {
				return nodes.SimpleRHS {
					value: '-1' // this is shortcut
					type: int_type
				}
			}
		}
		nodes.AssignNode {
			if step.rhs is nodes.SimpleRHS {
				if step.rhs.value.is_int() || is_char_literal(step.rhs.value) {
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
				mut updated_lhs := upd.lhs
				designator := to_designator(mut updated_lhs, mut ctx)!

				lowered_assign_node := lower_assign_node(updated_lhs, designator, upd.rhs, upd.operator, mut ctx)!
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
				mut updated_lhs := init.lhs
				designator := to_designator(mut updated_lhs, mut ctx)!
				lowered_assign_node := lower_assign_node(updated_lhs, designator, init.rhs, init.operator,  mut ctx)!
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

	if !brk_cont.exists_break {
		if for_details := controlling_variable(node.init, node.condition, node.increment) {
			for_stmt := lower_for(node, for_details, brk_cont, mut ctx)!
			lowered_nodes << for_stmt
			return lowered_nodes
		}
	}

	lowered_nodes << lower_for_init_no_controlling_var(node.init, mut ctx)!

	if brk_cont.exists_continue && brk_cont.exists_break {
		lowered_nodes << break_given_continue_setup()
	}

	mut expected_type := int_type // repetition
	mut cast_type := oberon_nodes.CastType.numeric_to_boolean
	if node.condition.type.is_pointer() || (node.condition is nodes.UnaryOp && node.condition.variable.type.is_pointer() && node.condition.operator == '!') {
		expected_type.layers << nodes.Layer{layer_type: nodes.PointerLayer{}}
		cast_type = oberon_nodes.CastType.pointer_to_boolean
	}

	if node.condition is nodes.BinaryOp {
		if op := node.condition.operator {
			if op in for_comp || op in ['==', '||', '&&', '%'] {
				cast_type = oberon_nodes.CastType.none
			}
		}
	} else if node.condition is nodes.UnaryOp && node.condition.variable is nodes.BinaryOp {
		if op := node.condition.variable.operator {
			if op in for_comp || op in ['==', '||', '&&', '%'] {
				cast_type = oberon_nodes.CastType.none
			}
		}
	}

	mut loop_body := []oberon_nodes.FullOberonNode{}
	mut exit_condition_side_effects := []SideEffect{}
	mut expr := oberon_nodes.Expression{}
	match node.condition {
		nodes.BinaryOp {
			bin_expr, side_effects := binary_op_to_binary_expression(node.condition, expected_type, mut ctx)! // boolean is int in C, maybe i should have expected type as boolean here
			side_effects_for_node(mut loop_body, mut exit_condition_side_effects, side_effects)
			expr = bin_expr
		}
		nodes.UnaryOp {
			if node.condition.operator == '!' {
				if node.condition.variable is nodes.BinaryOp {
					bin_expr, side_effects := binary_op_to_binary_expression(node.condition.variable, expected_type, mut ctx)!
					side_effects_for_node(mut loop_body, mut exit_condition_side_effects, side_effects)
					expr = bin_expr
				} else {
					expr = lower_rhs(node.condition, expected_type, mut ctx)!
				}
			} else {
				return NotImplementedError {
					declaration :'unhandled case for unary op in for stmt exit cond lowering'
				}
			}
		}
	}
	expr.cast = cast_type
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

	ans.cast = node.cast

	return ans
}

fn arithmetic_not(node oberon_nodes.Expression) oberon_nodes.Expression {
	mut ans := oberon_nodes.Expression{}

	if node is oberon_nodes.UnaryExpression && node.type == oberon_nodes.UnaryOperator.arithmetic_negation {
		ans = node.expression
	} else {
		ans = oberon_nodes.UnaryExpression {
			expression: node
			type: oberon_nodes.UnaryOperator.arithmetic_negation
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
		mut lhs := nodes.LHS {
			base: 'temp'
			type: controlling_expr_type
			deref_level: 0
		}
		var := nodes.VarDecl {
			lhs : lhs
		}

		lowered_nodes << lower_var_decl(var, mut ctx)!

		mut updated_lhs := lhs
		designator := to_designator(mut updated_lhs, mut ctx)!

		lowered := lower_assign_node(updated_lhs, designator, node.controlling_expr, '=', mut ctx)!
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
	expression := lower_rhs(node.variable, int_type, mut ctx)!

	mut call_arguments := []oberon_nodes.CallParameter{}

	call_param := oberon_nodes.CallParameter {
		argument: expression // maybe should remove cast from here?
		cast: expression.cast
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
			ctx.in_if_stmt = true
			else_body_stmts << lower_full_node(n, mut ctx)!
			ctx.in_if_stmt = false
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
		ctx.in_if_stmt = true
		if_body_stmts << lower_full_node(n, mut ctx)!
		ctx.in_if_stmt = false
	}

	mut expected_type := int_type // repetition
	mut cast_type := oberon_nodes.CastType.numeric_to_boolean
	if if_branch.condition.type.is_pointer() || (if_branch.condition is nodes.UnaryOp && if_branch.condition.variable.type.is_pointer() && if_branch.condition.operator == '!') {
		expected_type.layers << nodes.Layer{layer_type: nodes.PointerLayer{}}
		cast_type = oberon_nodes.CastType.pointer_to_boolean
	}

	if if_branch.condition is nodes.BinaryOp {
		if op := if_branch.condition.operator {
			if op in for_comp || op in ['==', '||', '&&'] {
				cast_type = oberon_nodes.CastType.none
			}
		}
	} else if if_branch.condition is nodes.UnaryOp && if_branch.condition.variable is nodes.BinaryOp {
		if op := if_branch.condition.variable.operator {
			if op in for_comp || op in ['==', '||', '&&'] {
				cast_type = oberon_nodes.CastType.none
			}
		}
	}

	mut condition := lower_rhs(if_branch.condition, expected_type, mut ctx)! // if this is conditional, then i should put here only lhs, and the rest should come before the if stmt
	condition.cast = cast_type

	return oberon_nodes.IfStmtBranch {
		condition: condition
		body: oberon_nodes.CompoundStatement {
			statements: if_body_stmts
		}
	}
}

fn dynamic_array_type_and_pointer_var(base_type nodes.Type, scope oberon_nodes.Scope, var_name string) []oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	type_name := '${base_type.base_name.capitalize()}Arr'

	type := oberon_nodes.TypeDecl {
		identdef: oberon_nodes.IdentDef {
			name: type_name
		}
		type: oberon_nodes.ArrayType {
			type: to_oberon_type(base_type)
		}
	}
	lowered_nodes << oberon_nodes.to_full_oberon_node(type)

	var_decl := oberon_nodes.VariableDecl {
		identdef: oberon_nodes.IdentDef {
			name: var_name
			scope: scope
		}
		type : oberon_nodes.PointerType {
			type: oberon_nodes.Qualident {
				name: type_name
			}
		}
	}
	lowered_nodes << oberon_nodes.to_full_oberon_node(var_decl)

	return lowered_nodes
}

fn malloc(designator oberon_nodes.Designator, base_type nodes.Type, scope oberon_nodes.Scope, rhs nodes.FuncCall, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	var_name := designator.symbol_name
	lowered_nodes << dynamic_array_type_and_pointer_var(base_type, scope, var_name)

	assert rhs.params.len == 1
	size := get_malloc_allocation_size(base_type, rhs.params[0], mut ctx)! // maybe give full VarDecl node

	allocation := heap_init(designator, size)
	lowered_nodes << oberon_nodes.to_full_oberon_node(allocation)

	if designator.base is oberon_nodes.Qualident {
		symb := ctx.find_symbol(designator.base.name) or {panic('symbol should exist')}

		mut pointer_data := symb.get_or_create_pointer_data()
		object := &NonPrimitiveObject {
			kind: ObjectKind.heap
			size: size // number of elements, not bytes
		}
		ctx.set_pointee(mut pointer_data, object)!
	}

	return lowered_nodes
}

fn handle_special_rhs(rhs nodes.RHS, lhs nodes.LHS, designator oberon_nodes.Designator, scope oberon_nodes.Scope, mut lhs_symb Symbol, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	if lhs.type.is_char_pointer() && rhs.is_string() { // char *str = "world"
		mut do_below := false

		mut pd := &PointerData{}

		if pointer_data := lhs_symb.get_pointer_data() {
			pd = pointer_data
			if pointer_data.target.size() == 1 {
				mut idx := pointer_data.target.pick()!
				mut obj := ctx.points_to.object_map[idx]
				if !(obj is Symbol && obj.name.ends_with('Literal')) { // bad way of checking if it points to a string literal
					return RefactorError {
						declaration: 'the *char pointed to something that was not a string eg. malloc() and now it wants to point to a string. That is not nice. line=${ctx.line}'
					}
				}
			} else {
				return NotImplementedError {
					declaration: 'the *char points to 2 things: line=${ctx.line}'
				}
			}
		} else {
			pd = lhs_symb.get_or_create_pointer_data()

			string_literal_length := (rhs as nodes.SimpleRHS).value.len - 1

			var_decl := oberon_nodes.VariableDecl {	// I should remove this and just use the CONST pointer, whenever the char * is addressed
				identdef: oberon_nodes.IdentDef {
					name: lhs_symb.get_name()
					scope: scope
				}
				type : oberon_nodes.ArrayType {
					length: [string_literal_length.str()]
					type: oberon_nodes.BasicType.char
				}
			}
			lowered_nodes << oberon_nodes.to_full_oberon_node(var_decl)
		}

		string_rhs := rhs as nodes.SimpleRHS
		value := '${string_rhs.value.trim('"').replace(' ','')}Literal' // fragile

		symb := ctx.find_symbol(value) or {
			sym := ctx.add_symbol(value)
			const_decl := oberon_nodes.ConstDecl {
				identdef: oberon_nodes.IdentDef {
					name: sym.get_name()
					scope: scope
				}
				const_expr: lower_rhs(rhs, empty_type, mut ctx)!
			}
			lowered_nodes << oberon_nodes.to_full_oberon_node(const_decl)
			sym
		}
		ctx.set_pointee(mut pd, symb)!

		assignment := oberon_nodes.Assignment {
			designator: designator
			expression: oberon_nodes.SimpleExpression {
				value: symb.get_name()
			}
		}
		lowered_nodes << oberon_nodes.to_full_oberon_node(assignment)

		/* Gives: str := SYSTEM.ADR(worldLiteral);
		simple_expr := nodes.SimpleRHS {
			value: symb.get_name()
		}
		assignment := oberon_nodes.Assignment {
			designator: designator
			expression: lower_address_of(simple_expr, lhs.type, mut ctx)!
		}
		lowered_nodes << oberon_nodes.to_full_oberon_node(assignment)
		*/
	} else if lhs.type.is_pointer() && rhs is nodes.FuncCall && rhs.name == 'malloc' { // int *str = malloc()
		base_type := lhs.type.strip_layer()

		if pointer_data := lhs_symb.get_pointer_data() {
			if pointer_data.target.size() == 1 && base_type.is_char() {
				mut idx := pointer_data.target.pick()!
				mut obj := ctx.points_to.object_map[idx]
				if !(obj is NonPrimitiveObject && obj.kind == ObjectKind.heap) {
					return RefactorError {
						declaration: 'the *char pointed to a string, and now it wants to point to malloc(). That is not nice. line=${ctx.line}'
					}
				}
			}
		}

		lowered_nodes << malloc(designator, base_type, scope, rhs, mut ctx)!
	} else if lhs.type.is_pointer() && rhs is nodes.FuncCall { // below stmt is incorrect
		// if the function does not take a pointer as argument then we can assume it returns a heap pointer => lhs type is POINTER TO ARRAY OF ...
		// lhs points to sth in the heap
	}

	return lowered_nodes
}

fn lower_var_decl(node nodes.VarDecl, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	assert node.lhs.deref_level == 0, 'lhs deref_level is not 0 in var_decl'
	assert node.lhs.base is string, 'lhs base is not string in var_decl'
	base := node.lhs.base as string

	mut symb := ctx.add_symbol(base)
	symb.add_type(node.lhs.type)

	scope := ctx.variable_scope(node.lhs.type)

	mut updated_lhs := node.lhs
	designator := to_designator(mut updated_lhs, mut ctx)!

	if rhs := node.value {
		lowered := handle_special_rhs(rhs, updated_lhs, designator, scope, mut symb, mut ctx)!

		if lowered.len > 0 {
			lowered_nodes << lowered
			return lowered_nodes
		}

		if updated_lhs.type.qualifiers.const && rhs is oberon_nodes.SimpleRHS && (rhs.value.is_int() || is_char_literal(rhs.value)) {
			const_decl := oberon_nodes.ConstDecl {
				identdef: oberon_nodes.IdentDef {
					name: symb.get_name()
					scope: scope
				}
				const_expr: lower_rhs_simple(rhs, updated_lhs.type, mut ctx)!
			}

			lowered_nodes << oberon_nodes.to_full_oberon_node(const_decl)
			return lowered_nodes
		}
	}

	type := to_oberon_type(updated_lhs.type)

	var_decl := oberon_nodes.VariableDecl {
		identdef: oberon_nodes.IdentDef {
			name: symb.get_name()
			scope: scope
		}
		type : type
	}

	lowered_nodes << oberon_nodes.to_full_oberon_node(var_decl)

	mut assignments := []oberon_nodes.FullOberonNode{}
	if rhs := node.value {
		assignments = lower_assign_node(updated_lhs, designator, rhs, '=', mut ctx)!
		// maybe if assignments.len == 0, don't generate var_decl
	} else if ctx.function_return_type == none {
		default_value := get_next_value_from_type(type, '')!

		mut rhs := nodes.RHS{}
		match type {
			oberon_nodes.ArrayType {
				zero_init := nodes.Initializer(nodes.RHS(nodes.SimpleRHS{value: default_value type: node.lhs.type.strip_array_layers()}))

				rhs = nodes.InitArrayNode {
					values: [zero_init]
					type: updated_lhs.type
				}
			}
			oberon_nodes.BasicType, oberon_nodes.PointerType, oberon_nodes.ProcedureType, oberon_nodes.Qualident  {
				rhs = nodes.SimpleRHS {
					value: default_value
					type: updated_lhs.type
				}
			}
			else {
				return NotImplementedError {
					declaration : 'default init for type ${type} not supported line=${ctx.line}'
				}
			}
		}

		assignments = lower_assign_node(updated_lhs, designator, rhs, '=', mut ctx)!
	}

	lowered_nodes << assignments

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

			check_malloc_unary_op_argument(process, type, ctx)!

			if is_left {
				size = lower_rhs(right_val, int_type, mut ctx)!
			} else {
				size = lower_rhs(left_val, int_type, mut ctx)!
			}
		}
		nodes.SimpleRHS {
			int_type := int_type
			size_in_bytes := lower_rhs(malloc_arg.argument, int_type, mut ctx)!

			mut left := oberon_nodes.BinaryExpression {
				value: size_in_bytes
			}

			lhs_type := to_oberon_type(type)

			mut right := oberon_nodes.BinaryExpression {
				value: get_size_func_call(lhs_type)!
			}

			size = oberon_nodes.BinaryExpression {
				operator: 'DIV'
				left: &left
				right: &right
				type: to_oberon_type(int_type)
			}
		}
		nodes.UnaryOp {
			check_malloc_unary_op_argument(malloc_arg.argument, type, ctx)!

			lhs_type := to_oberon_type(malloc_arg.argument.variable.type)
			size = get_size_func_call(lhs_type)!
		}
		else {
			return RefactorError {
				declaration: 'refactor malloc argument to be binary op or simplerhs'
			}
		}
	}

	return size
}

fn check_malloc_unary_op_argument(argument nodes.UnaryOp, lhs_var_type nodes.Type, ctx Context) ! {
	if argument.operator != 'sizeof' {
		return RefactorError {
			declaration: 'Expected sizeof or positive number in malloc argument. line=${ctx.line}'
		}
	}

	if argument.variable.type == empty_type {
		return NotImplementedError {
			declaration: 'sizeof is implemented only for basic types. ${argument} is not. line=${ctx.line}'
		}
	}

	if argument.variable.type.base_name != lhs_var_type.base_name {
		return RefactorError {
			declaration: 'sizeof argument type should matches the lhs type. line=${ctx.line}'
		}
	}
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

fn lower_enum_node(node nodes.EnumNode) ![]oberon_nodes.FullOberonNode {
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
			expr = lower_rhs(rhs, int_type, mut ctx)!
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

fn membersubscript_to_lhs_deref(node oberon_nodes.MemberSubscript) oberon_nodes.BinaryExpression {
	assert node.steps.len == 2
	assert node.steps[1].kind == oberon_nodes.AccessKind.subscript
	assert node.steps[1].expr is oberon_nodes.Expression

	mut left := oberon_nodes.BinaryExpression {
		value: node.steps[0].expr as oberon_nodes.Expression
	}

	mut right := oberon_nodes.BinaryExpression {
		value: node.steps[1].expr as oberon_nodes.Expression
	}

	variable := oberon_nodes.BinaryExpression {
		operator: '+'
		left: &left
		right: &right
	}

	return variable
}

fn memsubs_to_lhs_deref(node nodes.MemSubs) nodes.UnaryOp {
	assert node.steps.len == 2
	assert node.steps[1].kind == nodes.AccessKind.subscript
	assert node.steps[1].expr is nodes.RHS

	mut left := nodes.BinaryOp {
		value: node.steps[0].expr as nodes.RHS
	}

	mut right := nodes.BinaryOp {
		value: node.steps[1].expr as nodes.RHS
	}

	variable := nodes.BinaryOp {
		operator: '+'
		left: &left
		right: &right
		type: node.type
	}

	ans := nodes.UnaryOp {
		operator: '*'
		variable: variable
		type: node.type
	}

	return ans
}

fn lower_memsubs_pointer(node nodes.MemSubs, symb Symbol, mut ctx Context) !oberon_nodes.MemberSubscript {
	temp_base := lhs_base_memsubs_to_memsubs(node, mut ctx)!
	designator := lhs_points_to(symb, mut ctx)!

	mut desig_base := designator.base
	if desig_base is oberon_nodes.MemberSubscript {
		match desig_base.steps.len {
			1 {
				desig_base.steps << temp_base.steps[1..]
			}
			2 {
				assert desig_base.steps[1].kind == oberon_nodes.AccessKind.subscript, 'if it isn\'t, then change this'
				assert temp_base.steps[1].kind == oberon_nodes.AccessKind.subscript, 'if it isn\'t, then change this also'
				assert temp_base.steps.len == 2, 'if it isn\'t, then change this also also'

				subs_original := desig_base.steps[1].expr as oberon_nodes.Expression
				subs_points_to := temp_base.steps[1].expr as oberon_nodes.Expression

				if subs_original is oberon_nodes.SimpleExpression &&
					(subs_original.value.is_int() || is_char_literal(subs_original.value)) &&
				 	subs_points_to is oberon_nodes.SimpleExpression &&
					(subs_points_to.value.is_int() || is_char_literal(subs_points_to.value)) {

					mut sum := 0
					if subs_original.value.is_int() {
						sum += subs_original.value.int()
					} else if is_char_literal(subs_original.value) {
						sum += int(subs_original.value[1])
					}

					if subs_points_to.value.is_int() {
						sum += subs_points_to.value.int()
					} else if is_char_literal(subs_points_to.value) {
						sum += int(subs_points_to.value[1])
					}

					desig_base.steps[1].expr = oberon_nodes.Expression(oberon_nodes.SimpleExpression {
						value: sum.str()
					})
				} else {
					list := [subs_original, subs_points_to]
					bin_expr := simple_to_binary_expression(list)
					desig_base.steps[1].expr = oberon_nodes.Expression(bin_expr)
				}
			}
			else {
				return NotImplementedError {
					declaration: 'Have not thought about a case for this. line=${ctx.line}'
				}
			}
		}
	} else {
		return NotImplementedError {
			declaration: 'Have not thought about a case for this also. line=${ctx.line}'
		}
	}

	return desig_base as oberon_nodes.MemberSubscript
}

fn to_designator(mut node nodes.LHS, mut ctx Context) !oberon_nodes.Designator {
	if node.deref_level != 0 {
		println('To Designator ${node}')
	}

	mut base := oberon_nodes.DesignatorBase{}
	mut symbol := Symbol{}
	match node.base {
		string {
			symbol = ctx.find_symbol(node.base) or { panic('assignment with non-declared var line=${ctx.line}') }
			base = oberon_nodes.Qualident {
				name: node.base
			}
		}
		nodes.MemSubs {
			mut success := false

			memsubs_base := node.base.steps[0].expr as nodes.RHS as nodes.SimpleRHS
			if memsubs_base.type.is_pointer() {
				symb := ctx.find_symbol(memsubs_base.value) or {panic('')}
				if pd := symb.get_pointer_data() {
					mut desig_memsubs_base := oberon_nodes.MemberSubscript{}

					if pd.target.size() == 1 {
						desig_memsubs_base = lower_memsubs_pointer(node.base, symb, mut ctx)!
						base = desig_memsubs_base
						success = true
					}
				} else { // change this?
					unary_op := memsubs_to_lhs_deref(node.base)
					unary_op_var := unary_op.variable as nodes.BinaryOp

					if node.deref_level != 0 {
						return NotImplementedError {
							declaration: 'complex type in lhs not tested ${ctx.line}'
						}
					}

					ptr_layer := nodes.Layer {
						layer_type: nodes.PointerLayer{}
					}
					updated_type := nodes.Type {
						...node.type
						layers: [ptr_layer]
					}

					node = nodes.LHS {
						base: unary_op_var
						type: updated_type
						deref_level: 1
					}

					return to_designator(mut node, mut ctx)!
				}
			}

			if !success {
				base = lhs_base_memsubs_to_memsubs(node.base, mut ctx)!
			}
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

fn adjust_pointer_arithmetic(binary_expression oberon_nodes.BinaryExpression, const_size_name string) oberon_nodes.BinaryExpression {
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

fn get_size_func_call(type oberon_nodes.Type) !oberon_nodes.FunctionCall {
	if type !is oberon_nodes.BasicType && type !is oberon_nodes.Qualident {
		return NotImplementedError {
			declaration : 'SIZE of non basic type not supported: ${type}'
		}
	}

	mut name := ''
	if type is oberon_nodes.BasicType {
		name = type.write()
	} else if type is oberon_nodes.Qualident {
		name = type.name
	} else {
		return NotImplementedError {
			declaration: 'SIZE (likely from sizeof) on unsupported type'
		}
	}

	param := oberon_nodes.CallParameter {
		argument: oberon_nodes.SimpleExpression {
			value: name
		}
	}

	size_func := oberon_nodes.FunctionCall {
		name: oberon_nodes.Qualident {
			name: 'SIZE'
		}
		params: [param]
	}

	return size_func
}

fn pointer_arithmetic_const(type nodes.Type, mut ctx Context) !oberon_nodes.FullOberonNode {
	mut oberon_type := oberon_nodes.Type{}
	if type.category == nodes.Category.primitive {
		oberon_type = mp[type.base_name]
	} else {
		return NotImplementedError {
			declaration : 'pointer arithmetic on non primitive type not supported'
		}
	}
	if type.base_name == '' {
		return panic('error in pointer arithmetic const, received empty type')
	}

	size_func := get_size_func_call(oberon_type)!

	const_decl := oberon_nodes.ConstDecl {
		identdef: oberon_nodes.IdentDef {
			name: '${type.base_name}Size'
		}
		const_expr: size_func
	}

	return oberon_nodes.to_full_oberon_node(const_decl, 'pointer arithmetic constant: line=${ctx.line}')
}

// this method is probably not necessary
fn deref_assignment_rhs(rhs nodes.RHS, expected_type nodes.Type, mut ctx Context) !([]oberon_nodes.FullOberonNode, oberon_nodes.Expression) {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	mut expression := oberon_nodes.Expression{}
	match rhs {
		nodes.BinaryOp {
			binary_expression, side_effects := binary_op_to_binary_expression(rhs, expected_type, mut ctx)!
			for side_effect in side_effects {
				expr := side_effect.expression
				if side_effect.position == 'pre' {
					lowered_nodes << expr
				} else {
					return NotImplementedError {
						declaration : 'unknown: side effects in pointer dereference: line=${ctx.line}'
					}
				}
			}
			expression = binary_expression
		}
		nodes.UnaryOp {
			if rhs.operator == '-' {
				expression = lower_rhs(rhs, expected_type, mut ctx)!
			} else if rhs.operator == '*' {
				println('yes I am (both) ${rhs}')
				if rhs.variable is nodes.SimpleRHS {
					if rhs_symb := ctx.find_symbol(rhs.variable.value) {
						if pd := rhs_symb.pointer_data {
							if pd.target.size() == 1 {
								expression = get_rhs_points_to(rhs_symb, expected_type, rhs.type, mut ctx)! // supposed to be expected_lhs_type
								return lowered_nodes, expression
							}
						}
					}
				}

				deref_expr := lower_rhs(rhs.variable, empty_type, mut ctx)!
				setup, symb := rhs_dereference_setup(deref_expr, rhs.variable.type, 'temp', mut ctx)!
				lowered_nodes << setup

				expression = oberon_nodes.SimpleExpression {
					value: symb.get_name()
				}

				ctx.remove_symbol(symb)! // how to reuse previously declared temp var?

			} else if rhs.operator == '&' {
				return NotImplementedError {
					declaration : 'unary op (&) in pointer dereference. line=${ctx.line}'
				}
			} else {
				return NotImplementedError {
					declaration : 'unary op in pointer dereference. line=${ctx.line}'
				}
			}
		}
		nodes.MemSubs {
			expr, nodes := lower_rhs_memsubs(rhs, expected_type, mut ctx)!
			lowered_nodes << nodes
			expression = expr
		}
		nodes.InitArrayNode, nodes.Conditional {
			panic('unknown: rhs in pointer dereference')
		}
		else {
			expression = lower_rhs(rhs, expected_type, mut ctx)!
		}
	}

	return lowered_nodes, expression
}

fn get_rhs_points_to(rhs_symb Symbol, expected_lhs_type nodes.Type, rhs_type nodes.Type, mut ctx Context) !oberon_nodes.Expression {
	// log.debug('${ctx.line}:${ctx.column} attempting rhs points to')
	rhs_desig := lhs_points_to(rhs_symb, mut ctx)!

	mut expression := oberon_nodes.Expression{}
	match rhs_desig.base {
		oberon_nodes.Qualident {
			expression = oberon_nodes.SimpleExpression{
				value: rhs_desig.base.name
			}
		}
		oberon_nodes.MemberSubscript {
			expression = rhs_desig.base
		}
		oberon_nodes.BinaryExpression {
			expression = rhs_desig.base
		}
	}

	expression.cast = get_cast_type(rhs_type, expected_lhs_type)

	return expression
}

// REFACTOR PLEASE :D
fn lhs_points_to(symb Symbol, mut ctx Context) !oberon_nodes.Designator {
	// log.debug('${ctx.line}:${ctx.column} lhs points to for symbol ${symb}')
	pd := symb.pointer_data or {panic('hellooo')}
	assert pd.target.size() == 1

	mut idx := pd.target.pick()!
	mut obj := Object{}

	mut is_memsubs := false
	mut desig_base := oberon_nodes.MemberSubscript{}

	mut other_steps := []oberon_nodes.MemSubsAccess{}
	mut current_pd := pd

	mut designator := oberon_nodes.Designator{}
	for {
		obj = ctx.points_to.object_map[idx]

		match obj {
			Symbol {
				if obj.pointer_data == none {
					break
				}
				po_data := obj.pointer_data or {panic('')} // if an array pointing to the heap is aliased
				if pd.target.size() != 1 {
					return NotImplementedError {
						declaration: 'I don\'t want to describe this now. line=${ctx.line}'
					}
				}
				index := po_data.target.pick()!
				object := ctx.points_to.object_map[index]
				if object is NonPrimitiveObject && object.kind == ObjectKind.heap {
					break
				}

				off := current_pd.get_offset()
				if off is oberon_nodes.SimpleExpression && off != oberon_nodes.SimpleExpression{value:'0'} {
					return RefactorError {
						declaration: 'pointer arithmetic for this variable is not supported before assignment: line=${ctx.line}'
					}
				}
			}
			NonPrimitiveObject {
				if obj.kind == ObjectKind.heap {
					break
				}
				memsubs := obj.value or {
					if obj.kind == ObjectKind.stack {
						break
					}
					return NotImplementedError {
						declaration: 'not implmented points to assignment: line=${ctx.line}'
					}
				}

				off := current_pd.get_offset()
				if off is oberon_nodes.SimpleExpression && off.value != '0' {
					mut new_steps := memsubs.steps.clone() // maybe no need to clone
					if new_steps.last().kind != oberon_nodes.AccessKind.subscript {
						return RefactorError {
							declaration: 'i beleive there is undefined arithmetic on variable "${symb.get_name()}" leading up to line=${ctx.line}'
						}
					}
					new_steps.last().expr = oberon_nodes.Expression(off)
					desig_base = oberon_nodes.MemberSubscript {
						steps: new_steps
					}
				} else {
					desig_base = memsubs
				}

				is_memsubs = true

				base := memsubs.steps[0]
				assert base.expr is oberon_nodes.SimpleExpression
				base_expr := base.expr as oberon_nodes.SimpleExpression

				if symbol := ctx.find_symbol(base_expr.value) {
					if pd2 := symbol.pointer_data {
						if pd2.target.size() == 1 {
							current_pd = pd2
							other_steps << memsubs.steps[1..] // maybe
							idx = pd2.target.pick()!
						}
					} else {
						break
					}
				} else {
					break
				}

				if pd.offset.get_literal_offset() != 0 { // for memsubs
					return RefactorError {
						declaration: 'pointer arithmetic for this variable is not supported before assignment: line=${ctx.line}'
					}
				}
			}
		}
	}

	if obj is Symbol {
		if is_memsubs {
			// offset := pd.get_offset() // pointer arithmetic on this is not allowed. Hopefully correclty
			// assert (offset is oberon_nodes.SimpleExpression && offset == oberon_nodes.SimpleExpression{value:'0'}) // idk if this is correct

			off := current_pd.get_offset()
			if off !is oberon_nodes.SimpleExpression || (off is oberon_nodes.SimpleExpression && off.value != '0') {
				access := oberon_nodes.MemSubsAccess {
					kind: oberon_nodes.AccessKind.subscript
					expr: off
				}

				desig_base.steps.insert(1, access)
			}

			desig_base.steps[0].expr = oberon_nodes.Expression(oberon_nodes.SimpleExpression {
				value: obj.get_name()
			})
			designator = oberon_nodes.Designator {
				base: desig_base
			}
			println('case 1 ${designator}')
		} else {
			base := oberon_nodes.MemSubsAccess {
				kind: oberon_nodes.AccessKind.base
				expr: oberon_nodes.SimpleExpression {
					value: obj.get_name()
				}
			}

			mut steps := []oberon_nodes.MemSubsAccess{}
			steps << base

			offset := pd.get_offset()
			if obj.is_arr || (offset is oberon_nodes.SimpleExpression && offset.value != '0') {
				subscript := oberon_nodes.MemSubsAccess {
					kind: oberon_nodes.AccessKind.subscript
					expr: offset
				}
				steps << subscript
			}

			designator_base := oberon_nodes.MemberSubscript {
				steps: steps
			}

			designator = oberon_nodes.Designator {
				base: designator_base
			}

			println('case 2 ${designator}')
		}
	} else if obj is NonPrimitiveObject {
		if memsubs := obj.value { // stack object?
			offset := pd.get_offset()

			// memsubs.steps << other_steps
			desig_base.steps << other_steps
			designator = oberon_nodes.Designator {
				base: desig_base // memsubs
			}
			println('case 3 ${designator}')
		} else { // heap object?
			if obj.kind == ObjectKind.stack { // for function param with VAR
				designator = oberon_nodes.Designator {
					base: oberon_nodes.Qualident {
						name: symb.get_name()
					}
					symbol_name: symb.get_name()
				}
				return designator
			}

			index_access := oberon_nodes.MemSubsAccess {
				kind: oberon_nodes.AccessKind.subscript
				expr: pd.get_offset()
			}

			if desig_base == oberon_nodes.MemberSubscript{} {
				base := oberon_nodes.MemSubsAccess {
					kind: oberon_nodes.AccessKind.base
					expr: oberon_nodes.SimpleExpression {
						value: symb.get_name()
					}
				}
				desig_base = oberon_nodes.MemberSubscript {
					steps: [base, index_access]
				}
			} else {
				desig_base.steps.insert(1, index_access)
			}

			designator = oberon_nodes.Designator {
				base: desig_base
			}
			println('case 4 ${designator}')
		}
	}

	return designator
}

fn rhs_pointer_arithmetic_setup(type nodes.Type, expr oberon_nodes.BinaryExpression, mut ctx Context) !(oberon_nodes.FullOberonNode, oberon_nodes.BinaryExpression) {
	type_size_node := pointer_arithmetic_const(type, mut ctx)!

	type_size_const := type_size_node.oberon_node as oberon_nodes.ConstDecl
	adjusted_target := adjust_pointer_arithmetic(expr, type_size_const.identdef.name)

	return oberon_nodes.to_full_oberon_node(type_size_const, 'pointer arithmetic const') ,adjusted_target
}

fn rhs_dereference_setup(deref_expr oberon_nodes.Expression, rhs_type nodes.Type, temp_var_name string, mut ctx Context) !([]oberon_nodes.FullOberonNode, &Symbol) {
	mut setup := []oberon_nodes.FullOberonNode{}

	mut node := deref_expr
	if deref_expr is oberon_nodes.BinaryExpression {
		println('yes I am (righto) ${deref_expr}')
		p_arithmetic_constant, adjusted_expr := rhs_pointer_arithmetic_setup(rhs_type, deref_expr, mut ctx)!
		setup << p_arithmetic_constant
		node = adjusted_expr
	}

	from := oberon_nodes.CallParameter {
		argument: node
	}

	rhs_base_type := rhs_type.strip_layer()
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

	return setup, symb
}

fn simplify_rhs(rhs nodes.RHS, lhs nodes.LHS, designator oberon_nodes.Designator, operator string, ctx Context) !nodes.BinaryOp {
	mut val := nodes.RHS{}
	match lhs.base {
		string {
			val = nodes.SimpleRHS {
				value: designator.symbol_name
				type: lhs.type
			}
		}
		nodes.MemSubs {
			val = lhs.base
		}
		nodes.BinaryOp { // eg. *(arr + i) *= factor;
			assert lhs.deref_level > 0

			val = nodes.UnaryOp {
				operator: '*'
				variable: lhs.base
				type: lhs.type
			}
		}
	}
	left := nodes.BinaryOp {
		value: val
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

	updated_rhs := nodes.BinaryOp {
		operator: operator[..operator.len - 1]
		left: &left
		right: &right
		type: rhs.type
	}

	return updated_rhs
}

fn compound_pointer_arithmetic(rhs nodes.RHS, designator oberon_nodes.Designator, expected_type nodes.Type, operator string, mut ctx Context) !bool {
	mut points_to := false

	stripped_type := expected_type.strip_layer()
	if stripped_type.is_pointer() {
		return NotImplementedError {
			declaration: 'double pointer arithmetic not allowed yet: line=${ctx.line}'
		}
	}

	match rhs {
		nodes.SimpleRHS {
			if !(rhs.value.is_int() || is_char_literal(rhs.value)) {
				return RefactorError{
					declaration: 'non-constant pointer arithmetic is not supported: ${ctx.line}'
				}
			}

		 	if designator.base is oberon_nodes.Qualident {
				mut symb := ctx.find_symbol(designator.base.name) or {panic('lhs variable should exist: line=${ctx.line}')}
				// mut pointer_data := symb.get_or_create_pointer_data()
				if pointer_data := symb.get_pointer_data() {
					if pointer_data.target.size() == 1 {
						mut expr := lower_rhs_simple(rhs, int_type, mut ctx)!
						if operator == '-=' {
							expr = arithmetic_not(expr)
						}
						pointer_data.arithmetic(expr)
						points_to = true
					}
				}
			}
		}
		nodes.UnaryOp, nodes.FuncCall, nodes.MemSubs, nodes.BinaryOp {
			return RefactorError {
				declaration: 'please refactor pointer arithmetic: ${ctx.line}'
			}
		}
		else { // InitArrayNode, Conditional
			println('not supported ${ctx.line}')
		}
	}

	return points_to
}

fn system_put(designator oberon_nodes.Designator, expected_type nodes.Type, expression oberon_nodes.Expression, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	target_argument := match designator.base {
		oberon_nodes.MemberSubscript {
			oberon_nodes.Expression(designator.base)
		}
		oberon_nodes.BinaryExpression {
			println('yes I am (left) ${expression}')
			p_arithmetic_constant, adjusted_expr := rhs_pointer_arithmetic_setup(expected_type, designator.base, mut ctx)!
			lowered_nodes << p_arithmetic_constant
			adjusted_expr
		}
		oberon_nodes.Qualident {
			assert designator.base.module_name == none, 'lower dereference assignment deref target has module name'

			oberon_nodes.SimpleExpression {
				value: designator.base.name
			}
		}
	}

	target := oberon_nodes.CallParameter {
		argument: target_argument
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

fn lower_assign_node(lhs nodes.LHS, existing_designator oberon_nodes.Designator, rhs nodes.RHS, operator string, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut assignments := []oberon_nodes.FullOberonNode{}

	is_compound := compound_assignment_operators[operator] == 1
	is_bad_code := is_compound && (rhs is nodes.BinaryOp || rhs is nodes.Conditional)
	if is_bad_code {
		return RefactorError {
			declaration : 'please refactor this ${ctx.line}'
		}
	}

	if is_compound && lhs.type.is_pointer() && (operator == '+=' || operator == '-=') {
		done := compound_pointer_arithmetic(rhs, existing_designator, lhs.type, operator, mut ctx)!
		if done {
			return assignments
		}
	}

	mut updated_rhs := rhs
	if is_compound {
		updated_rhs = simplify_rhs(rhs, lhs, existing_designator, operator, ctx)!
	}
	if rhs is nodes.MemSubs { // is this needed with below memsubs handling?
		base := rhs.steps[0].expr as nodes.RHS as nodes.SimpleRHS
		rhs_symb := ctx.find_symbol(base.value) or {panic('')}
		if rhs_symb.get_pointer_data() == none { // for function param
			updated_rhs = memsubs_to_lhs_deref(rhs)
		}
	}
	// if we have += or -= we can do INC, DEC. Do this later

	mut expected_type := lhs.type
	mut designator := existing_designator

	if designator.deref_level > 0 {
		for i in 0 .. designator.deref_level {
			assert (expected_type.layers.len > 0 && expected_type.layers[0].layer_type is nodes.PointerLayer)
			expected_type = expected_type.strip_layer()
		}

		if expected_type.base_name == 'void' || expected_type != updated_rhs.type {
			return NotImplementedError {
				declaration : 'cannot assign "${updated_rhs.type}" to "${expected_type}"'
			}
		}

		mut updated := false

		if designator.base is oberon_nodes.Qualident { // lhs points-to
			symb := ctx.find_symbol(designator.base.name) or {panic('chka')}
			if pd := symb.pointer_data { 	// int *test = &person.value;
				if pd.target.size() == 1 {
					designator = lhs_points_to(symb, mut ctx)!
					updated = true
				}
			}
		} else if lhs.base is nodes.BinaryOp { // eg. *(ptr + 1) = g;
			success, expression := pointer_arithmetic_dereference_to_array_subscript_access(lhs.base, empty_type, mut ctx)!

			if success {
				designator = oberon_nodes.Designator {
					base: expression
				}
				updated = true
			}
		}

		if !updated {
			nodes, expression := deref_assignment_rhs(updated_rhs, expected_type, mut ctx)!
			assignments << nodes

			assignments << system_put(designator, expected_type, expression, mut ctx)!
			return assignments
		}
	}
	// This is not used -> for the problem mentioned below I am converting memsubs to binaryOp with deref level 1 (handled above)
// 	if designator.base is oberon_nodes.MemberSubscript { // this is for aliasing a ptr that doesn't point to anything. is this the correct place for this?
// 		binary_op := membersubscript_to_lhs_deref(designator.base)
//
// 		memsubs_base := designator.base.steps[0].expr as oberon_nodes.Expression as oberon_nodes.SimpleExpression
// 		symbol := ctx.find_symbol(memsubs_base.value) or {panic('')}
//
// 		if symbol.get_pointer_data() == none {
// 			nodes, expression := deref_assignment_rhs(updated_rhs, expected_type, mut ctx)!
// 			assignments << nodes
//
// 			designator = oberon_nodes.Designator {
// 				base: binary_op
// 			}
//
// 			assignments << system_put(designator, expected_type, expression, mut ctx)!
// 			return assignments
// 		}
// 	}

	if updated_rhs is nodes.InitArrayNode { // eg. arr = {1, 2, 3, 4};
		println('going here ${updated_rhs}')
		assert operator == '=', 'init array node operator is not ='
		assignments << handle_init_node(designator, expected_type, updated_rhs, mut ctx)!
		println('assignments are ${assignments}')
	} else if updated_rhs is nodes.BinaryOp {
		println('hello 2')
		if str := updated_rhs.operator {
			if str == '=' {
				ctx.set_stop_reason(StopReason.not_implemented, 'eg. a = t = 6; Need to lower to 1+ assign nodes ${ctx.line}')
			}
		}
		// eg. (j++ == 5) ??? for switch condition

		// eg. a = t + 6; total = total * j++
		mut binary_expression, side_effects := binary_op_to_binary_expression(updated_rhs, expected_type, mut ctx)!

		op := binary_expression.operator or {panic('binary op should have operator')}
		if expected_type.is_pointer() && (op == '+' || op == '-') {
			nodes, adjusted_expr := rhs_pointer_arithmetic_setup(updated_rhs.type, binary_expression, mut ctx)!
			binary_expression = adjusted_expr
			assignments << nodes
		}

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
		stmts := lower_conditional(lhs, designator, updated_rhs, mut ctx)!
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
	} else if updated_rhs is nodes.UnaryOp && updated_rhs.operator == '&' && expected_type.is_primitive_pointer() && updated_rhs.variable.type.category == nodes.Category.primitive && updated_rhs.variable is nodes.MemSubs && updated_rhs.variable.steps[0].expr is nodes.RHS && updated_rhs.variable.steps[0].expr.type.category == nodes.Category.struct && updated_rhs.variable.steps.last().kind == nodes.AccessKind.subscript {
		// eg. int *p4 = &container.node->reference[1] ; container.node->reference = &container.node->reference[0];
		mut var := nodes.RHS{}
		var = updated_rhs.variable

		subs := updated_rhs.variable.steps.pop()
		if subs.expr is nodes.SimpleRHS && subs.expr.value != '0' {
			mut left := nodes.BinaryOp {
				value: updated_rhs.variable
			}
			mut right := nodes.BinaryOp {
				value: subs.expr
			}
			var = nodes.BinaryOp {
				operator: '+'
				left: &left
				right: &right
			}
		}

		mut expression := lower_rhs(var, expected_type, mut ctx)!
		if expression is oberon_nodes.BinaryExpression {
			nodes, adjusted_expr := rhs_pointer_arithmetic_setup(updated_rhs.variable.type, expression, mut ctx)!
			expression = adjusted_expr
			assignments << nodes
		}
		assignment := oberon_nodes.Assignment {
			designator: designator
			expression: expression
		}
		assignments << oberon_nodes.to_full_oberon_node(assignment)
	} else if expected_type.is_struct_pointer() && updated_rhs is nodes.UnaryOp && updated_rhs.operator == '&' && designator.base is oberon_nodes.MemberSubscript { // this is not correct becasue struct pointer in struct is array of pointers to struct which does not exist
		// eg. container.node = &nodes[0]; => container.node^ := nodes[0];
		expression := lower_rhs(updated_rhs.variable, expected_type, mut ctx)!
		assignment := oberon_nodes.Assignment {
			designator: oberon_nodes.Designator {
				...designator
				deref_level: 1
			}
			expression: expression
		}
		assignments << oberon_nodes.to_full_oberon_node(assignment)
	} else if updated_rhs is nodes.UnaryOp && updated_rhs.operator == '*' && lhs.type.category == nodes.Category.primitive && !expected_type.is_pointer() { // int p = *d;
		assignments << rhs_dereference_to_lhs_primitive(updated_rhs, lhs, designator, mut ctx)!
	} else if updated_rhs is nodes.MemSubs {
		expr, nodes := lower_rhs_memsubs(updated_rhs, expected_type, mut ctx)!
		assignments << nodes

		assignment := oberon_nodes.Assignment {
			designator: designator
			expression: expr
		}

		assignments << oberon_nodes.to_full_oberon_node(assignment)
	}

	if assignments.len > 0 {
		return assignments
	}

	if designator.base is oberon_nodes.Qualident {
		scope := ctx.variable_scope(expected_type)
		mut symb := ctx.find_symbol(designator.base.name) or {panic('panic!!!')}

		lowered := handle_special_rhs(updated_rhs, lhs, designator, scope, mut symb, mut ctx)!
		if lowered.len > 0 {
			assignments << lowered
			return assignments
		}

		if expected_type.is_pointer() { // rhs points-to
			points_to := attempt_points_to(updated_rhs, mut symb, mut ctx)!

			if points_to {
				return assignments
			}
		}
	}

	println('hello 5')
	expression := lower_rhs(updated_rhs, expected_type, mut ctx)!

	if expected_type.is_struct_pointer() {
		n := heap_init(designator, oberon_nodes.SimpleExpression{value:'0'})
		assignments << oberon_nodes.to_full_oberon_node(n)
	}

	assignment := oberon_nodes.Assignment {
		designator: designator
		expression: expression
	}

	assignments << oberon_nodes.to_full_oberon_node(assignment)

	return assignments
}

fn lower_rhs_memsubs(updated_rhs nodes.MemSubs, expected_type nodes.Type, mut ctx Context) !(oberon_nodes.Expression, []oberon_nodes.FullOberonNode) {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}
	mut success := false // repetition from to_designator

	mut expression := oberon_nodes.Expression{}

	mut desig_base := oberon_nodes.MemberSubscript{}
	println('here ${updated_rhs}')
	memsubs_base := updated_rhs.steps[0].expr as nodes.RHS as nodes.SimpleRHS
	println('or')
	if memsubs_base.type.is_pointer() {
		symb := ctx.find_symbol(memsubs_base.value) or {panic('')}
		if pd := symb.get_pointer_data() {
			if pd.target.size() == 1 {
				desig_base = lower_memsubs_pointer(updated_rhs, symb, mut ctx)!
				desig_base.cast = get_cast_type(updated_rhs.type, expected_type)

				expression = desig_base
				success = true
			}
		} else {
			m := lhs_base_memsubs_to_memsubs(updated_rhs, mut ctx)!
			binary_op := membersubscript_to_lhs_deref(m)

			setup, sym := rhs_dereference_setup(binary_op, updated_rhs.type, 'temp', mut ctx)!
			lowered_nodes << setup

			expression = oberon_nodes.SimpleExpression {
				value: sym.get_name()
			}

			return expression, lowered_nodes
		}

		println('orOR ${desig_base}')
		memsubs_base_two := desig_base.steps[0].expr as oberon_nodes.Expression as oberon_nodes.SimpleExpression
		println('orORHere')
		symbol := ctx.find_symbol(memsubs_base_two.value) or {panic('')}
		if symbol.get_pointer_data() == none {
			binary_op := membersubscript_to_lhs_deref(desig_base)

			setup, sym := rhs_dereference_setup(binary_op, updated_rhs.type, 'temp', mut ctx)!
			lowered_nodes << setup

			expression = oberon_nodes.SimpleExpression {
				value: sym.get_name()
			}
		}
	}

	if !success {
		mut memsubs := lhs_base_memsubs_to_memsubs(updated_rhs, mut ctx)!
		memsubs.cast = get_cast_type(updated_rhs.type, expected_type)
		expression = memsubs
	}

	return expression, lowered_nodes
}

// i think this pretty much covers rhs dereferencing with 1 pointer
fn rhs_dereference_to_lhs_primitive(updated_rhs nodes.UnaryOp, lhs nodes.LHS, designator oberon_nodes.Designator, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut assignments := []oberon_nodes.FullOberonNode{}

	if updated_rhs.variable is nodes.SimpleRHS {
		if rhs_symb := ctx.find_symbol(updated_rhs.variable.value) {
			if pd := rhs_symb.pointer_data {
				if pd.target.size() == 1 {
					var_decl := oberon_nodes.VariableDecl {
						identdef: oberon_nodes.IdentDef {
							name: designator.symbol_name
							// scope: scope
						}
						type : to_oberon_type(lhs.type)
					}
					assignments << oberon_nodes.to_full_oberon_node(var_decl)

					expression := get_rhs_points_to(rhs_symb, lhs.type, updated_rhs.type, mut ctx)!
					assignment := oberon_nodes.Assignment {
						designator: designator
						expression: expression
					}
					assignments << oberon_nodes.to_full_oberon_node(assignment, 'points-to: points to dereference (var decl)')

					return assignments
				}
			}
		}
	} else if updated_rhs.variable is nodes.BinaryOp { // eg. g = *(ptr + 1);
		success, expression := pointer_arithmetic_dereference_to_array_subscript_access(updated_rhs.variable, lhs.type, mut ctx)!

		if success {
			assignment := oberon_nodes.Assignment {
				designator: designator
				expression: expression
			}
			assignments << oberon_nodes.to_full_oberon_node(assignment)
			return assignments
		}
	}

	deref_expr := lower_rhs(updated_rhs.variable, empty_type, mut ctx)!
	setup, sym := rhs_dereference_setup(deref_expr, updated_rhs.variable.type, 'temp', mut ctx)!
	assignments << setup

	expression := nodes.SimpleRHS {
		value: sym.get_name()
	}

	assignments << lower_assign_node(lhs, designator, expression, '=', mut ctx)!

	ctx.remove_symbol(sym)!

	return assignments
}

fn attempt_points_to(updated_rhs nodes.RHS, mut symb Symbol, mut ctx Context) !bool {
	mut points_to := false

	if updated_rhs is nodes.UnaryOp && updated_rhs.operator == '&' && updated_rhs.variable is nodes.SimpleRHS { // if updated_rhs is UnaryOp-& then check variable. If SimpleRHS && notPointer, look up in symbol with name; (if simple && pointer do above)?
		points_to = true
		if updated_rhs.variable.type.is_pointer() {
			println('not supported')
			points_to = false
		}
		pointee_symb := ctx.find_symbol(updated_rhs.variable.value) or {panic('1. rhs variable "${updated_rhs.variable.value}" should exist: line=${ctx.line}')}
		mut pointer_data := symb.get_or_create_pointer_data()
		ctx.set_pointee(mut pointer_data, pointee_symb)!
	} else if updated_rhs is nodes.SimpleRHS && updated_rhs.type.is_pointer() { // if updated_rhs is simpleRHS && type is pointer, then look up in symbols to get object that updated_rhs points to
		points_to = true
		pointee_symb := ctx.find_symbol(updated_rhs.value) or {panic('2. rhs variable "${updated_rhs.value}" should exist: line=${ctx.line}')}
		mut pointer_data := symb.get_or_create_pointer_data()
		ctx.set_pointee(mut pointer_data, pointee_symb)!
	} else if updated_rhs is nodes.SimpleRHS && updated_rhs.type.is_array() { // to much repetition
		points_to = true
		pointee_symb := ctx.find_symbol(updated_rhs.value) or {panic('3. rhs variable "${updated_rhs.value}" should exist: line=${ctx.line}')}
		mut pointer_data := symb.get_or_create_pointer_data()
		ctx.set_pointee(mut pointer_data, pointee_symb)!
	} else if updated_rhs is nodes.FuncCall && updated_rhs.type.is_pointer() { // if it is funcall i.e. function that returns pointer ...
		// return NotImplementedError {
			// declaration: 'funccall not handled here'
		// }
	} else if updated_rhs is nodes.UnaryOp && updated_rhs.operator == '&' && updated_rhs.variable is nodes.MemSubs && !(updated_rhs.variable.type.category == nodes.Category.primitive && updated_rhs.variable.steps.last().kind == nodes.AccessKind.subscript) {
		println('what is this? ${updated_rhs}')	// eg. &container.node->value; &container.value; nodes[2].value
		points_to = true
		pointee_symb := &NonPrimitiveObject {
			// kind: // find out by looking at whether what it points to is in the Symbol list?
			value: lhs_base_memsubs_to_memsubs(updated_rhs.variable, mut ctx)!
			size: oberon_nodes.SimpleExpression {
				value: '1'
			}
		}
		mut pointer_data := symb.get_or_create_pointer_data()
		ctx.set_pointee(mut pointer_data, pointee_symb)!
	} else if updated_rhs is nodes.UnaryOp && updated_rhs.operator == '&' && updated_rhs.variable is nodes.MemSubs {
		base := updated_rhs.variable.steps[0].expr as nodes.RHS
		if base.type.is_array() {
			points_to = true // eg. &arr[2]
			pointee_symb := &NonPrimitiveObject {
				kind: ObjectKind.stack
				value: lhs_base_memsubs_to_memsubs(updated_rhs.variable, mut ctx)!
			}
			mut pointer_data := symb.get_or_create_pointer_data()
			ctx.set_pointee(mut pointer_data, pointee_symb)!
		}
	}

	return points_to
}

fn handle_init_node(designator oberon_nodes.Designator, expected_type nodes.Type, updated_rhs nodes.InitArrayNode, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	assert expected_type.is_array()
	if updated_rhs.values.len == 0 {
		return []
	}

	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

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

	array_base_type := expected_type.strip_array_layers()
	oberon_type := to_oberon_type(array_base_type)
	default_value := get_next_value_from_type(oberon_type, '')!
	zero_init := nodes.Initializer(nodes.RHS(nodes.SimpleRHS{value: default_value type: array_base_type})) // maybe this is too verbose, there are not many other options

	mut dims := []int{}
	for idx in extract_indices(expected_type) {
		dims << idx.int()
	}

	mut init_assignments := []oberon_nodes.Assignment{}
	if updated_rhs.values.len == 1 && updated_rhs.values[0] == zero_init {
		log.info('this one ${updated_rhs}')
		init_assignments << lower_init_array_node(dims, 0, array_base, nodes.InitArrayNode{}, array_base_type, mut ctx)!
	} else {
		log.info('No, this one ${updated_rhs}')
		init_assignments << lower_init_array_node(dims, 0, array_base, updated_rhs, array_base_type, mut ctx)!
	}

	for init_assign in init_assignments {
    	lowered_nodes << oberon_nodes.to_full_oberon_node(init_assign)
	}

	return lowered_nodes
}

fn pointer_arithmetic_dereference_to_array_subscript_access(arithmetic_dereference nodes.BinaryOp, expected_type nodes.Type, mut ctx Context) !(bool, oberon_nodes.MemberSubscript) {
	left := arithmetic_dereference.left or {panic('')}
	right := arithmetic_dereference.right or {panic('')}

	if left.value == none || right.value == none {
		return RefactorError {
			declaration: 'this type of pointer arithmetic dereference is not supported line=${ctx.line}'
		}
	}
	left_val := left.value or {panic('')}
	right_val := right.value or {panic('')}

	mut pointer := nodes.RHS{}
	mut index := nodes.RHS{}

	if left_val.type.is_pointer() {
		pointer = left_val
		index = right_val
	} else if right_val.type.is_pointer() {
		pointer = right_val
		index = left_val
	} else {
		panic('pointer arithmetic dereference with no pointer :) line=${ctx.line}')
	}

	mut pointer_var := oberon_nodes.Expression{}
	mut subs_index := lower_rhs(index, int_type, mut ctx)!
	mut memsubs := oberon_nodes.MemberSubscript{}
	mut success := true

	if pointer is nodes.SimpleRHS {
		mut symb := ctx.find_symbol(pointer.value) or {panic('should be symbol')}
		if pd := symb.pointer_data {
			if pd.target.size() == 1 {
				pointer_var = get_rhs_points_to(symb, empty_type, empty_type, mut ctx)!

				offset := pd.get_offset()
				if !(offset is oberon_nodes.SimpleExpression && offset.value == '0') {
					subs_index = simple_to_binary_expression([offset, subs_index])
				}

				if pointer_var is oberon_nodes.MemberSubscript {
					if pointer_var.steps.last().kind != oberon_nodes.AccessKind.subscript { // repetition
						return RefactorError {
							declaration: 'i beleive there is undefined arithmetic on variable "${symb.get_name()}" leading up to line=${ctx.line}'
						}
					}
					pointer_var.steps.last().expr = subs_index
					memsubs = pointer_var
				} else {
					return NotImplementedError {
						declaration: 'not sure if this error is possible'
					}
				}
			} else {
				base := oberon_nodes.MemSubsAccess {
					kind: oberon_nodes.AccessKind.base
					expr: lower_rhs(pointer, empty_type, mut ctx)!
				}

				subscript := oberon_nodes.MemSubsAccess {
					kind: oberon_nodes.AccessKind.subscript
					expr: subs_index
				}

				memsubs = oberon_nodes.MemberSubscript {
					steps: [base, subscript]
				}
			}
		} else {
			println('noooo ${symb}')
			success = false // for function param with SYSTEM.ADDRESS
		}
	} else {
		return NotImplementedError {
			declaration: 'pointer arithmetic with non simple variable line=${ctx.line}'
		}
	}

	memsubs.cast = get_cast_type(pointer.type.strip_layer(), expected_type)

	return success, memsubs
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
		mut cur_base := oberon_nodes.MemberSubscript {
			...base
			steps: base.steps.clone()
		}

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

	if expected_type == boolean_type {
		if type.is_pointer() {
			return oberon_nodes.CastType.pointer_to_boolean
		} else {
			return oberon_nodes.CastType.numeric_to_boolean
		}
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

fn lower_rhs_simple(var_decl_rhs nodes.SimpleRHS, expected_type nodes.Type, mut ctx Context) !oberon_nodes.Expression {
	mut name := var_decl_rhs.value
	if symb := ctx.find_symbol(var_decl_rhs.value) {
		name = symb.get_name()
	}

	mut ans := oberon_nodes.Expression{}
	if expected_type.is_pointer() && var_decl_rhs.type.is_array() {
		ans = lower_address_of(var_decl_rhs, expected_type, mut ctx)!
		return ans
	} else if var_decl_rhs.type.is_void_pointer() {
		ans = lower_address_of(var_decl_rhs, expected_type, mut ctx)!
		return ans
	}

	mut cast := oberon_nodes.CastType.none
	if is_char_literal(name) {
		name = '${var_decl_rhs.value[1]} (* ${var_decl_rhs.value[1].ascii_str()} *)'
	}

	cast = get_cast_type(var_decl_rhs.type, expected_type)

	ans = oberon_nodes.SimpleExpression {
		value: name
		cast: cast
	}
	return ans
}

fn lower_rhs(var_decl_rhs nodes.RHS, expected_type nodes.Type, mut ctx Context) !oberon_nodes.Expression {
	mut ans := oberon_nodes.Expression{}
	match var_decl_rhs {
		nodes.SimpleRHS {
			ans = lower_rhs_simple(var_decl_rhs, expected_type, mut ctx)!
		}
		nodes.BinaryOp {
			temp, side_effects := binary_op_to_binary_expression(var_decl_rhs, expected_type, mut ctx)!
			ans = temp
			if side_effects.len > 0 {
				return NotImplementedError {
					declaration : 'side effects in rhs not handled: line=${ctx.line}'
				}
			}
		}
		nodes.FuncCall {
			ans = func_call_to_function_call(var_decl_rhs, expected_type, mut ctx)!.oberon_node as oberon_nodes.FunctionCall
		}
		nodes.MemSubs {
			expr, nodes := lower_rhs_memsubs(var_decl_rhs, expected_type, mut ctx)!
			if nodes.len > 0 {
				return NotImplementedError {
					declaration : 'side effects in rhs memsubs not handled: line=${ctx.line}'
				}
			}
			ans = expr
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
				panic('unknown unaryOp rhs lowering type ${var_decl_rhs}. line=${ctx.line}')
			}
		}
		else {
			panic('unknown rhs lowering type ${var_decl_rhs}. line=${ctx.line}')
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
				declaration : 'not supported lower address of for ${node}'
			}
		}
	}

	call_param := oberon_nodes.CallParameter {
		argument: expression
	}

	func := oberon_nodes.FunctionCall {
		name: oberon_nodes.Qualident {
			module_name: 'SYSTEM'
			name: 'ADR'
		}
		params: [call_param]
	}

	if expected_type.is_void_pointer() && node.type.is_pointer() {
		return NotImplementedError {declaration : 'cast to void * not supported yet'}
	}

	return func
}

fn lower_conditional(lhs nodes.LHS, designator oberon_nodes.Designator, conditional nodes.Conditional, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered_nodes := []oberon_nodes.FullOberonNode{}

	assert (conditional.condition is nodes.BinaryOp || conditional.condition is nodes.SimpleRHS), 'condition in conditional stmt is not supproted'

	// put here also the repetition code for cast to boolean
	condition := lower_rhs(conditional.condition, lhs.type, mut ctx)! // this coud be changed later

	if_branch := oberon_nodes.IfStmtBranch {
		condition: condition
		body: oberon_nodes.CompoundStatement {
			statements: lower_assign_node(lhs, designator, conditional.result_true, '=', mut ctx)!
		}
	}

	else_branch := oberon_nodes.CompoundStatement {
		statements: lower_assign_node(lhs, designator, conditional.result_false, '=', mut ctx)!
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
			name: get_func_name(node.name, ctx)
		}
		cast: get_cast_type(node.type, expected_type)
	}

	mut params := []oberon_nodes.CallParameter{}
	for param in node.params {
		mut expr := oberon_nodes.Expression{}
		mut success := false
		if param.expected_type.is_pointer() && param.argument is nodes.SimpleRHS {
			if rhs_symb := ctx.find_symbol(param.argument.value) {
				if pd := rhs_symb.pointer_data {
					if pd.target.size() == 1 {
						idx := pd.target.pick()!
						obj := ctx.points_to.object_map[idx]

						// if obj is NonPrimitiveObject { // maybe these checks are pointless
							// if obj.kind == ObjectKind.stack {
								expression := get_rhs_points_to(rhs_symb, param.expected_type, param.argument.type, mut ctx)!

								call_param := oberon_nodes.CallParameter {
									argument: expression
								}

								func := oberon_nodes.FunctionCall {
									name: oberon_nodes.Qualident {
										module_name: 'SYSTEM'
										name: 'ADR'
									}
									params: [call_param]
								}

								expr = func
							// }
						// } else {
							// println('can this happen??')
						// }

						// if it points to stack then add p := SYSTEM.ADR(expr) OR SYSTEM.ADR(expr) in argument. Index is important.
						// if it points to heap then you have POINTER TO ARRAY OF LONGINT => straight in the argument add SYSTEM.ADR(expr[index])
						// expr = get_rhs_points_to(rhs_symb, param.expected_type, param.argument.type, mut ctx)!
						success = true
					}
				} else { // g and res, but res should point to sth. Update: function returns SYSTEM.ADDRESS => res points to nothing in this design
					println('NOOrhs symbol is${rhs_symb}\nctx=${ctx}')
					// for g, if it points to nothing then argument is just g => !success
				}
			}
		}

		if !success {
			expr = lower_rhs(param.argument, param.expected_type, mut ctx)!
		}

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
		if op in ['<<', '>>', '&', '|', '^'] {
			ctx.set_stop_reason(StopReason.not_implemented, 'operator "${op}" is not supported yet')
		}

		if oberon_operator := operator_map[op] {
			bin_expr.operator = oberon_operator
			if op == '%' {
				log.info('~${ctx.line}:${ctx.column} modulus operator "%" may behave differently from C when handling negatives depending on the oberon implementation')
			}
		} else if op == '/' && expected_type.is_integer() {
			bin_expr.operator = 'DIV'
		} else {
			bin_expr.operator = op
		}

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

		bin_expr.type = to_oberon_type(node.type)

		if val is nodes.UnaryOp && val.operator.len == 2 {
			expr := lower_rhs(val, expected_type, mut ctx)!

			func_call := expr as oberon_nodes.FunctionCall

			side_effects << SideEffect {
				expression: oberon_nodes.to_full_oberon_node(func_call)
				position: val.position
			}

			bin_expr.value = func_call.params[0].argument
		} else if val is nodes.UnaryOp && val.operator == '*' { // close to rhs_dereference_to_lhs_primitive()
			mut success := false
			if val.variable is nodes.BinaryOp {
				done, memsubs := pointer_arithmetic_dereference_to_array_subscript_access(val.variable, expected_type, mut ctx)!
				bin_expr.value = memsubs
				success = done
			} else if val.variable is nodes.SimpleRHS { // repetition
				if rhs_symb := ctx.find_symbol(val.variable.value) {
					mut pd := rhs_symb.pointer_data or {panic('')}

					if pd.target.size() == 1 {
						expression := get_rhs_points_to(rhs_symb, expected_type, val.type, mut ctx)!
						bin_expr.value = expression
						success = true // not sure if this worked before
					}
				}
			}

			if !success {
				deref_expr := lower_rhs(val.variable, empty_type, mut ctx)!
				deref_setup, symb := rhs_dereference_setup(deref_expr, val.variable.type, 'temp', mut ctx)!
				for n in deref_setup {
					side_effects << SideEffect {
						expression: n
						position: 'pre'
					}
				}

				expression := oberon_nodes.SimpleExpression {
					value: symb.get_name()
				}

				bin_expr.value = expression
				ctx.remove_symbol(symb)!
			}
		} else if val is nodes.MemSubs {
			expr, nodes := lower_rhs_memsubs(val, expected_type, mut ctx)!
			for n in nodes {
				side_effects << SideEffect {
					expression: n
					position: 'pre'
				}
			}
			bin_expr.value = expr
		} else {
			expr := lower_rhs(val, expected_type, mut ctx)!
			bin_expr.value = expr
		}
	}

	return bin_expr, side_effects
}

fn get_func_name(c_name string, ctx Context) string {
	mut name := c_name

	if name.contains('_') {
		name = name.snake_to_camel().uncapitalize()
	}
	// if smb := ctx.find_symbol(name) {
		// name = '${name}Func'
	// }

	return name
}

fn lower_func_node_var(func_node nodes.FuncNode, param_usage []analyzer.ParameterUsage, mut ctx Context) !(bool, oberon_nodes.FullOberonNode) {
	mut var_success := false

	mut formal_params := []oberon_nodes.FormalParameter{}
	for param in func_node.params {
		param_name := param.name.snake_to_camel().uncapitalize()
		mut symb := ctx.add_symbol(param_name)
		symb.add_type(param.type)

		mut var := false
		mut type := to_oberon_type(param.type)
		if param.type.is_pointer() {
			for usage in param_usage {
				if usage.parameter_name == param.name {
					match usage.pointer_usage {
						.array_usage {
							var = true

							mut ret := '${param.type.base_name}Arr'
							ret = ret.capitalize()

							type = oberon_nodes.Qualident {
								name: ret
							}
							pointee_symb := &NonPrimitiveObject {
								kind: ObjectKind.heap
							}
							mut pointer_data := symb.get_or_create_pointer_data()
							ctx.set_pointee(mut pointer_data, pointee_symb)!
						}
						.single_object_usage {
							var = true
							type = to_oberon_type(param.type.strip_layer())
							pointee_symb := &NonPrimitiveObject {
								kind: ObjectKind.stack
							}
							mut pointer_data := symb.get_or_create_pointer_data()
							ctx.set_pointee(mut pointer_data, pointee_symb)!
						} else {}
					}
				}
			}
		}
		var_success ||= var

		formal_param := oberon_nodes.FormalParameter {
			var: var
			name: param_name
			type: type
		}
		formal_params << formal_param
	}

	procedure := lower_func_common(func_node, formal_params, mut ctx)!

	comment := oberon_nodes.CommentedFunction {
		contents: procedure
	}

	return var_success, oberon_nodes.to_full_oberon_node(comment, 'attempt with VAR')
}

fn lower_func_node(func_node nodes.FuncNode, mut ctx Context) !oberon_nodes.FullOberonNode {
	mut formal_params := []oberon_nodes.FormalParameter{}
	for param in func_node.params {
		param_name := param.name.snake_to_camel().uncapitalize()
		mut symb := ctx.add_symbol(param_name)
		symb.add_type(param.type)

		formal_param := oberon_nodes.FormalParameter {
			name: param_name
			type: to_oberon_type(param.type)
		}
		formal_params << formal_param
	}

	procedure := lower_func_common(func_node, formal_params, mut ctx)!

	return oberon_nodes.to_full_oberon_node(procedure, 'C name: "${func_node.name}"')
}

fn lower_func_common(func_node nodes.FuncNode, formal_params []oberon_nodes.FormalParameter, mut ctx Context) !oberon_nodes.ProcedureDeclaration {
	mut proc_body_statements := []oberon_nodes.FullOberonNode{}
	for n in func_node.body.statements {
		proc_body_statements << lower_full_node(n, mut ctx)!
	}

	func_name := get_func_name(func_node.name, ctx)
	mut procedure := oberon_nodes.ProcedureDeclaration {
		name: oberon_nodes.IdentDef {
			name: func_name
		}
		formal_params: formal_params
		body: oberon_nodes.CompoundStatement {
			statements: proc_body_statements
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
	} else if return_type is oberon_nodes.Qualident && return_type.name == 'ADDRESS' {
		if ret := get_function_return_type_ptr(ctx) {
			log.info('Function "${func_name}" returns pointer type "${ret.name}". Setting type to SYSTEM.ADDRESS')
		} else {
			log.info('Function "${func_name}" returns unknown pointer type. Defaulting to SYSTEM.ADDRESS')
		}
		procedure.return = return_type
	} else {
		println('probably need to define type "${return_type}" in TYPE section')
	}

	return procedure
}

fn get_function_return_type_ptr(ctx Context) !oberon_nodes.Qualident {
	mut count := u8(0)

	for rhs in ctx.function_return_expressions {
		if rhs is nodes.SimpleRHS {
			symb := ctx.find_symbol(rhs.value) or {panic('')}
			if pd := symb.get_pointer_data() {
				if pd.target.size() == 1 {
					idx := pd.target.pick()!
					obj := ctx.points_to.object_map[idx]

					if obj is NonPrimitiveObject && obj.kind == ObjectKind.heap {
						count++
					}
				}
			} else {
				println('no pd for ${symb}') // => I have no choice but to return SYSTEM.ADDRESS
				return error('')
			}
		} else if rhs is nodes.MemSubs {
			println('idk yet')
		}
	}

	if count == ctx.function_return_expressions.len {
		expected_ret_type := ctx.function_return_type or {panic('return type of function not specified')}
		assert expected_ret_type.is_pointer()

		mut ret := '${expected_ret_type.base_name}ArrPtr'
		ret = ret.capitalize()

		return oberon_nodes.Qualident {
			name: ret
		}
	}

	return error('')
}

fn lower_return_node(node nodes.ReturnNode, mut ctx Context) ![]oberon_nodes.FullOberonNode {
	mut lowered := []oberon_nodes.FullOberonNode{}
	expected_ret_type := ctx.function_return_type or {panic('return type of function not specified')}
	ctx.function_return_expressions << node.value

	mut return_stmt_expression := oberon_nodes.Expression{}

	if node.value is nodes.Conditional {
		temp_var_name := 'ret'
		var := nodes.VarDecl {
			lhs : nodes.LHS {
				base: temp_var_name
				type: expected_ret_type
				deref_level: 0
			}
		}
		lowered << lower_var_decl(var, mut ctx)!

		mut updated_lhs := var.lhs
		designator := to_designator(mut updated_lhs, mut ctx)!

		lowered << lower_conditional(updated_lhs, designator, node.value, mut ctx)!

		ret_val := designator.base as oberon_nodes.Qualident
		return_stmt_expression = oberon_nodes.SimpleExpression {
			value: ret_val.name
		}
	} else {
		return_stmt_expression = lower_rhs(node.value, expected_ret_type, mut ctx)!
	}

	mut return_expression := return_stmt_expression
	mut comment := ''
	if expected_ret_type.is_pointer() && return_expression is oberon_nodes.SimpleExpression {
		symb := ctx.find_symbol(return_expression.value) or {panic('')}
		if pd := symb.get_pointer_data() {
			if pd.target.size() == 1 {
				idx := pd.target.pick()!
				obj := ctx.points_to.object_map[idx]
				if obj is NonPrimitiveObject && obj.kind == ObjectKind.heap {
					mut steps := []oberon_nodes.MemSubsAccess{}
					steps << oberon_nodes.MemSubsAccess {
						kind: oberon_nodes.AccessKind.base
						expr: return_expression
					}

					steps << oberon_nodes.MemSubsAccess {
						kind: oberon_nodes.AccessKind.subscript
						expr: oberon_nodes.SimpleExpression {
							value: '0'
						}
					}

					call_param := oberon_nodes.CallParameter {
						argument: oberon_nodes.MemberSubscript {
							steps: steps
						}
					}

					return_expression = oberon_nodes.FunctionCall {
						name: oberon_nodes.Qualident {
							module_name: 'SYSTEM'
							name: 'ADR'
						}
						params: [call_param]
					}

					comment = 'Function return type is pointer. Returning SYSTEM.ADDRESS.'
				}
			}
		}
	}

	return_stmt := oberon_nodes.ReturnStatement {
		expression: return_expression
	}

	lowered << oberon_nodes.to_full_oberon_node(return_stmt, comment)

	return lowered
}
