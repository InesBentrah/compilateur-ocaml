%{ (* -*- tuareg -*- *)

  open HopixAST
  open Position


%}

%token<string> STRING IDENT CONSTR_IDENT
%token<int> INT
%token FUN TYPE LET EXTERN AND TO MATCH IF THEN ELSE REF FROM EXCLAM BACKSLASH FOR UNTIL DO WHILE EOF

(* Symbols *)
%token EXCLAM BACKSLASH COLON SEMICOLON AFFECT ARROW LPAREN RPAREN COMMA

%start<HopixAST.t> program

%%

program: EOF
{
   []
}

%inline located(X): x=X {
  Position.with_poss $startpos $endpos x
}
