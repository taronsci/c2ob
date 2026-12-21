# c2ob
Translator from C to Oberon-2

The project is a work in progress.

## Requirements/Dependencies

- [V](https://vlang.io/)
- Clang / LLVM
- libclang development libraries

## Building

```bash
cd translate/
v .
```

## Usage

```bash
./translate <path_to_c_file>
```

Example:

```bash
./translate ../examples/hello.c
```

## Output
The translator processes the supplied C source file and generates an Oberon file.

A .txt file containing the AST of the C source (in a custom format) is also output.

Diagnostic messages, including logs, warnings, and errors, are written to standard error (`stderr`).

To redirect diagnostic output to a file:

```bash
./translate ../examples/hello.c 2> errors.log
```

## Configuration
The project calls a C function directly from V using V's C interoperability capabilities.

To build successfully, the Clang/LLVM compiler and library paths must be configured correctly in ```translate/ast_extractor.v```

Make sure the following compiler and linker flags point to your LLVM installation:

- `-I`: Path to the LLVM/Clang header files.
- `-L`: Path to the LLVM/Clang library files.
- `-lclang`: Links against the `libclang` library.
