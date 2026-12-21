module ast_extractor

#flag -I /opt/local/libexec/llvm-22/include
#flag -L /opt/local/libexec/llvm-22/lib
#flag -lclang

#flag @VMODROOT/ast_extractor.c
#include "ast_extractor.h"

fn C.extract(path &char, output_path &char) int

pub fn extract(input_path string, output_path string) ! {
    result := C.extract(input_path.str, output_path.str)
    if result == 1 {
    	return error('Failed to extract AST detials from ${input_path} (error code: ${result})')
    }
}
