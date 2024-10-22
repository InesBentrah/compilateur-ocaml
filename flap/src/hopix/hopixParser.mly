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
%token EQUAL EXCLAM BACKSLASH COLON SEMICOLON AFFECT ARROW LPAREN RPAREN COMMA LANGLE
%token RANGLE LBRACKET RBRACKET AMPERSAND PIPE LHOOK RHOOK DOT UNDERSCORE


%right ARROW
%right SEMICOLON
%left AFFECT
%left EXCLAM COLON

%left LPAREN

%left LOR
%left LAND
%left ISEQUAL ISLEQ ISGEQ ISLESS ISGREATER

%left PLUS MINUS
%left STAR SLASH

(*
%left PIPE
%left AMPERSAND
*)

%left funConf
%left defLocale


%start<HopixAST.t> program
%%

%inline parens(X) : LPAREN x=X RPAREN {x}
%inline hooks(X) : LHOOK x=X RHOOK {x}
%inline angles(X) : LANGLE x=X RANGLE {x}
%inline brackets(X) : LBRACKET x=X RBRACKET {x}

program : list(located(definition)) EOF  { $1 }

definition :
  | TYPE tc=located(type_constructor) tv = type_vars EQUAL td=tdefinition { DefineType(tc, tv, td) }
  | TYPE tc=located(type_constructor) tv = type_vars { DefineType(tc, tv, Abstract) }
  | EXTERN var_id=located(identifier) COLON t_scheme=located(type_scheme) { DeclareExtern(var_id, t_scheme) }
  | v=vdefinition { DefineValue(v) }

type_constructor:
  | IDENT { TCon($1) }

type_vars:
  | angles(separated_nonempty_list(COMMA, located(type_var))) { $1 }
  | { [] }

type_var:
  | TYPE_VAR  { TId($1) }

tdefinition :
  | sumtype     { DefineSumType($1)     }
  | recordtype  { DefineRecordType($1)  }

sumtype:
  | PIPE? l=separated_nonempty_list(PIPE, sumtype_hints) { l }

sumtype_hints :
  | constr_id=located(constructor) s=parens(separated_nonempty_list(COMMA, located(typeO))) { (constr_id, s) }
  | constr_id=located(constructor)  { (constr_id, []) }

recordtype:
  | r = brackets(separated_nonempty_list(COMMA, record_element))  { r }

record_element:
  | label_id = located(label) COLON t=located(typeO)  { (label_id, t) }

constructor:
  | CONSTR_IDENT { KId($1)  }

label:
  | IDENT { LId($1) }

vdefinition :
  | LET var_id=located(identifier) v=valueListe EQUAL e=located(expr) { SimpleValue(var_id, v, e) }
  | FUN separated_nonempty_list(AND, fundef) { RecFunctions($2) }

vdefLocale :
  | LET var_id=located(identifier) v=valueListe EQUAL e=located(expr) %prec defLocale { SimpleValue(var_id, v, e) }
  | FUN separated_nonempty_list(AND, fundef) { RecFunctions($2) }

valueListe :
  | COLON t_scheme=located(type_scheme) { Some t_scheme }
  | { None }

fundef :
  | v=valueListe var_id=located(identifier) p=located(pattern_or) EQUAL e=located(expr) %prec funConf { (var_id, v, FunctionDefinition(p, e)) }

typeO :
  | type_constructor type_hint { TyCon($1, (fun o -> match o with Some x -> x | None -> []) $2) }
  | t1=located(typeO) ARROW t2=located(typeO) { TyArrow(t1, t2) }
  | typeOvar { $1 }
  | t=parens(typeO) { t }

typeOvar:
  | type_var { TyVar ($1) }

type_scheme :
  | brackets(separated_nonempty_list(COLON, located(type_var))) located(typeO) { ForallTy ($1, $2)}
  | located(typeO) { ForallTy ([], $1)}

expr :
  | located(literal)  { Literal($1) }
  | located(identifier) type_hint { Variable($1, $2)}
  | located(constructor) type_hint{Tagged($1, $2, [])}
  | located(constructor) type_hint parens(separated_nonempty_list(COMMA, located(expr))) { Tagged($1, $2, $3)}
  | LPAREN RPAREN { Tuple([]) }
  | LPAREN e=located(expr) COMMA lexpr=separated_nonempty_list(COMMA, located(expr)) RPAREN { Tuple(e :: lexpr) }
  | brackets(separated_nonempty_list(COMMA, e_record)) type_hint { Record($1, $2)}
  | located(expr) DOT located(label) type_hint { Field($1, $3, $4) }
  | e=located(expr) SEMICOLON e2=located(expr) { Sequence([e ; e2]) }
  | v=vdefLocale SEMICOLON e=located(expr) { Define(v, e) }
  | BACKSLASH p=located(pattern_or) ARROW e=located(expr) { Fun(FunctionDefinition(p, e)) }
  | e1=located(expr) e2=located(expr) { Apply (e1, e2) }
  | e1=located(expr) bp=binop e2=located(expr) { Apply(Position.unknown_pos (Apply(Position.unknown_pos(Variable(Position.unknown_pos bp, None)), e1)), e2) }
  | MATCH e=parens(located(expr)) LBRACKET PIPE? b=separated_nonempty_list(PIPE, located(branch)) RBRACKET { Case(e, b) }
  | IF e1=parens(located(expr)) THEN e2=brackets(located(expr)) { IfThenElse(e1, e2, Position.unknown_pos (Tuple [])) } // Le 2e argument est un tuple car un if sans else retourne un unit
  | IF e1=parens(located(expr)) THEN e2=brackets(located(expr)) ELSE e3=brackets(located(expr)) { IfThenElse(e1, e2, e3) }
  | REF e=located(expr) { Ref(e) }
  | e1=located(expr) AFFECT e2=located(expr) { Assign(e1, e2) }
  | EXCLAM e=located(expr) { Read(e) }
  | WHILE e1=parens(located(expr)) e2=brackets(located(expr)) { While(e1, e2) }
  | DO e1=brackets(located(expr)) UNTIL e2=parens(located(expr)) { While(e2, e1) }
  | FOR var_id=located(identifier) FROM e1=parens(located(expr)) TO e2=parens(located(expr)) e3=brackets(located(expr)) { For(var_id, e1, e2, e3) }
  | e=parens(expr) { e }
  | LPAREN e=located(expr) COLON t=located(typeO) RPAREN { TypeAnnotation(e, t) }

branch :
  | p=located(pattern_or) ARROW e=located(expr) { Branch(p, e) }

pattern :
  | located(identifier) { PVariable($1) }
  | UNDERSCORE { PWildcard }
(*| LPAREN RPAREN { PTuple([])}*)
  | lp = parens(separated_list(COMMA, located(pattern_or))) { PTuple(lp) }
  | p=located(pattern) COLON t=located(typeO) { PTypeAnnotation(p, t) }
  | located(literal)  { PLiteral($1)}
  | located(constructor) type_hint p_constr_list { PTaggedValue($1, $2, $3) }
  | brackets(separated_nonempty_list(COMMA, p_record)) type_hint { PRecord($1, $2) }
(*| p1=located(pattern_or) PIPE p2=located(pattern_or) { POr([p1; p2]) }
  | p1=located(pattern_or) AMPERSAND p2=located(pattern_or) { PAnd([p1; p2]) }*)

pattern_or:
  | separated_nonempty_list(PIPE, pattern_and) { (fun l -> match l with [t] -> t | _ -> POr(List.map (Position.with_poss $startpos $endpos) l)) $1 }

pattern_and:
  | separated_nonempty_list(AMPERSAND, pattern) { (fun l -> match l with [t] -> t | _ -> PAnd(List.map (Position.with_poss $startpos $endpos) l)) $1 }


literal:
  | INT     { LInt($1)    }
  | STRING  { LString($1) }
  | CHAR    { LChar($1)   }

type_hint:
  | angles(separated_list(COMMA, located(typeO))) { Some($1)  }
  | { None }

p_constr_list:
  | parens(separated_nonempty_list(COMMA, located(pattern_or))) { $1 }
  | { [] }

identifier:
  | IDENT { Id($1) }

e_record:
  | located(label) EQUAL located(expr)  { ($1, $3) }

p_record:
  | located(label) EQUAL located(pattern_or) { ($1, $3)  }

(** À utiliser pour les opérateurs binaires sur les expressions.
var_binop(X):
  | located(X)  { Variable($1, None) }

binop_pm:
  | PLUS  { Id("`+`")  }
  | MINUS { Id("`-`")  }

binop_ss:
  | STAR  { Id("`*`")  }
  | SLASH { Id("`/`")  }

binop_lor:
  | LOR   { Id("`||`") }

binop_land:
  | LAND  { Id("`&&`") }
*)
binop :
  | PLUS      { Id("`+`") }
  | MINUS     { Id("`-`") }
  | STAR      { Id("`*`") }
  | SLASH     { Id("`/`") }
  | LAND      { Id("`&&`") }
  | LOR       { Id("`||`") }
  | ISEQUAL   { Id("`=?`") }
  | ISLEQ     { Id("`<=?`") }
  | ISGEQ     { Id("`>=?`") }
  | ISLESS    { Id("`<?`") }
  | ISGREATER { Id("`>?`") }

%inline located(X): x=X {
  Position.with_poss $startpos $endpos x
}

// 1 + 2 -> Apply (Apply (Variable(Id "'+'"), Literal(Lint 1)), Literal(Lint 2)
(* menhir --explain src/hopix/hopixParser.mly *)

(*

math_expr:
  | term
  | term P/M math_expr

term:
  | facteur
  | facteur S/S term

facteur:
  | LPAREN math_expr RPAREN
  | literal
*)
