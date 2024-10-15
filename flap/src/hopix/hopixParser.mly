%{ (* -*- tuareg -*- *)

  open HopixAST
  open Position


%}

%token<string> STRING IDENT CONSTR_IDENT TYPE_VAR
%token<int64> INT
%token<char> CHAR

(* Keywords *)
%token FUN TYPE LET EXTERN AND TO MATCH IF THEN ELSE REF FROM FOR UNTIL DO WHILE EOF

(* Binary operators *)
%token PLUS MINUS STAR SLASH LAND LOR ISEQUAL ISLEQ ISGEQ ISLESS ISGREATER

(* Symbols *)
%token EQUAL EXCLAM BACKSLASH COLON SEMICOLON AFFECT ARROW LPAREN RPAREN COMMA LANGLE RANGLE LBRACKET RBRACKET AMPERSAND PIPE LHOOK RHOOK DOT UNDERSCORE

(*
%right PLUS MINUS
%right STAR SLASH
*)

(*
%right PIPE AMPERSAND
*)
%start<HopixAST.t> program

%%

program : list(located(definition)) EOF  { $1 }

definition : 
  | TYPE tc=located(type_constructor) tv = type_vars td=tdefinition { DefineType(tc, tv, td) }
  | EXTERN var_id=located(identifier) COLON t_scheme=located(type_schema) { DeclareExtern(var_id, t_scheme) }
  | v=vdefinition { DefineValue(v) }

type_constructor:
  | IDENT { TCon($1) }

type_vars:
  | LANGLE separated_nonempty_list(COMMA, located(type_var)) RANGLE { $2 }
  | { [] }

type_var:
  | TYPE_VAR  { TId($1) }

tdefinition : 
  | sumtype     { DefineSumType($1)     }
  | recordtype  { DefineRecordType($1)  }
  | { Abstract }

sumtype:
  | PIPE? constr_id = located(constructor) s = sumtype_hint { [(constr_id, s)]  }
  | sumtype PIPE located(constructor) sumtype_hint          { ($3, $4)::($1)    }

sumtype_hint:
  | RPAREN separated_nonempty_list(COMMA, located(typeO)) RPAREN  { $2 }
  | { [] }

recordtype:
  | LBRACKET r = separated_nonempty_list(COMMA, record_element) RBRACKET  { r }

record_element:
  | label_id = located(label) COLON t=located(typeO)  { (label_id, t) }

constructor:
  | CONSTR_IDENT { KId($1)  }

label:
  | IDENT { LId($1) }

vdefinition : 
  | LET var_id=located(identifier) COLON t_scheme=located(type_schema) EQUAL e=located(expr) { SimpleValue(var_id, Some t_scheme, e) } // big doute hein
  | LET var_id=located(identifier) EQUAL e=located(expr) { SimpleValue(var_id, None, e) } // big doute hein
  | FUN separated_nonempty_list(AND, fundef) { RecFunctions($2) }

fundef : 
  | var_id=located(identifier) p=located(pattern_or) EQUAL e=located(expr) { (var_id, None, FunctionDefinition(p, e)) }
  | COLON tscheme=located(type_schema) var_id=located(identifier) p=located(pattern_or) EQUAL e=located(expr) { (var_id, Some(tscheme), FunctionDefinition (p, e)) } // ??

typeO : 
  | type_constructor type_hint { TyCon($1, (fun o -> match o with Some x -> x | None -> []) $2) } 
(*  | type_con=IDENT LANGLE lty=ltypes RANGLE { TyCon(TCon(type_con), lty) }*)
  | t1=located(typeO) ARROW t2=located(typeO) { TyArrow(t1, t2) }
  | typeOvar { $1 }
  | LPAREN t=typeO RPAREN { t }

typeOvar:
  | type_var { TyVar ($1) }

ltypes : 
  | tvar=located(typeO) { [tvar] }
  | t=located(typeO) COMMA lty=ltypes { t :: lty }

type_schema : 
  | LHOOK separated_nonempty_list(COMMA, located(type_var)) RHOOK located(typeO) { ForallTy ($2, $4)}
  | located(typeO) { ForallTy ([], $1)}


expr : 
  | located(literal)  { Literal($1) }
  | located(identifier) type_hint { Variable($1, $2)}
  | located(constructor) type_hint {Tagged($1, $2, [])}
  | located(constructor) type_hint LPAREN separated_nonempty_list(COMMA, located(expr)) RPAREN { Tagged($1, $2, $4)}
  | LPAREN RPAREN { Tuple([]) }
  | LPAREN e=located(expr) COMMA lexpr=lexprs RPAREN { Tuple(e :: lexpr) }
  | LBRACKET separated_nonempty_list(COMMA, e_record) RBRACKET type_hint { Record($2, $4)}
  | located(expr) DOT located(label) type_hint { Field($1, $3, $4) }
(*| separated_nonempty_list(SEMICOLON, located(expr)) { Sequence($1) } *)
  | v=vdefinition SEMICOLON e=located(expr) { Define(v, e) }
  | BACKSLASH p=located(pattern) ARROW e=located(expr) { Fun(FunctionDefinition(p, e)) }
  | e1=located(expr) e2=located(expr) { Apply (e1, e2) }
(*| e1=located(expr) b=binop e2=located(expr) { Apply( Apply(Variable(Id(b)), e1), e2) } //??*)
  | MATCH LPAREN e=located(expr) RPAREN LBRACKET PIPE? b=separated_nonempty_list(PIPE, located(branch)) RBRACKET { Case(e, b) }
(*| IF LPAREN e1=located(expr) RPAREN THEN LBRACKET e2=located(expr) RBRACKET { IfThenElse(e1, e2, Tuple([])) }*)
  | IF LPAREN e1=located(expr) RPAREN THEN LBRACKET e2=located(expr) RBRACKET ELSE LBRACKET e3=located(expr) RBRACKET { IfThenElse(e1, e2, e3) }
  | REF e=located(expr) { Ref(e) } 
  | e1=located(expr) AFFECT e2=located(expr) { Assign(e1, e2) }
  | EXCLAM e=located(expr) { Read(e) }
  | WHILE LPAREN e1=located(expr) RPAREN LBRACKET e2=located(expr) RBRACKET { While(e1, e2) }
  | DO LBRACKET e1=located(expr) RBRACKET UNTIL LPAREN e2=located(expr) RPAREN { While(e2, e1) }
  | FOR var_id=located(identifier) FROM LPAREN e1=located(expr) RPAREN TO LPAREN e2=located(expr) RPAREN LBRACKET e3=located(expr) RBRACKET { For(var_id, e1, e2, e3) }
  | LPAREN e=expr RPAREN { e }
  | LPAREN e=located(expr) COLON t=located(typeO) RPAREN { TypeAnnotation(e, t) }

lexprs : 
  | e=located(expr) { [e] }
  | e=located(expr) COMMA lexpr=lexprs { e :: lexpr }

branch : 
  | p=located(pattern) ARROW e=located(expr) { Branch(p, e) }

pattern : 
  | located(identifier) { PVariable($1) }
  | UNDERSCORE { PWildcard }
  | LPAREN lp = separated_list(COMMA, located(pattern_or)) RPAREN { PTuple(lp) }
  | p=located(pattern) COLON t=located(typeO) { PTypeAnnotation(p, t) }
  | located(literal)  { PLiteral($1)}
  | located(constructor) type_hint p_constr_list { PTaggedValue($1, $2, $3) }
  | LBRACKET separated_nonempty_list(COMMA, p_record) RBRACKET type_hint { PRecord($2, $4) }
(*| separated_nonempty_list(PIPE, located(pattern_and)) { POr($1)}*)
(*| separated_nonempty_list(AMPERSAND, located(pattern)) { PAnd($1)}*)


pattern_or:
  | pattern_and { $1 }
  | located(pattern_and) PIPE separated_nonempty_list(PIPE, located(pattern_and)) { POr(($1)::($3)) } 

pattern_and:
  | pattern { $1 }
  | located(pattern) AMPERSAND separated_nonempty_list(AMPERSAND, located(pattern)) { PAnd(($1)::($3)) }

literal:
  | INT   { LInt($1)    }
  | STRING{ LString($1) }
  | CHAR  { LChar($1)    }

type_hint:
  | LANGLE separated_list(COMMA, located(typeO)) RANGLE { Some($2)  }
  | { None }

p_constr_list:
  | LPAREN separated_nonempty_list(COMMA, located(pattern_or)) RPAREN { $2  }
  | { [] }

identifier:
  | IDENT { Id($1) }

e_record:
  | located(label) EQUAL located(expr)  { ($1, $3) }

p_record:
  | located(label) EQUAL located(pattern_or) { ($1, $3)  }


(*)
binop :
  | PLUS      { Id("+") }
  | MINUS     { Id("-") }
  | STAR      { Id("*") }
  | SLASH     { Id("/") }
  | LAND      { Id("&&") }
  | LOR       { Id("||") }
  | ISEQUAL   { Id("=?") }
  | ISLEQ     { Id("<=?") }
  | ISGEQ     { Id(">=?") }
  | ISLESS    { Id("<?") }
  | ISGREATER { Id(">?") }*)

%inline located(X): x=X {
  Position.with_poss $startpos $endpos x
}

// 1 + 2 -> Apply (Apply (Variable(Id "'+'"), Literal(Lint 1)), Literal(Lint 2)
