module analyzer

import nodes
import log

pub enum PointerUsage {
	unknown_usage
	single_object_usage
	array_usage
}

pub struct ParameterUsage {
pub:
	parameter_name string
pub mut:
	param_used bool

	uses_subscript bool
	pointer_arithmetic bool
	in_func_call bool // hard to tell this one, actually hard to tell all of them if they are aliased

	pointer_usage PointerUsage
}

pub fn analyze_function(func_node nodes.FuncNode) []ParameterUsage {
	mut param_usages := []ParameterUsage{}
	mut param_names := []string{}
	for param in func_node.params {
		if param.type.is_pointer() {
			param_names << param.name

			usage := ParameterUsage {
				parameter_name: param.name
			}
			param_usages << usage
		}
	}

	update_usages(mut param_usages, param_names, func_node.body)

	for mut usage in param_usages {
		if usage.in_func_call || !usage.param_used {
			usage.pointer_usage = PointerUsage.unknown_usage
		} else if usage.pointer_arithmetic || usage.uses_subscript {
			usage.pointer_usage = PointerUsage.array_usage
		} else {
			usage.pointer_usage = PointerUsage.single_object_usage
		}
	}

	log.info('analyzed func ${func_node.name}')
	log.info('result is ${param_usages}')

	return param_usages
}
/*
	arr[2] in LHS or RHS
	ptr++;
	ptr += 4;
	*(arr + i) in LHS or RHS
	ptr = ptr + 2;
*/
fn update_usages(mut param_usages []ParameterUsage, param_names []string, node nodes.IRNode) {
	match node {
		nodes.UnaryOp {
			if node.operator.len == 2 && node.type.is_pointer() { // eg. ptr++
				mut base_var_name := ''
				if node.variable is nodes.SimpleRHS {
					base_var_name = node.variable.value
				} else if node.variable is nodes.MemSubs {
					base := node.variable.steps[0].expr as nodes.RHS as nodes.SimpleRHS
					base_var_name = base.value
				} else {
					println('should be ok')
				}

				idx := param_names.index(base_var_name)
				if idx > -1 {
					param_usages[idx].pointer_arithmetic = true
					param_usages[idx].param_used = true
				}
			}
		}
		nodes.AssignNode {
			if node.lhs.type.is_pointer() {
				if node.operator in ['+=', '-='] { // eg. ptr += 4;
					mut base_var_name := ''
					if node.lhs.base is string {
						base_var_name = node.lhs.base
					} else if node.lhs.base is nodes.MemSubs {
						println('double pointers???')
						// base := node.variable.steps[0].expr as nodes.RHS as nodes.SimpleRHS
						// base_var_name = base.value
					} else {
						println('should be ok')
					}

					idx := param_names.index(base_var_name)
					if idx > -1 {
						param_usages[idx].pointer_arithmetic = true
						param_usages[idx].param_used = true
					}
				} else if node.operator == '=' {
					if node.rhs is nodes.BinaryOp { // eg. ptr = ptr + 2;
						// if one of variables of BinaryOp is the same as lhs
						println('Not sure how to check this nicely :)')
					}
					if node.lhs.base is string { // eg. *b = sth
						idx := param_names.index(node.lhs.base)
						if idx > -1 {
							param_usages[idx].param_used = true
						}
					}
				}
			}
			if node.lhs.base is nodes.MemSubs { // eg. arr[0] = sth
				base := node.lhs.base.steps[0].expr as nodes.RHS as nodes.SimpleRHS
				if base.type.is_pointer() {
					idx := param_names.index(base.value)
					if idx > -1 {
						param_usages[idx].uses_subscript = true
						param_usages[idx].param_used = true
					}
				}
			}
			if node.lhs.deref_level > 0 && node.lhs.base is nodes.BinaryOp { // eg. *(arr + i) = sth
				check_binaryop(mut param_usages, param_names, node.lhs.base)
			}

			update_usages_rhs(mut param_usages, param_names, node.rhs)
		}
		nodes.FuncCall {
			for param in node.params {
				if param.expected_type.is_pointer() {
					mut argument_name := ''
					if param.argument is nodes.SimpleRHS {
						argument_name = param.argument.value
					} else if param.argument is nodes.BinaryOp {
						check_binaryop(mut param_usages, param_names, param.argument)
					} else {
						println('funCall unknown')
					}

					idx := param_names.index(argument_name)
					if idx > -1 {
						println('in func call for var ${param_usages[idx]}')
						param_usages[idx].in_func_call = true
						param_usages[idx].param_used = true
					}
				}
			}
		}
		nodes.SwitchNode {
			update_usages_rhs(mut param_usages, param_names, node.controlling_expr)
			for case in node.cases {
				update_usages_rhs(mut param_usages, param_names, case.case)
				update_usages(mut param_usages, param_names, case.body)
			}
		}
		nodes.ReturnNode {
			update_usages_rhs_desc(mut param_usages, param_names, node.value, true)
		}
		nodes.VarDecl {
			if val := node.value {
				update_usages_rhs(mut param_usages, param_names, val)
			}
		}
		nodes.DeclNode {
			for var_decl in node.vars {
				if val := var_decl.value {
					update_usages_rhs(mut param_usages, param_names, val)
				}
			}
		}
		nodes.IfNode {
			for branch in node.branches {
				update_usages(mut param_usages, param_names, branch.body)
			}

			if else_body := node.else_body {
				update_usages(mut param_usages, param_names, else_body)
			}
		}
		nodes.ForNode, nodes.WhileNode {
			update_usages(mut param_usages, param_names, node.body)
		}
		nodes.CompoundNode {
			for stmt in node.statements {
				update_usages(mut param_usages, param_names, stmt.c_node)
			}
		}
		else {} // break, continue, binaryOp
	}
}

fn check_binaryop(mut param_usages []ParameterUsage, param_names []string, node nodes.BinaryOp) {
	check_binaryop_desc(mut param_usages, param_names, node, false)
}

fn check_binaryop_desc(mut param_usages []ParameterUsage, param_names []string, node nodes.BinaryOp, is_return bool) {
	if op := node.operator {
		left := node.left or {panic('')}
		check_binaryop_desc(mut param_usages, param_names, left, is_return)

		right := node.right or {panic('')}
		check_binaryop_desc(mut param_usages, param_names, right, is_return)
	} else {
		val := node.value or {panic('')}
		if val.type.is_pointer() {
			if val is nodes.SimpleRHS {
				idx := param_names.index(val.value)
				if idx > -1 {
					param_usages[idx].pointer_arithmetic = true
					if !is_return {
						param_usages[idx].param_used = true
					}
				}
			} else {
				update_usages_rhs_desc(mut param_usages, param_names, val, is_return)
			}
		}
	}
}

fn update_usages_rhs(mut param_usages []ParameterUsage, param_names []string, rhs nodes.RHS) {
	update_usages_rhs_desc(mut param_usages, param_names, rhs, false)
}

fn update_usages_rhs_desc(mut param_usages []ParameterUsage, param_names []string, rhs nodes.RHS, is_return bool) {
	match rhs {
		nodes.MemSubs {
			base := rhs.steps[0].expr as nodes.RHS as nodes.SimpleRHS
			if base.type.is_pointer() {
				idx := param_names.index(base.value)
				if idx > -1 {
					param_usages[idx].uses_subscript = true
					if !is_return {
						param_usages[idx].param_used = true
					}
				}
			}
		}
		nodes.UnaryOp {
			if rhs.operator == '*' {
				if rhs.variable is nodes.BinaryOp { // eg. *(arr + i)
					// if any of operands type is pointer
					// => pointer_arithmetic
					check_binaryop(mut param_usages, param_names, rhs.variable)
				} else if rhs.variable is nodes.SimpleRHS {
					idx := param_names.index(rhs.variable.value)
					if idx > -1 {
						if !is_return {
							param_usages[idx].param_used = true
						}
					}
				}
			} else if rhs.operator.len == 2 && rhs.type.is_pointer() { // eg. ptr++
				mut base_var_name := ''
				if rhs.variable is nodes.SimpleRHS {
					base_var_name = rhs.variable.value
				} else if rhs.variable is nodes.MemSubs {
					base := rhs.variable.steps[0].expr as nodes.RHS as nodes.SimpleRHS
					base_var_name = base.value
				} else {
					println('should be ok')
				}

				idx := param_names.index(base_var_name)
				if idx > -1 {
					param_usages[idx].pointer_arithmetic = true
					if !is_return {
						param_usages[idx].param_used = true
					}
				}
			}
		}
		nodes.SimpleRHS {
			idx := param_names.index(rhs.value)
			if idx > -1 {
				if !is_return {
					param_usages[idx].param_used = true
				}
			}
		}
		else {}
	}
}
