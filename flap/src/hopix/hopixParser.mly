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
%left COLON

(*
%right SEMICOLON
%left AFFECT
%left EXCLAM

%left LPAREN

%left LOR
%left LAND
%left ISEQUAL ISLEQ ISGEQ ISLESS ISGREATER

%left PLUS MINUS
%left STAR SLASH

%left PIPE
%left AMPERSAND

%left funConf
*)

%start<HopixAST.t> program
%%

%inline parens(X) : LPAREN x=X RPAREN {x}
%inline hooks(X) : LHOOK x=X RHOOK {x}
%inline angles(X) : LANGLE x=X RANGLE {x}
%inline brackets(X) : LBRACKET x=X RBRACKET {x}


(**
  Règles,très simples/minimales qui sont utilisées dans la suite
*)


literal:
  | INT     { LInt($1)    }
  | STRING  { LString($1) }
  | CHAR    { LChar($1)   }

type_var:
  | TYPE_VAR  { TId($1) }

constructor:
  | CONSTR_IDENT { KId($1)  }

type_constructor:
  | IDENT { TCon($1) }

label:
  | IDENT { LId($1) }

identifier:
  | IDENT { Id($1) }


(**
  Règles permettant la reconnaissance d'opérateurs binaires
*)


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

binop_cmp:
  | ISEQUAL   { Id("`=?`") }
  | ISLEQ     { Id("`<=?`") }
  | ISGEQ     { Id("`>=?`") }
  | ISLESS    { Id("`<?`") }
  | ISGREATER { Id("`>?`") }


(**
  Coeur du programme
*)


program :
  | EOF { [] }
  | located(definition) program  { ($1)::($2) }

definition :
  | TYPE tc=located(type_constructor) tv = type_vars EQUAL td=tdefinition { DefineType(tc, tv, td) }
  | TYPE tc=located(type_constructor) tv = type_vars { DefineType(tc, tv, Abstract) }
  | EXTERN var_id=located(identifier) COLON t_scheme=located(type_scheme) { DeclareExtern(var_id, t_scheme) }
  | v=vdefinition { DefineValue(v) }

vdefinition :
  | LET var_id=located(identifier) v=valueListe EQUAL e=located(pre_expr) { SimpleValue(var_id, v, e) }
  | FUN separated_nonempty_list(AND, fundef) { RecFunctions($2) }

vdefLocale :
  | LET var_id=located(identifier) v=valueListe EQUAL e=located(pre_expr) { SimpleValue(var_id, v, e) }
  | FUN separated_nonempty_list(AND, fundef) { RecFunctions($2) }

valueListe :
  | COLON t_scheme=located(type_scheme) { Some t_scheme }
  | { None }

fundef :
  | v=valueListe var_id=located(identifier) p=located(pattern_or) EQUAL e=located(expr_seq) { (var_id, v, FunctionDefinition(p, e)) }


(**
  Règles liées aux types
*)


(** Règles permettant les annotations et autres*)

type0 :
  | type_constructor type_con_hint { TyCon($1, (fun o -> match o with Some x -> x | None -> []) $2) }
  | typeOvar { $1 }
  | t=parens(typeO) { t }

typeO :
  | separated_nonempty_list(STAR, type0) { (fun l -> match l with [t] -> t | _ -> TyTuple(l |> List.map (Position.with_poss $startpos $endpos))) $1 }
  | t1=located(typeO) ARROW t2=located(typeO) { TyArrow(t1, t2) }

typeOvar:
  | type_var { TyVar ($1) }

type_scheme :
  | hooks(separated_nonempty_list(COMMA, located(type_var))) located(typeO) { ForallTy ($1, $2)}
  | located(typeO) { ForallTy ([], $1)}

type_vars:
  | angles(separated_nonempty_list(COMMA, located(type_var))) { $1 }
  | { [] }

type_hint:
  | angles(separated_list(COMMA, located(typeO))) { Some($1)  }
  | { None }

type_con_hint:
  | angles(separated_nonempty_list(COMMA, located(typeO))) { Some($1)  }
  | { None }


(** Règles utilitaires à la définition de types *)

sumtype_hints :
  | constr_id=located(constructor) s=parens(separated_nonempty_list(COMMA, located(typeO))) { (constr_id, s) }
  | constr_id=located(constructor)  { (constr_id, []) }

record_element:
  | label_id = located(label) COLON t=located(typeO)  { (label_id, t) }

(** Règles concernant les définitions de types *)

tdefinition :
  | sumtype     { DefineSumType($1)     }
  | recordtype  { DefineRecordType($1)  }

sumtype:
  | PIPE? l=separated_nonempty_list(PIPE, sumtype_hints) { l }

recordtype:
  | r = brackets(separated_nonempty_list(COMMA, record_element))  { r }


(**
  Règles liées aux expressions
*)


(* Règles utilitaires *)

expr_ident_lit_rec:
  | located(literal) { Literal($1)}
  | brackets(separated_nonempty_list(COMMA, e_record)) type_hint { Record($1, $2)}
  | located(identifier) type_hint { Variable($1, $2)}

e_record:
  | located(label) EQUAL located(expr_seq)  { ($1, $3) }

expr :
  | expr_ident_lit_rec { $1 }
  | located(constructor) type_hint{Tagged($1, $2, [])}
  | located(constructor) type_hint parens(separated_nonempty_list(COMMA, located(expr_seq))) { Tagged($1, $2, $3)}
  | LPAREN RPAREN { Tuple([]) }
  | LPAREN e=located(expr_seq) COMMA lexpr=separated_nonempty_list(COMMA, located(expr_seq)) RPAREN { Tuple(e :: lexpr) }
  | located(expr_ident_lit_rec) DOT located(label) type_hint { Field($1, $3, $4) }
  | MATCH e=parens(located(expr_seq)) LBRACKET PIPE? b=separated_nonempty_list(PIPE, located(branch)) RBRACKET { Case(e, b) }
  | IF e1=parens(located(expr_seq)) THEN e2=brackets(located(expr_seq)) { IfThenElse(e1, e2, Position.unknown_pos (Tuple [])) } // Le 2e argument est un tuple car un if sans else retourne un unit
  | IF e1=parens(located(expr_seq)) THEN e2=brackets(located(expr_seq)) ELSE e3=brackets(located(expr_seq)) { IfThenElse(e1, e2, e3) }
(*| REF e=located(expr_app) { Ref(e) }*)
  | EXCLAM e=located(expr) { Read(e) }
  | WHILE e1=parens(located(expr_seq)) e2=brackets(located(expr_seq)) { While(e1, e2) }
  | DO e1=brackets(located(expr_seq)) UNTIL e2=parens(located(expr_seq)) { Sequence([e1; Position.unknown_pos (While(e2, e1))]) }
  | FOR var_id=located(identifier) FROM e1=parens(located(expr_seq)) TO e2=parens(located(expr_seq)) e3=brackets(located(expr_seq)) { For(var_id, e1, e2, e3) }
  | e=parens(pre_expr) { e }
  | LPAREN e=located(expr_seq) COLON t=located(typeO) RPAREN { TypeAnnotation(e, t) }

(**
  Règles permettant de définir les priorités opératoires / de règles dans les expressions
*)

pre_expr:
  | v=vdefLocale SEMICOLON e=located(pre_expr) { Define(v, e) }
  | BACKSLASH p=located(pattern_or) ARROW e=located(pre_expr) { Fun(FunctionDefinition(p, e)) }
  | expr_seq { $1 }
(*  | pre_expr2 { $1 }

pre_expr2:*)


expr_app:
  | expr { $1 }
  | located(expr_app) located(expr) { Apply($1, $2) }

expr_preapp:
  | expr_app { $1 }
  | REF located(expr_app) { Ref($2) }

expr_ss:
  | expr_app { $1 }
  | located(expr_ss) located(var_binop(binop_ss)) located(expr_preapp)  { Apply(Position.unknown_pos(Apply($2, $1)), $3)}

expr_pm:
  | expr_ss { $1 }
  | located(expr_pm) located(var_binop(binop_pm)) located(expr_ss)  { Apply(Position.unknown_pos(Apply($2, $1)), $3)}

expr_cmp:
  | expr_pm { $1 }
  | located(expr_pm) located(var_binop(binop_cmp)) located(expr_pm) { Apply(Position.unknown_pos(Apply($2, $1)), $3)}

expr_and:
  | expr_cmp { $1 }
  | located(expr_and) located(var_binop(binop_land)) located(expr_cmp) { Apply(Position.unknown_pos(Apply($2, $1)), $3)}

expr_or:
  | expr_and { $1 }
  | located(expr_or) located(var_binop(binop_lor)) located(expr_and) { Apply(Position.unknown_pos(Apply($2, $1)), $3)}

expr_assign:
  | expr_or { $1 }
  | located(expr_or) AFFECT located(expr_or) { Assign($1, $3)}

expr_seq:
  | expr_assign { $1 }
  | located(expr_assign) SEMICOLON located(expr_seq) { Sequence([$1; $3]) }


(**
  Règles liées aux patterns
*)


branch :
  | p=located(pattern_or) ARROW e=located(expr) { Branch(p, e) }

(**
 Traitement des priorité d'opérations logiques sur les patterns
 la fonction anonyme permet de ne locate que si l'un des constructeur POr/PAnd est nécessaire
 et ainsi d'éviter des parenthèses inutiles*)

pattern_or:
  | separated_nonempty_list(PIPE, pattern_and) { (fun l -> match l with [t] -> t | _ -> POr(List.map (Position.with_poss $startpos $endpos) l)) $1 }

pattern_and:
  | separated_nonempty_list(AMPERSAND, pattern) { (fun l -> match l with [t] -> t | _ -> PAnd(List.map (Position.with_poss $startpos $endpos) l)) $1 }

(* Règles utilitaires de pattern *)

p_constr_list:
  | parens(separated_nonempty_list(COMMA, located(pattern_or))) { $1 }
  | { [] }

p_record:
  | located(label) EQUAL located(pattern_or) { ($1, $3)  }

pattern :
  | located(identifier) { PVariable($1) }
  | UNDERSCORE { PWildcard }
  | parens(separated_nonempty_list(COMMA, pattern_or)) { (fun l -> match l with [t] -> t | _ -> PTuple(List.map (Position.with_poss $startpos $endpos) l)) $1 }
  | p=located(pattern) COLON t=located(typeO) { PTypeAnnotation(p, t) }
  | located(literal)  { PLiteral($1)}
  | located(constructor) type_hint p_constr_list { PTaggedValue($1, $2, $3) }
  | brackets(separated_nonempty_list(COMMA, p_record)) type_hint { PRecord($1, $2) }


%inline located(X): x=X {
  Position.with_poss $startpos $endpos x
}

// menhir --explain src/hopix/hopixParser.mly


