# c2ob
Translator from C to Oberon

### ENBF for clang ast output:  
node = node_type, {attribute}, child_count, {node};

node_type = identifier ;

child_count = "children=" integer ;

attribute = identifier "=" value ;

value = identifier
      | integer
      | string
      | list ;

list = "[" {value} "]" ;

integer = digit, {digit} ;
