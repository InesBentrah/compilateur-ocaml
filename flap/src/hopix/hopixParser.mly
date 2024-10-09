%{ (* -*- tuareg -*- *)

  open HopixAST
  open Position


%}

%token<string> STRING IDENT CONSTR_IDENT TYPE_VAR
%token<int> INT
%token<char> CHAR

(* Keywords *)
%token FUN TYPE LET EXTERN AND TO MATCH IF THEN ELSE REF FROM FOR UNTIL DO WHILE EOF

(* Binary operators *)
%token PLUS MINUS STAR SLASH LAND LOR ISEQUAL ISLEQ ISGEQ ISLESS ISGREATER

(* Symbols *)
%token EQUAL EXCLAM BACKSLASH COLON SEMICOLON AFFECT ARROW LPAREN RPAREN COMMA LANGLE RANGLE LBRACKET RBRACKET

%start<HopixAST.t> program

%%

program : definition EOF

definition : 
  | 
  |
  | v=vdefinition

tdefinition : 
  | 

vdefinition : 
  | 

fundef : 
  | 
  | var_id=IDENT p=pattern EGAL e=expr

type : 
  | type_con=IDENT
  |
  | t1=type ARROW t2=type
  |
  | type_variable=IDENT
  | LPAREN t=type RPAREN

type_schema : 
  | 

expr : 
  | i=INT { Int(i) }
  | c=CHAR { Char(c) }
  | s=STRING { String(s) }
  | var_id=IDENT
  |
  | constr_id=CONSTR_IDENT
  | 
  | LPAREN RPAREN
  | 
  | 
  |
  | e1=expr SEMICOLON e2=expr
  | v=vdefinition SEMICOLON e=expr
  | BACKSLASH p=pattern ARROW e=expr
  | e1=expr e2=expr
  //| e1=expr b=BINOP e2=expr
  | 
  |
  |
  | e1=expr AFFECT e2=expr
  | EXCLAM e=expr
  | 
  |
  |
  | LPAREN e=expr RPAREN
  | LPAREN e=expr COLON t=type RPAREN

branches : 
  | OU branch

branch : 
  | pattern ARROW expr

pattern : 
  | var_id=IDENT
  | UNIVERSEL
  | 
  | p=pattern COLON t=type
  | i=int
  | c=char 
  | s=string
  |
  | 
  //| p1=pattern OU p2=pattern
  //| p1=pattern ET p2=pattern


%inline located(X): x=X {
  Position.with_poss $startpos $endpos x
}
