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
%token EQUAL EXCLAM BACKSLASH COLON SEMICOLON AFFECT ARROW LPAREN RPAREN COMMA LANGLE RANGLE LBRACKET RBRACKET AMPERSAND PIPE LHOOK RHOOK DOT UNDERSCORE

%right PLUS MINUS
%right STAR SLASH

%start<HopixAST.t> program

%%

program : d=definition EOF  { d }

definition : 
  | TYPE type_con=located(IDENT) { DefineType(TCon(type_con), [], Abstract) }
  | TYPE type_con=located(IDENT) LANGLE tvars=type_vars RANGLE { DefineType(TCon(type_con), tvars, Abstract) }
  | TYPE type_con=located(IDENT) LANGLE tvars=type_vars RANGLE EQUAL tdef=tdefinition { DefineType(TCon(type_con), tvars, tdef) }
  | EXTERN var_id=located(IDENT) COLON type_schema { DeclareExtern(var_id, type_schema) }
  | v=vdefinition { DefineValue(v) }

type_vars : 
  | tvar=located(TYPE_VAR) { [TId(tvar)] }
  | tvar=located(TYPE_VAR) COMMA tvars=type_vars { TId(tvar) :: tvars }

tdefinition : 
  | constr_id=located(CONSTR_IDENT) { [(KId(constr_id) * [])] }
  | tdef=tdefinition PIPE constr_id=located(CONSTR_IDENT) { DefineSumType( (KId(constr_id) * []) :: tdef ) }
  | constr_id=located(CONSTR_IDENT) LPAREN lty=ltypes RPAREN { [(KId(constr_id) * lty)] }
  | tdef=tdefinition PIPE constr_id=located(CONSTR_IDENT) LPAREN lty=ltypes RPAREN { DefineSumType( (KId(constr_id) * lty) :: tdef ) }
  | p=prodE { DefineRecordType(p) }
  | { Abstract }

prodE :
  | label_id=located(IDENT) COLON t=located(typeO) { [(label_id, t)]}
  | label_id=located(IDENT) COLON t=located(typeO) p=prodE { (label_id, t) :: p }

vdefinition : 
  | LET var_id=located(IDENT) COLON type_schema=type_schema EQUAL e=located(expr) { SimpleValue(var_id, Some type_schema, e) } // big doute hein
  | LET var_id=located(IDENT) EQUAL e=located(expr) { SimpleValue(var_id, None, e) } // big doute hein
  | FUN lfd=lfdefinition { RecFunctions(lfd) }

lfdefinition :
  | fdef=located(fundef) { [fdef] }
  | fdef=located(fundef) AND lfd=located(lfdefinition) { fdef :: lfd }

fundef : 
  | var_id=located(IDENT) p=located(pattern) EQUAL e=located(expr) { FunctionDefinition(p, e) }
  | COLON tscheme=type_schema var_id=located(IDENT) p=located(pattern) EQUAL e=located(expr) { FunctionDefinition (p, e) } // ??

typeO : 
  | type_con=IDENT { TyCon(TCon(type_con), []) } 
  | type_con=IDENT LANGLE lty=ltypes RANGLE { TyCon(TCon(type_con), lty) }
  | t1=located(typeO) ARROW t2=located(typeO) { TyArrow(t1, t2) }
  | type_variable=TYPE_VAR { TyVar(TId(type_variable)) }
  | LPAREN t=typeO RPAREN { t }

ltypes : 
  | tvar=located(typeO) { [t] }
  | t=located(typeO) COMMA lty=ltypes { t :: lty }

type_schema : 
  | LHOOK ltvars=ltyvars RHOOK t=located(typeO) { ForallTy(ltvars, t) }
  | t=located(typeO) { ForallTy([], t) }

ltyvars :
  | tvar=located(TYPE_VAR)  { [tvar] }
  | tvar=located(TYPE_VAR) COMMA ltvars=ltyvars { tvar :: ltvars }

expr : 
  | i=INT { Litteral( LInt(i) ) }
  | c=CHAR { Litteral( LChar(c) ) }
  | s=STRING { Litteral( LString(s) ) }
  | var_id=located(IDENT) { Variable(Id(var_id), []) }
  | var_id=located(IDENT) LANGLE RANGLE { Variable(Id(var_id), []) }
  | var_id=located(IDENT) LANGLE lty=ltypes RANGLE { Variable(Id(var_id), lty) }
  | constr_id=located(CONSTR_IDENT) { Tagged(constr_id, None, []) }
  | constr_id=located(CONSTR_IDENT) LANGLE RANGLE { Tagged(constr_id, None, [])}
  | constr_id=located(CONSTR_IDENT) LANGLE lty=ltypes RANGLE { Tagged(constr_id, Some lty, []) }
  | constr_id=located(CONSTR_IDENT) LPAREN lexpr=lexprs RPAREN { Tagged(constr_id, None, lexpr) }
  | constr_id=located(CONSTR_IDENT) LANGLE RANGLE LPAREN lexpr=lexprs RPAREN { Tagged(constr_id, None, lexpr) }
  | constr_id=located(CONSTR_IDENT) LANGLE lty=ltypes RANGLE LPAREN lexpr=lexprs RPAREN { Tagged(constr_id, Some lty, lexpr) }
  | LPAREN RPAREN { Tuple([]) }
  | LPAREN e=located(expr) COMMA lexpr=lexprs RPAREN { Tuple(e :: lexpr) }
  | LANGLE RANGLE { Record([], None) }
  | LANGLE ltypes=ltypes RANGLE { Record([], Some ltypes) }
  | llid=llabel_id LANGLE RANGLE { Record(llid, None) }
  | llid=llabel_id LANGLE lty=ltypes RANGLE { Record(llid, Some lty) }
  | e=located(expr) DOT lid=located(IDENT) { Field(e, lid, None) }
  | e=located(expr) DOT lid=located(IDENT) LANGLE RANGLE { Field(e, lid, None) }
  | e=located(expr) DOT lid=located(IDENT) LANGLE lty=ltypes RANGLE { Field(e, lid, Some lty) }
  | e1=located(expr) SEMICOLON e2=located(expr) { Sequence(e1, e2) }
  | v=vdefinition SEMICOLON e=located(expr) { Define(v, e) }
  | BACKSLASH p=located(pattern) ARROW e=located(expr) { Fun(FunctionDefinition(p, e)) }
  | e1=located(expr) e2=located(expr) { Apply (e1, e2) }
  | e1=located(expr) b=binop e2=located(expr) { Apply( Apply(Id(b), e1), e2) } //??
  | MATCH LPAREN e=located(expr) RPAREN LBRACKET b=located(branches) RBRACKET { Case(e, b) }
  | IF LPAREN e1=located(expr) RPAREN THEN LBRACKET e2=located(expr) RBRACKET { IfThenElse(e1, e2, Tuple([])) }
  | IF LPAREN e1=located(expr) RPAREN THEN LBRACKET e2=located(expr) RBRACKET ELSE LBRACKET e3=located(expr) RBRACKET { IfThenElse(e1, e2, e3) }
  | REF e=located(expr) { Ref(e) } 
  | e1=located(expr) AFFECT e2=located(expr) { Assign(e1, e2) }
  | EXCLAM e=located(expr) { Read(e) }
  | WHILE LPAREN e1=located(expr) RPAREN LBRACKET e2=located(expr) RBRACKET { While(e1, e2) }
  | DO LBRACKET e1=located(expr) RBRACKET UNTIL LPAREN e2=located(expr) RPAREN { While(e2, e1) }
  | FOR var_id=located(IDENT) FROM LPAREN e1=located(expr) RPAREN TO LPAREN e2=located(expr) RPAREN LBRACKET e3=located(expr) RBRACKET { For(Id(var_id), e1, e2, e3) }
  | LPAREN e=expr RPAREN { e }
  | LPAREN e=located(expr) COLON t=located(typeO) RPAREN { TypeAnnotation(e, t) }

lexprs : 
  | e=located(expr) { [e] }
  | e=located(expr) COMMA lexpr=lexprs { e :: lexpr }

llabel_id : 
  | lid=located(IDENT) { [lid] }
  | lid=located(IDENT) COMMA llid=llabel_id { lid :: llid }

branches : 
  | b=branch { b }
  | b=branch PIPE bs=branches { b :: bs }

branch : 
  | p=located(pattern) ARROW e=located(expr) { Branch(p, e) }

pattern : 
  | var_id=located(IDENT) { PVariable(Id(var_id)) }
  | UNDERSCORE { PWildcard }
  | LPAREN RPAREN { }
  | LPAREN lp=lpattern RPAREN { PTuple(lp) }
  | p=located(pattern) COLON t=located(typeO) { PTypeAnnotation(p, t) }
  | i=located(INT) { PLitteral(LInt(i)) }
  | s=located(STRING) { PLitteral(LString(s)) }
  | c=located(CHAR) { PLitteral(LChar(c)) }
  | constr_id=located(CONSTR_IDENT) { PTaggedValue(constr_id, None, []) }
  | constr_id=located(CONSTR_IDENT) LANGLE RANGLE { PTaggedValue(constr_id, None, []) }
  | constr_id=located(CONSTR_IDENT) LANGLE lty=ltypes RANGLE { PTaggedValue(constr_id, Some lty, []) }
  | constr_id=located(CONSTR_IDENT) LPAREN lp=lpattern RPAREN { PTaggedValue(constr_id, None, lp) }
  | constr_id=located(CONSTR_IDENT) LANGLE RANGLE LPAREN lp=lpattern RPAREN { PTaggedValue(constr_id, None, lp) }
  | constr_id=located(CONSTR_IDENT) LANGLE lty=ltypes RANGLE LPAREN lp=lpattern RPAREN { PTaggedValue(constr_id, Some lty, lp) }
  | LANGLE RANGLE { PRecord([], None) }
  | LANGLE lty=ltypes RANGLE { PRecord([], Some lty) }
  | lbpt=labelp LANGLE lty=ltypes RANGLE { PRecord(lbpt, Some lty) }
  | p1=located(pattern) PIPE p2=located(pattern) { POr(p1, p2) }
  | p1=located(pattern) AMPERSAND p2=located(pattern) { PAnd(p1, p2)}

lpattern : 
  | p=pattern { [p] }
  | p=pattern COMMA lp=lpattern { p :: lp }

labelp :
  | label_id=located(IDENT) EQUAL p=located(pattern) { [label_id, p] }
  | label_id=located(IDENT) EQUAL p=located(pattern) COMMA lbpt=labelp { [label_id, p] :: lbpt }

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
  | ISGREATER { Id(">?") }
%inline located(X): x=X {
  Position.with_poss $startpos $endpos x
}

// 1 + 2 -> Apply (Apply (Id "'+'", Literal(Lint 1)), Literal(Lint 2)
